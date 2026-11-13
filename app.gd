extends Node

const GAME_SCENE = preload("res://main.tscn")
const SamePiecesController = preload("res://frontend/multiplayer/same_pieces_controller.gd")
const LiveRaceController = preload("res://frontend/multiplayer/live_race_controller.gd")
const Levels = preload("res://game_levels.gd")
const GameModes = preload("res://game_modes.gd")
const CAMPAIGN_SAVE_PATH = "user://campaign_progress.cfg"

@onready var login = $Login
@onready var menu = $GameMenu
@onready var audio_manager = $AudioManager
var local_mode = GameModes.FREE_STACK
var campaign_level = 0
var completed_campaign_levels = 0
var current_piece_order: Array = []


func _ready() -> void:
	login.continue_requested.connect(_enter_game)
	$MultiplayerLobby.match_session_started.connect(_start_multiplayer_match)
	$MultiplayerLobby.exit_requested.connect(_close_online_mode)
	menu.local_game_requested.connect(_start_local_game)
	menu.local_25d_game_requested.connect(_start_local_25d_game)
	menu.campaign_level_requested.connect(_start_campaign_level)
	menu.online_mode_requested.connect(_open_online_mode)
	menu.ui_sfx_requested.connect(_play_ui_sfx)
	$MultiplayerLobby.ui_sfx_requested.connect(_play_ui_sfx)
	$LeaderboardPanel.ui_sfx_requested.connect(_play_ui_sfx)
	_load_campaign_progress()
	audio_manager.play_lobby_music()


func _enter_game(_mode: String) -> void:
	if not is_instance_valid(login):
		return
	login.queue_free()
	$LeaderboardPanel.visible = true
	menu.visible = true


func _start_local_game() -> void:
	_clear_multiplayer_controller()
	local_mode = GameModes.FREE_STACK
	current_piece_order = []
	menu.visible = false
	audio_manager.play_gameplay_music()
	_replace_game(true, local_mode)


func _start_local_25d_game() -> void:
	_clear_multiplayer_controller()
	local_mode = GameModes.FREE_STACK_25D
	current_piece_order = []
	menu.visible = false
	audio_manager.play_gameplay_music()
	_replace_game(true, local_mode)


func _start_campaign_level(level_index: int, piece_order: Array) -> void:
	if not Levels.DEV_MODE and level_index > completed_campaign_levels:
		return
	var level = Levels.level(level_index)
	_clear_multiplayer_controller()
	local_mode = (
		GameModes.NATIVE_SANDBOX
		if level.get("all_native_pieces", false)
		else GameModes.CAMPAIGN
	)
	campaign_level = level_index
	current_piece_order = piece_order.duplicate()
	menu.visible = false
	audio_manager.play_gameplay_music()
	_replace_game(true, local_mode, campaign_level, current_piece_order)


func _open_online_mode(mode_index: int) -> void:
	local_mode = GameModes.ONLINE
	menu.visible = false
	audio_manager.play_lobby_music()
	$MultiplayerLobby.visible = true
	$MultiplayerLobby.open_for_mode(mode_index)


func _replace_game(
	start_local: bool,
	mode := GameModes.FREE_STACK,
	level_index := 0,
	piece_order: Array = []
) -> Node:
	var existing = get_node_or_null("Main")
	if existing:
		remove_child(existing)
		existing.queue_free()
	var game = GAME_SCENE.instantiate()
	add_child(game)
	game.exit_requested.connect(_exit_to_menu)
	game.restart_requested.connect(_restart_game)
	game.campaign_level_completed.connect(_on_campaign_level_completed)
	game.sfx_requested.connect(_play_game_sfx)
	if start_local:
		var level = (
			Levels.level(level_index)
			if mode in [GameModes.CAMPAIGN, GameModes.NATIVE_SANDBOX]
			else {}
		)
		game.call_deferred(
			"start_local_game",
			mode,
			int(level.get("target_cm", 0)),
			level_index + 1,
			piece_order,
			str(level.get("name", ""))
		)
	return game


func _restart_game() -> void:
	_replace_game(true, local_mode, campaign_level, current_piece_order)


func _on_campaign_level_completed(level_number: int) -> void:
	completed_campaign_levels = maxi(completed_campaign_levels, level_number)
	_save_campaign_progress()
	var completed_game = get_node_or_null("Main")
	await get_tree().create_timer(1.5).timeout
	if get_node_or_null("Main") != completed_game:
		return
	if completed_game:
		completed_game.queue_free()
	menu.visible = true
	audio_manager.play_lobby_music()
	menu.show_campaign_levels(completed_campaign_levels)


func _exit_to_menu() -> void:
	_clear_multiplayer_controller()
	var game = get_node_or_null("Main")
	if game:
		game.queue_free()
	$MatchHUD.visible = false
	$MultiplayerLobby.visible = false
	menu.visible = true
	audio_manager.play_lobby_music()
	if local_mode in [GameModes.CAMPAIGN, GameModes.NATIVE_SANDBOX]:
		menu.show_campaign_levels(completed_campaign_levels)
	else:
		menu.show_main_menu()


func _close_online_mode() -> void:
	$MultiplayerLobby.visible = false
	menu.visible = true
	menu.show_main_menu()
	audio_manager.play_lobby_music()


func _load_campaign_progress() -> void:
	var config = ConfigFile.new()
	if config.load(CAMPAIGN_SAVE_PATH) == OK:
		completed_campaign_levels = clampi(
			int(config.get_value("campaign", "completed_levels", 0)),
			0,
			Levels.LEVELS.size()
		)


func _save_campaign_progress() -> void:
	var config = ConfigFile.new()
	config.set_value(
		"campaign",
		"completed_levels",
		completed_campaign_levels
	)
	var save_error = config.save(CAMPAIGN_SAVE_PATH)
	if save_error != OK:
		push_warning("Could not save campaign progress: %s" % error_string(save_error))


func _start_multiplayer_match(socket, match_data: Dictionary) -> void:
	var game = get_node_or_null("Main")
	if game == null:
		game = _replace_game(false)
	audio_manager.play_gameplay_music()
	var existing = get_node_or_null("MultiplayerController")
	if existing:
		existing.queue_free()
	var label: Dictionary = {}
	var label_wrapper = match_data.get("label", {})
	if label_wrapper is Dictionary:
		var parsed = JSON.parse_string(str(label_wrapper.get("value", "")))
		if parsed is Dictionary:
			label = parsed
	var mode = str(label.get("mode", "same_pieces"))
	var controller = (
		LiveRaceController.new()
		if mode in ["live_height", "live_all_pieces"]
		else SamePiecesController.new()
	)
	controller.name = "MultiplayerController"
	add_child(controller)
	controller.setup(socket, game, $MatchHUD)


func _play_game_sfx(name: String) -> void:
	match name:
		"drop":
			audio_manager.play_drop()
		"contact":
			audio_manager.play_contact()


func _play_ui_sfx(name: String) -> void:
	match name:
		"back":
			audio_manager.play_ui_back()
		"lobby_status":
			audio_manager.play_lobby_status()
		_:
			audio_manager.play_ui_select()


func _clear_multiplayer_controller() -> void:
	var controller = get_node_or_null("MultiplayerController")
	if controller:
		remove_child(controller)
		controller.queue_free()
