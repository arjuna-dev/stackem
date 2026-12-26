extends CanvasLayer

const Prefs = preload("res://scripts/player_settings.gd")
var screen_toggle: CheckBox
var settings_options: VBoxContainer
var pause_page := false
const Save = preload("res://scripts/infinite_save.gd")
var variant := 1
var generation := preload("res://scripts/piece_draw.gd").OPTIONS.duplicate(true)
var app
var body := VBoxContainer.new()
var message := Label.new()
var cancel: Callable
var restart_dialog := false
var return_to_pause := false


func _ready() -> void:
	app = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	var dim := ColorRect.new()
	dim.color = Color(0.015,0.035,0.055,0.84)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.theme = preload("res://frontend/menu/stackem_theme.gd").create()
	body.custom_minimum_size.x = 560
	body.add_theme_constant_override("separation", 14)
	panel.add_child(body)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(message)
	hide()


const DIRECTIONS = {KEY_LEFT:SIDE_LEFT, KEY_UP:SIDE_TOP, KEY_RIGHT:SIDE_RIGHT, KEY_DOWN:SIDE_BOTTOM}
var held_navigation := {}
var last_scope: Node
var restart_button: Button


func _active_replay():
	var game = app.get_node_or_null("Main")
	var replay = game.replay if game else app.arena.recording
	return replay if is_instance_valid(replay) and replay.cursor >= 0 else null


func _scope() -> Node:
	for screen in [app.menu, app.arena]:
		if is_instance_valid(screen) and is_instance_valid(screen.collection) and screen.collection.visible:
			return screen.collection.panel
	if visible:
		return body
	if is_instance_valid(app.contacts) and app.contacts.visible:
		return app.contacts
	var replay = _active_replay()
	if replay:
		return replay.viewer
	var game = app.get_node_or_null("Main")
	if game:
		var result = game.get_node("GameHUD/ResultPanel")
		if result.visible:
			return result
	if is_instance_valid(app.arena.panel) and app.arena.panel.visible:
		# Keep focus inside the active dialog throughout a mouse press.
		for dialog in [app.arena.avatar_picker, app.arena.mode_picker, app.arena.join_dialog]:
			if is_instance_valid(dialog) and dialog.visible:
				return dialog
		return app.arena.panel
	var leaderboard = app.get_node("LeaderboardPanel")
	if leaderboard.visible and leaderboard.drawer.visible:
		return leaderboard.drawer
	if app.menu.visible:
		return app.menu.library if is_instance_valid(app.menu.library) else app.menu.get_node("Backdrop/Panel")
	return app.get_node_or_null("Login") if not game else null


func _available(control: Control, scope: Node) -> bool:
	if not is_instance_valid(control):
		return false
	var menu_leaderboard: bool = scope == app.menu.get_node("Backdrop/Panel") and control == app.get_node("LeaderboardPanel/OpenButton")
	return (scope.is_ancestor_of(control) or menu_leaderboard) and control.is_visible_in_tree() \
		and control.focus_mode == Control.FOCUS_ALL and (not control is BaseButton or not control.disabled)


func _focus(scope: Node) -> Control:
	var focused := get_viewport().gui_get_focus_owner()
	if _available(focused, scope):
		return focused
	for button in scope.find_children("*", "BaseButton", true, false):
		if _available(button, scope):
			button.grab_focus()
			return button
	return null


func _sync_input_block() -> void:
	get_viewport().set_meta("menu_blocks_piece_input", _scope() != null or not held_navigation.is_empty())


func _process(_delta: float) -> void:
	var full: bool = app.is_fullscreen()
	if full != app.last_fullscreen:
		app.last_fullscreen = full
		Prefs.values.fullscreen = full
		Prefs.save()
	if is_instance_valid(screen_toggle):
		screen_toggle.set_pressed_no_signal(full)
	var scope := _scope()
	get_viewport().set_meta("menu_blocks_piece_input", scope != null or not held_navigation.is_empty())
	if scope and (scope != last_scope or not _available(get_viewport().gui_get_focus_owner(), scope)):
		_focus(scope)
	last_scope = scope


