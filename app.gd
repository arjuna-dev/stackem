extends Node

const Preferences = preload("res://scripts/player_settings.gd")
var last_fullscreen := false
const GAME_SCENE = preload("res://main.tscn")
const Pieces = preload("res://utils/available_objects.gd")
const Levels = preload("res://game_levels.gd")
const GameModes = preload("res://game_modes.gd")
var campaign_save_path := "user://campaign_progress.cfg"
const PROGRESS_SECTION = "prototype_dev" if Levels.DEV_MODE else "prototype_public"

@onready var login = $Login
@onready var menu = $GameMenu
@onready var audio_manager = $AudioManager
var local_mode = GameModes.FREE_STACK
var campaign_level = 0
var completed_campaign_levels := {}
var current_piece_order: Array = []


var infinite_menu = preload("res://frontend/menu/infinite_menu.gd").new()
var arena = preload("res://frontend/multiplayer/arena.gd").new()


var quit_prompt: ConfirmationDialog
var paused_for_quit := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(quit_prompt):
		_request_quit()


func _request_quit() -> void:
	if quit_prompt.visible:
		return
	var game = get_node_or_null("Main")
	var online: bool = game != null and game.network_round
	quit_prompt.dialog_text = "Leaving forfeits your place in the match." if online else "Any unsaved progress will be lost."
	paused_for_quit = not online and not get_tree().paused
	if paused_for_quit:
		get_tree().paused = true
	quit_prompt.popup_centered()
	quit_prompt.get_cancel_button().grab_focus()


func _confirm_quit() -> void:
	# Let the audio mixer release its last playback buffers before shutdown.
	audio_manager.stop_all()
	await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit()


func _setup_quit_prompt() -> void:
	get_tree().auto_accept_quit = false
	quit_prompt = ConfirmationDialog.new()
	quit_prompt.name = "QuitPrompt"
	quit_prompt.title = "Quit Stack'em?"
	quit_prompt.ok_button_text = "Quit"
	quit_prompt.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(quit_prompt)
	get_window().close_requested.connect(_request_quit)
	quit_prompt.confirmed.connect(_confirm_quit)
	quit_prompt.visibility_changed.connect(func():
		if not quit_prompt.visible and paused_for_quit:
			get_tree().paused = false
			paused_for_quit = false
	)


func _ready() -> void:
	if not OS.has_feature("web") and get_viewport() == get_tree().root:
		_setup_quit_prompt()
	Preferences.restore()
	Preferences.apply_audio(audio_manager)
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless" and not Preferences.values.fullscreen and is_fullscreen():
		_toggle_screen()
	last_fullscreen = is_fullscreen()
	add_child(arena)
	add_child(infinite_menu)
	menu.settings_requested.connect(infinite_menu.settings)
	var version := Label.new()
	version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.main_content.add_child(version)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$LeaderboardPanel.connect_arena(arena)
	menu.get_node("Backdrop/Panel/Content/QuickPlay/Screen").pressed.connect(_toggle_screen)
	login.continue_requested.connect(_enter_game)
	menu.try_piece_requested.connect(_try_piece)
	menu.local_game_requested.connect(infinite_menu.choose)
	menu.campaign_level_requested.connect(_start_campaign_level)
	menu.online_mode_requested.connect(_open_online_mode)
	menu.ui_sfx_requested.connect(_play_ui_sfx)
	$LeaderboardPanel.ui_sfx_requested.connect(_play_ui_sfx)
	_load_campaign_progress()
	audio_manager.play_lobby_music()


func _enter_game(mode: String) -> void:
	if not is_instance_valid(login):
		return
	if mode == "authenticated":
		arena.transport.account_token = login.auth.session.token
		arena.transport.account_url = login.auth.server_url
	login.queue_free()
	menu.visible = true
	var menu_panel = menu.get_node("Backdrop/Panel")
	menu_panel.visibility_changed.connect(_sync_leaderboard)
	_sync_leaderboard()


func _sync_leaderboard() -> void:
	$LeaderboardPanel.visible = menu.get_node("Backdrop/Panel").is_visible_in_tree()


func _start_local_game() -> void:
	infinite_menu.configure_generation(_start_quick_play.bind("infinite"))


func _start_local_25d_game() -> void:
	_start_quick_play(GameModes.FREE_STACK_25D)


func _try_piece(piece_name: String) -> void:
	_start_quick_play(GameModes.FREE_STACK, piece_name)


func _start_quick_play(mode: String, first_piece := "") -> void:
	local_mode = mode
	current_piece_order = (
		Pieces.mixed_sequence(first_piece)
		if not first_piece.is_empty()
		else Pieces.OBJECTS.duplicate()
	)
	menu.visible = false
	audio_manager.play_gameplay_music()
	_replace_game(true, local_mode, 0, current_piece_order)


