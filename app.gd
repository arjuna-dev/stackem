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
var account_signed_in := false
var guest_active := false


var infinite_menu = preload("res://frontend/menu/infinite_menu.gd").new()
var pending_friend_challenge := {}
var arena = preload("res://frontend/multiplayer/arena.gd").new()
var contacts = preload("res://frontend/social/contacts_screen.gd").new()
var pending_library_piece := ""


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
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory:
		if is_instance_valid(arena.transport):
			arena.transport.guest_authenticated.connect(inventory.restore_guest)
			arena.transport.guest_authenticated.connect(_restore_guest_contacts)
		inventory.guest_session_available.connect(_restore_guest_contacts)
		inventory.changed.connect(func():
			var choice: String = inventory.get_equipped("avatar")
			if choice != arena.avatar:
				arena.set_avatar(choice)
		)
	add_child(contacts)
	contacts.player_name_changed.connect(_set_player_name)
	contacts.avatar_changed.connect(_adopt_profile_avatar)
	contacts.challenge_received.connect(start_friend_challenge)
	contacts.invite_count_changed.connect(menu.set_invite_count)
	contacts.sign_in_requested.connect(_account_action)
	add_child(infinite_menu)
	menu.settings_requested.connect(infinite_menu.settings)
	menu.recreate_history_requested.connect(infinite_menu.choose_recreation)
	menu.challenge_requested.connect(contacts.open_contacts)
	menu.invites_requested.connect(contacts.open_invites)
	menu.name_submitted.connect(_rename_player)
	var version := Label.new()
	version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.main_content.add_child(version)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$LeaderboardPanel.connect_arena(arena)
	$LeaderboardPanel.challenge_requested.connect(_leaderboard_challenge)
	menu.get_node("Backdrop/Panel/Content/QuickPlay/Screen").pressed.connect(_toggle_screen)
	login.continue_requested.connect(_enter_game)
	menu.account_action_requested.connect(_account_action)
	menu.try_piece_requested.connect(_try_piece)
	menu.local_game_requested.connect(infinite_menu.choose)
	menu.campaign_level_requested.connect(_start_campaign_level)
	menu.online_mode_requested.connect(_open_online_mode)
	menu.ui_sfx_requested.connect(_play_ui_sfx)
	$LeaderboardPanel.ui_sfx_requested.connect(_play_ui_sfx)
	_load_campaign_progress()
	audio_manager.play_lobby_music()
	if "--party-lobby" in OS.get_cmdline_user_args():
		_launch_party.call_deferred()


func _launch_party() -> void:
	# Use the usual account restoration flow when a signed-in player exists.
	if login.visible:
		if login.auth.is_authenticated():
			return
		login._continue_as_guest()
	if menu.visible:
		_open_online_mode(0)


func _renew_account() -> String:
	var token: String = await login.auth.renew_session()
	if not token.is_empty() and account_signed_in:
		arena.transport.account_token = token
		contacts.token = token
	return token


func _enter_game(mode: String) -> void:
	if not is_instance_valid(login):
		return
	guest_active = mode == "guest"
	if mode == "authenticated":
		arena.transport.account_token = login.auth.session.token
		arena.transport.account_url = login.auth.server_url
		contacts.configure(login.auth.server_url, login.auth.session.token)
		if login.auth is NakamaAuth:
			get_node("/root/Cosmetics").configure(login.auth.server_url, login.auth.session.token, _renew_account)
		$LeaderboardPanel.client.server_url = login.auth.server_url
	elif is_instance_valid(arena.transport):
		var guest_avatar := str(arena.config.get_value("user", "avatar", "orange"))
		guest_avatar = preload("res://frontend/multiplayer/avatar_art.gd").normalize(guest_avatar)
		var inventory = get_node("/root/Cosmetics")
		inventory.guest(arena._url(), arena.transport.device_id, guest_avatar)
		inventory.ensure_connected.call_deferred()
	account_signed_in = mode == "authenticated"
	menu.set_account(login.auth.account_identity() if account_signed_in else "", account_signed_in)
	arena.set_player_name(login.auth.account_identity() if account_signed_in else "Guest")
	if account_signed_in:
		_load_account_profile(str(login.auth.session.get("google_name", "")))
		contacts.refresh_invites()
	login.set_login_visible(false)
	menu.visible = true
	var menu_panel = menu.get_node("Backdrop/Panel")
	if not menu_panel.visibility_changed.is_connected(_sync_leaderboard):
		menu_panel.visibility_changed.connect(_sync_leaderboard)
	_sync_leaderboard()