func _direction(scope: Node, focused: Control, side: Side) -> void:
	if not focused:
		return
	if visible and restart_dialog and side in [SIDE_LEFT, SIDE_RIGHT]:
		var row := restart_button.get_parent()
		row.get_child(0 if side == SIDE_LEFT else 1).grab_focus()
		return
	var next := focused.find_valid_focus_neighbor(side)
	if _available(next, scope):
		next.grab_focus()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var code: int = event.keycode
	var accept: bool = code in [KEY_ENTER, KEY_KP_ENTER]
	var scope := _scope()
	var game = app.get_node_or_null("Main")
	var playing: bool = game != null and not game.game_over
	if not event.pressed:
		held_navigation.erase(code)
		_sync_input_block()
		return
	if accept and (event.echo or held_navigation.has(code)):
		get_viewport().set_input_as_handled()
		return
	if (code == KEY_P or (code == KEY_ESCAPE and playing and not game.can_process() and not scope)) and playing and (visible or not scope):
		get_viewport().set_input_as_handled()
		if not event.echo and (not visible or pause_page) and not game.game_over:
			if visible:
				close()
			else:
				pause_run(game)
		return
	if scope:
		if event.is_action_pressed("ui_cancel") and _active_replay():
			get_viewport().set_input_as_handled()
			if not event.echo:
				_active_replay()._stop()
			return
		if visible and event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			if not event.echo:
				cancel.call()
			return
		if not accept and not DIRECTIONS.has(code) and code != KEY_SPACE:
			return
		var focused := _focus(scope)
		if (focused is LineEdit and focused.is_editing()) or focused is TextEdit:
			return
		get_viewport().set_input_as_handled()
		held_navigation[code] = true
		_sync_input_block()
		if DIRECTIONS.has(code):
			if focused is HSlider and code in [KEY_LEFT, KEY_RIGHT]:
				focused.value += 1 if code == KEY_RIGHT else -1
			else:
				_direction(scope, focused, DIRECTIONS[code])
		elif accept and focused is LineEdit:
			focused.edit()
		elif accept and not event.echo and focused is BaseButton:
			if focused is OptionButton:
				focused.show_popup()
			else:
				if focused.toggle_mode:
					focused.button_pressed = not focused.button_pressed
				focused.pressed.emit()
		return
	if accept and playing:
		get_viewport().set_input_as_handled()
		if not event.echo:
			held_navigation[code] = true
			if game.network_round or game.multiplayer_active:
				confirm_leave()
			else:
				request_restart(game)
	elif DIRECTIONS.has(code) and game and not get_viewport().gui_get_focus_owner() is LineEdit:
		# Keep the arrow action available to gameplay polling without moving HUD focus.
		get_viewport().set_input_as_handled()


func request_restart(game) -> void:
	if game.game_over:
		app.restart_attempt(game)
		return
	if restart_dialog:
		return
	return_to_pause = visible and get_tree().paused
	restart_dialog = true
	if game.local_mode == "campaign":
		_open("Restart Level?", "Start this level again with all its pieces?")
	else:
		_open("Restart Run?", "Are you sure you want to restart?\n\nYour current run will end, but your high score will be preserved.")
	cancel = func():
		restart_dialog = false
		if return_to_pause:
			pause_run(game)
		else:
			close()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	_button("Cancel", cancel, true, row)
	restart_button = _button("Restart", app.restart_attempt.bind(game), true, row)
	restart_button.grab_focus()


func _clear_options() -> void:
	pause_page = false
	screen_toggle = null
	if is_instance_valid(settings_options):
		settings_options.hide()
		settings_options.reparent(app.menu.main_content)
		app.menu.main_content.move_child(settings_options, app.menu.mode_list.get_parent().get_index())
		settings_options = null