func _start_campaign_level(level_index: int, piece_order: Array) -> void:
	if not Levels.unlocked(level_index, completed_campaign_levels):
		return
	var level = Levels.level(level_index)
	local_mode = (
		GameModes.NATIVE_SANDBOX
		if level.get("open_practice", false)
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
	arena.open(mode_index)
	audio_manager.play_lobby_music()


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
	game.mouse_controls = menu.gizmo.button_pressed
	add_child(game)
	if mode == "infinite":
		game.run.settings = infinite_menu.generation.duplicate(true)
		game.run.variant = infinite_menu.variant
		game.personal_best = arena.config.get_value("infinite_v%d" % game.run.variant, "best_height_cm", 0)
		game.stack_settled.connect(func(_count, height):
			if height >= game.run.CAP_CM:
				_record_infinite_result(game)
		)
		game.tower_lost.connect(func(_reason):
			_record_infinite_result(game)
		)
	if mode == GameModes.CAMPAIGN:
		game.next_level_requested.connect(_next_level)
		var home := Button.new()
		home.text = "Main Menu"
		home.theme_type_variation = &"ModeButton"
		home.pressed.connect(_main_menu)
		game.get_node("GameHUD/ResultPanel/Content").add_child(home)
	game.pause_requested.connect(infinite_menu.pause_run.bind(game))
	game.exit_requested.connect(_exit_to_menu)
	game.restart_requested.connect(infinite_menu.request_restart.bind(game))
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
		game.add_child.call_deferred(preload("res://scripts/start_countdown.gd").new())
		if is_instance_valid(menu.library):
			game.call_deferred("set_library_hint")
	return game


func _record_infinite_result(game) -> void:
	if game.reported_result:
		return
	game.reported_result = true
	arena.record_result("infinite_v%d" % game.run.variant, game.run.count, game.best_height)


func restart_attempt(game) -> void:
	if get_node_or_null("Main") != game:
		return
	if game.run.variant:
		_record_infinite_result(game)
	infinite_menu.close()
	_restart_game()


func _restart_game() -> void:
	_replace_game(true, local_mode, campaign_level, current_piece_order)


func _on_campaign_level_completed(level_number: int) -> void:
	completed_campaign_levels[Levels.level(level_number - 1).id] = true
	_save_campaign_progress()


func _next_level() -> void:
	get_tree().paused = false
	var index = campaign_level + 1
	if index < Levels.LEVELS.size():
		_start_campaign_level(index, Levels.level(index).pieces)


func _main_menu() -> void:
	infinite_menu.close()
	_exit_to_menu()
	menu.show_main_menu()


func _exit_to_menu() -> void:
	get_tree().paused = false
	var game = get_node_or_null("Main")
	if game:
		game.queue_free()
	menu.visible = true
	audio_manager.play_lobby_music()
	if is_instance_valid(menu.library):
		menu.library.restore_focus()
		return
	if local_mode in [GameModes.CAMPAIGN, GameModes.NATIVE_SANDBOX]:
		menu.show_campaign_levels()
	else:
		menu.show_main_menu()


func _load_campaign_progress() -> void:
	var config = ConfigFile.new()
	if config.load(campaign_save_path) == OK:
		for level in Levels.LEVELS:
			if config.get_value(PROGRESS_SECTION, level.id, false):
				completed_campaign_levels[level.id] = true
	menu.completed_levels = completed_campaign_levels


func _save_campaign_progress() -> void:
	var config = ConfigFile.new()
	config.load(campaign_save_path)
	for id in completed_campaign_levels:
		config.set_value(PROGRESS_SECTION, id, true)
	var save_error = config.save(campaign_save_path)
	if save_error != OK:
		push_warning("Could not save campaign progress: %s" % error_string(save_error))


func _play_game_sfx(sound: String) -> void:
	match sound:
		"drop":
			audio_manager.play_drop()
		"contact":
			audio_manager.play_contact()


func _play_ui_sfx(sound: String) -> void:
	match sound:
		"back":
			audio_manager.play_ui_back()
		"lobby_status":
			audio_manager.play_lobby_status()
		_:
			audio_manager.play_ui_select()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_toggle_screen()
		get_viewport().set_input_as_handled()


func is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _toggle_screen() -> void:
	var window = get_window()
	if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		window.mode = Window.MODE_WINDOWED
		if OS.has_feature("web"):
			return
		var area = DisplayServer.screen_get_usable_rect(window.current_screen)
		window.size = Vector2i(Vector2(area.size) * 0.8)
		window.position = area.position + (area.size - window.size) / 2
	else:
		window.mode = Window.MODE_FULLSCREEN