func _restore_guest_contacts(url: String, device: String, token: String) -> void:
	if not guest_active or url != arena._url() or device != arena.transport.device_id or token == contacts.token:
		return
	contacts.configure(url, token)
	contacts.refresh_invites()


func _load_account_profile(google_name: String) -> void:
	var current_token: String = contacts.token
	if not google_name.is_empty():
		await contacts.call_social("init_name", {"name":google_name})
	if current_token == contacts.token:
		contacts.load_profile()


func _account_action() -> void:
	guest_active = false
	if account_signed_in:
		login.auth.clear_session()
	arena.transport.reset()
	arena.transport.account_token = ""
	arena.transport.account_url = ""
	contacts.configure("", "")
	get_node("/root/Cosmetics").configure("","")
	contacts.close()
	menu.set_invite_count(0)
	account_signed_in = false
	menu.visible = false
	_sync_leaderboard()
	login.reset_for_sign_in()


func _sync_leaderboard() -> void:
	$LeaderboardPanel.visible = menu.get_node("Backdrop/Panel").is_visible_in_tree()


func start_friend_challenge(data: Dictionary) -> void:
	$LeaderboardPanel.drawer.hide()
	pending_friend_challenge = data.duplicate(true)
	infinite_menu.variant = int(data.variant)
	_start_quick_play("infinite")


func _rename_player(value: String) -> void:
	if not account_signed_in:
		return
	var active_session: String = contacts.token
	var response: Dictionary = await contacts.call_social("rename", {"name":value})
	if not account_signed_in or active_session != contacts.token:
		return
	if not response.get("ok",false):
		menu.name_save_result(str(response.get("error","Could not save player name.")))
		return
	contacts.player_name_changed.emit(str(response.name))
	menu.name_save_result()


# Profiles created before cosmetics stored inventories only own starters.
# Adopt the reported starter locally while the account has no inventory of
# its own, so the Profile screen and the lobby show the same selection.
func _adopt_profile_avatar(avatar: String) -> void:
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory == null or not inventory.user_id.is_empty():
		return
	if not inventory.STARTERS.has(avatar) or inventory.get_equipped("avatar") == avatar:
		return
	inventory.equipped.avatar = avatar
	inventory.changed.emit()


func _set_player_name(player_name: String) -> void:
	if not account_signed_in:
		return
	login.auth.cache_player_name(player_name)
	menu.set_account(player_name, true)
	arena.set_player_name(player_name)


func _leaderboard_challenge(scope: String, owner_id: String, code: String) -> void:
	if code.is_empty():
		var result: Dictionary = await contacts.call_social("run", {"scope":scope, "id":owner_id})
		if not result.get("ok", false):
			$LeaderboardPanel.status.text = str(result.get("error", "Could not open this challenge."))
			return
		code = str(result.get("code", ""))
	contacts.open_contacts(code)


func _start_local_game() -> void:
	infinite_menu.configure_generation(_start_quick_play.bind("infinite"))


func _start_local_25d_game() -> void:
	_start_quick_play(GameModes.FREE_STACK_25D)


func _try_piece(piece_name: String) -> void:
	pending_library_piece = piece_name
	infinite_menu.variant = 1
	_start_quick_play(GameModes.INFINITE)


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
		game.challenge_friend_requested.connect(contacts.open_contacts)
		game.undo_requested.connect(_undo_infinite.bind(game))
		game.recreate_requested.connect(_recreate_drop)
		game.run.settings = infinite_menu.generation.duplicate(true)
		game.run.variant = infinite_menu.variant
		game.run.auto_lock = Preferences.values.get("auto_lock", false)
		if not pending_library_piece.is_empty():
			game.library_first_shape = pending_library_piece
			game.practice_run = true
			pending_library_piece = ""
		if not pending_friend_challenge.is_empty():
			game.run.auto_lock = bool(pending_friend_challenge.get("auto_lock", false))
			game.run.challenge_pieces = pending_friend_challenge.pieces.duplicate(true)
			game.run.challenge_height = pending_friend_challenge.height
			game.practice_run = true
			pending_friend_challenge = {}
		game.personal_best = arena.config.get_value(_infinite_scope(game), "best_height_cm", 0)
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
		if is_instance_valid(menu.library):
			game.call_deferred("set_library_hint")
	return game