func _open(title: String, detail: String) -> void:
	_clear_options()
	for child in body.get_children():
		if child != message:
			body.remove_child(child)
			child.queue_free()
	var heading := Label.new()
	heading.theme_type_variation = &"H1"
	heading.text = title
	body.add_child(heading)
	body.move_child(heading, 0)
	message.show()
	message.text = detail
	show()
	var game = app.get_node_or_null("Main")
	get_tree().paused = not (game and (game.network_round or game.multiplayer_active))
	_sync_input_block()


func _button(caption: String, action: Callable, enabled := true, parent: Container = null) -> Button:
	var button := Button.new()
	button.text = caption
	button.disabled = not enabled
	button.theme_type_variation = &"ModeButton"
	button.custom_minimum_size.y = 64
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parent if parent else body).add_child(button)
	button.pressed.connect(action)
	if parent == null and enabled and not _available(get_viewport().gui_get_focus_owner(), body):
		# The dialog may close or change before the deferred call.
		_focus.call_deferred(body)
	return button


func _exit_tree() -> void:
	get_viewport().remove_meta("menu_blocks_piece_input")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held_navigation.clear()


func close() -> void:
	_clear_options()
	restart_dialog = false
	hide()
	get_tree().paused = false
	_sync_input_block()


func configure_generation(start: Callable, online := false, reset := false) -> void:
	if not Prefs.values.get("show_generation",false):
		generation = preload("res://scripts/piece_draw.gd").OPTIONS.duplicate(true)
		start.call()
		return
	_open("Infinite settings","Weights are relative. The opening piece is medium or larger.")
	if online:
		get_tree().paused = false
	cancel = close
	var editor := preload("res://scripts/generation_settings.gd").new()
	body.add_child(editor)
	editor.populate(preload("res://scripts/piece_draw.gd").OPTIONS if reset else generation)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	_button("Start",func():
		var problem := editor.problem()
		if problem != "":
			message.text = problem
			return
		generation = editor.options.duplicate(true)
		close()
		start.call()
	,true,actions)
	_button("Defaults",configure_generation.bind(start,online,true),true,actions)
	_button("Back",close,true,actions)


func enter_challenge() -> void:
	_open("Friend challenge", "Paste the challenge code your friend sent you.")
	cancel = close
	var input := TextEdit.new()
	input.custom_minimum_size = Vector2(500, 120)
	input.placeholder_text = "Paste challenge code here"
	body.add_child(input)
	_button("Start challenge", func():
		var data: Dictionary = preload("res://scripts/friend_challenge.gd").decode(input.text)
		if data.is_empty():
			message.text = "That challenge code is invalid or incomplete."
			return
		variant = data.variant
		close()
		app.start_friend_challenge(data)
	)
	_button("Back", close)


func choose(version := 1) -> void:
	variant = version
	var data := Save.read(Save.slot(variant))
	var has_slot := FileAccess.file_exists(Save.slot(variant))
	if not has_slot:
		app._start_local_game()
		return
	_open(["High Rise","Stack Forge"][variant-1], "Saved run unavailable." if data.is_empty() else
		_run_summary(data.count, data.best) + "\nContinue uses this save. Save & Quit again before leaving.")
	cancel = close
	if not data.is_empty():
		_button("Continue", _resume)
	_button("New run", _confirm_new)
	_button("Back", close)


func choose_recreation(root_path := "user://diagnostics") -> void:
	var recent := preload("res://scripts/infinite_diagnostics.gd").recent(root_path)
	var entries: Array = recent.get("entries", [])
	_open("Recreate a drop", "Choose a recent piece to practice its saved placement." if not entries.is_empty() else "No captured drops yet. Play Infinite to record them.")
	cancel = close
	if not entries.is_empty():
		var choices := OptionButton.new()
		for entry in entries:
			choices.add_item("%s · Piece %d · %s" % [str(entry.get("started_at", "Run")).replace("T", " "), entry.piece_number, entry.shape])
			choices.set_item_metadata(choices.item_count - 1, entry.path)
		choices.select(choices.item_count - 1)
		body.add_child(choices)
		_button("Recreate", func(): app._recreate_drop(str(choices.get_item_metadata(choices.selected))))
	_button("Back", close)


func _confirm_new() -> void:
	_open("New run?", "Starting over removes the saved tower.")
	cancel = choose.bind(variant)
	_button("Back", choose.bind(variant))
	_button("Discard save and start",configure_generation.bind(_discard_and_start))


func _discard_and_start() -> void:
	if DirAccess.remove_absolute(Save.slot(variant)) != OK:
		_open("New run","Could not remove your save.")
		cancel = close
		_button("Back",close)
		return
	close()
	app._start_quick_play("infinite")


func _resume() -> void:
	var game = app._replace_game(false, "infinite")
	if not Save.consume(game):
		game.queue_free()
		message.text = "Could not load this save."
		return
	# Consuming the save restores both the original rules and auto-lock setting.
	game.personal_best = app.arena.config.get_value(app._infinite_scope(game), "best_height_cm", 0)
	app.local_mode = "infinite"
	app.menu.hide()
	app.audio_manager.play_gameplay_music()
	close()


func confirm_leave() -> void:
	cancel = match_menu if visible else close
	_open("Leave match?", "You will disconnect from this match. Leaving counts as a forfeit.")
	_button("Cancel", cancel).grab_focus()
	_button("Leave match", app.arena.leave)


func match_menu() -> void:
	_open("Match menu", "The match continues while this menu is open.")
	cancel = close
	pause_page = true
	_button("Resume", close).grab_focus()
	_button("Settings", func(): settings(app.get_node("Main")))
	_button("Leave match", confirm_leave)


func _run_summary(count: int, height_cm: int) -> String:
	var pieces := "1 piece" if count == 1 else "%d pieces" % count
	return "%s · Best %.2f m" % [pieces, height_cm / 100.0]


func pause_run(game) -> void:
	if game.network_round or game.multiplayer_active:
		match_menu()
		return
	if game.local_mode != "infinite" and not game.run.variant and game.local_mode != "campaign":
		_open("Game paused", "")
		cancel = close
		pause_page = true
		_button("Resume", close).grab_focus()
		_button("Settings", settings.bind(game))
		_button("Restart", request_restart.bind(game))
		_button("Main Menu", confirm_exit.bind(game, true))
		return
	if game.local_mode == "campaign":
		_open("Level paused", game.campaign_level_name)
		cancel = close
		_button("Resume", close)
		pause_page = true
		_button("Settings", settings.bind(game))
		_button("Restart Level", request_restart.bind(game))
		_button("Level Select", confirm_exit.bind(game, false))
		_button("Main Menu", confirm_exit.bind(game, true))
		return
	var can_save: bool = Save.allowed(game) and not game.practice_run
	_open(["High Rise paused","Stack Forge paused"][variant-1], _run_summary(game.run.count, game.best_height) if can_save
		else "Resume and wait for the piece to settle before saving.")
	cancel = close
	_button("Resume", close)
	pause_page = true
	_button("Settings", settings.bind(game))
	_button("Save & Quit", func():
		if not Save.write(game):
			message.text = "Could not save. Your run is still open."
			return
		close()
		app._exit_to_menu()
	, can_save)
	_button("Main Menu", confirm_exit.bind(game, true))


func confirm_exit(game, home: bool) -> void:
	_open("Leave attempt?", "Unsaved progress in this attempt will be lost. Completed levels and high scores are kept.")
	cancel = pause_run.bind(game)
	_button("Cancel", cancel).grab_focus()
	_button("Main Menu" if home else "Level Select", func():
		if game.run.variant:
			app._record_infinite_result(game)
		close()
		if home:
			app._main_menu()
		else:
			app._exit_to_menu()
	)


func _section(title: String) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	label.add_theme_font_size_override("font_size", 21)
	body.add_child(label)


func _save_preferences() -> void:
	if not Prefs.save():
		message.show()
		message.text = "Storage unavailable. Changes apply for this session."