func _undo_infinite(game) -> void:
	if get_node_or_null("Main") != game or game.run.variant != 2 or not game.undo_ready or game.undo_left <= 0:
		return
	var Save = preload("res://scripts/infinite_save.gd")
	if Save.read(game.undo_slot).is_empty():
		return
	var remaining: int = game.undo_left - 1
	var locks: int = game.lock_left
	var glue: int = game.glue_left
	var piece_mark: int = game.reward_piece_mark
	var height_mark: int = game.reward_height_mark
	var practice: bool = game.practice_run
	var diagnostic_path: String = game.diagnostic_root
	var slot: String = game.undo_slot
	var replacement = _replace_game(false, "infinite")
	replacement.run.variant = 2
	replacement.practice_run = practice
	replacement.diagnostic_root = diagnostic_path
	replacement.undo_slot = slot
	if not Save.consume(replacement, slot):
		push_error("Could not restore undo checkpoint")
		return
	replacement.undo_left = remaining
	replacement.lock_left = locks
	replacement.glue_left = glue
	replacement.glue_armed = false
	replacement.reward_piece_mark = maxi(piece_mark, replacement.reward_piece_mark)
	replacement.reward_height_mark = maxi(height_mark, replacement.reward_height_mark)
	replacement._update_tools()


func _recreate_drop(path: String) -> void:
	var Save = preload("res://scripts/infinite_save.gd")
	var data := Save.read(path)
	if data.is_empty() or data.get("pending", false):
		push_warning("The selected drop checkpoint could not be read.")
		return
	var temp := path.get_base_dir().path_join("practice-%d.run" % OS.get_process_id())
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		push_warning("Could not create the practice checkpoint.")
		return
	file.store_buffer(FileAccess.get_file_as_bytes(path))
	file.close()
	if Save.read(temp).is_empty():
		DirAccess.remove_absolute(temp)
		push_warning("The practice checkpoint could not be verified.")
		return
	infinite_menu.close()
	menu.hide()
	local_mode = GameModes.INFINITE
	infinite_menu.variant = int(data.variant)
	var game = _replace_game(false, GameModes.INFINITE)
	game.practice_run = true
	game.diagnostic_root = path.get_base_dir().get_base_dir()
	if not Save.consume(game, temp):
		push_error("Could not restore the practice checkpoint")
		return
	game._show_toast("Practice drop · scores are not submitted", 4.0)
	audio_manager.play_gameplay_music()


func _infinite_scope(game) -> String:
	var scope: String
	if game.run.legacy_rules or game.run.variant == 0:
		scope = GameModes.legacy_rules(game.run.variant).mode_id
	else:
		scope = GameModes.board_scope(GameModes.run_rules(game.run.variant).mode_id)
	return scope + ("_auto" if game.run.auto_lock else "")


func _record_infinite_result(game) -> void:
	if game.reported_result or game.practice_run:
		return
	game.reported_result = true
	var scope := _infinite_scope(game)
	var code := ""
	if game.run.history_complete:
		code = preload("res://scripts/friend_challenge.gd").encode(game.run.piece_history, game.best_height, game.run.variant, game.run.auto_lock)
	var details := {"pieces":game.run.count, "elapsed_ms":Time.get_ticks_msec() - game.run_started_msec,
		"powers":{"undo":3-game.undo_left, "lock":1-game.lock_left, "glue":1-game.glue_left},
		"code":code}
	arena.record_result(scope, game.run.count, game.best_height, details)
	var leaderboard = $LeaderboardPanel.client
	if leaderboard.is_authenticated() and game.best_height > 0:
		leaderboard.write_score(scope, game.best_height, details)


func restart_attempt(game) -> void:
	if get_node_or_null("Main") != game:
		return
	if not game.run.challenge_pieces.is_empty():
		pending_friend_challenge = {"pieces":game.run.challenge_pieces.duplicate(true), "height":game.run.challenge_height, "variant":game.run.variant, "auto_lock":game.run.auto_lock}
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
		"power":
			audio_manager.play_power()
		"milestone":
			audio_manager.play_milestone()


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