func settings(game = null) -> void:
	_open("Settings", "")
	message.hide()
	var online: bool = game != null and (game.network_round or game.multiplayer_active)
	cancel = match_menu if online else (pause_run.bind(game) if game else close)
	var first: HSlider = null
	for key in Prefs.LABELS:
		if key == "master" or key == "orbit":
			_section("Audio" if key == "master" else "Camera")
		var row := HBoxContainer.new()
		body.add_child(row)
		var caption := Label.new()
		row.add_child(caption)
		caption.custom_minimum_size.x = 220
		caption.text = Prefs.LABELS[key]
		var slider := HSlider.new()
		row.add_child(slider)
		slider.name = key
		slider.custom_minimum_size = Vector2(240, 30)
		slider.min_value = Prefs.minimum(key)
		slider.max_value = 200 if slider.min_value else 100
		slider.value = Prefs.values[key]
		var percent := Label.new()
		row.add_child(percent)
		percent.custom_minimum_size.x = 62
		percent.text = "%d%%" % slider.value
		slider.value_changed.connect(func(value):
			Prefs.update(key, value)
			percent.text = "%d%%" % value
			Prefs.apply_audio(app.audio_manager)
			_save_preferences()
		)
		if not first:
			first = slider
	if OS.has_feature("web"):
		var scroll := OptionButton.new()
		for choice in ["Scroll input · Auto", "Scroll input · Trackpad", "Scroll input · Mouse wheel"]:
			scroll.add_item(choice)
		scroll.select(Prefs.values.scroll)
		scroll.item_selected.connect(func(index):
			Prefs.values.scroll = index
			_save_preferences()
		)
		body.add_child(scroll)
	_section("Display")
	screen_toggle = CheckBox.new()
	screen_toggle.text = "Fullscreen"
	screen_toggle.button_pressed = app.is_fullscreen()
	screen_toggle.pressed.connect(app._toggle_screen)
	var display := HBoxContainer.new()
	body.add_child(display)
	display.add_child(screen_toggle)
	var setup := CheckBox.new()
	setup.text = "Show settings before Infinite"
	setup.button_pressed = Prefs.values.get("show_generation",false)
	setup.toggled.connect(func(enabled):
		Prefs.values.show_generation = enabled
		_save_preferences()
	)
	display.add_child(setup)
	_section("Infinite")
	var auto_lock := CheckBox.new()
	auto_lock.text = "Auto-lock below the latest 18 pieces (next run)"
	auto_lock.button_pressed = Prefs.values.get("auto_lock", false)
	auto_lock.toggled.connect(func(enabled):
		Prefs.values.auto_lock = enabled
		_save_preferences()
	)
	body.add_child(auto_lock)
	if not game:
		settings_options = app.menu.main_content.get_node("Options")
		if not settings_options.has_meta("ordered"):
			settings_options.set_meta("ordered", true)
			settings_options.move_child(app.menu.gizmo, -1)
			settings_options.move_child(settings_options.get_node("Info"), -1)
			if app.menu.gizmo.visible:
				_section("Mouse controls")
				var label := body.get_child(-1)
				label.reparent(settings_options)
				settings_options.move_child(label, app.menu.gizmo.get_index())
		settings_options.reparent(body)
		settings_options.show()
	elif not online and not preload("res://scripts/playtest.gd").restricted():
		_section("Developer")
		var physics := CheckBox.new()
		physics.text = "Show active piece physics controls"
		var panel = game.get_node("GameHUD/PhysicsPanel")
		physics.button_pressed = panel.visible
		physics.toggled.connect(panel.set_visible)
		body.add_child(physics)
	_button("Restore Default Settings", func():
		Prefs.values.show_generation = false
		Prefs.values.auto_lock = false
		Prefs.values.scroll = 0
		for key in Prefs.LABELS:
			Prefs.update(key, 100)
		Prefs.apply_audio(app.audio_manager)
		if not app.is_fullscreen():
			app._toggle_screen()
		Prefs.values.fullscreen = app.is_fullscreen()
		settings(app.get_node("Main") if online else game)
		_save_preferences()
	)
	_button("Back", cancel)
	if game and not online:
		_button("Main Menu", confirm_exit.bind(game, true))
	first.grab_focus()
