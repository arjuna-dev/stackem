extends CanvasLayer

const Save = preload("res://scripts/infinite_save.gd")
var variant := 1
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


func _input(event: InputEvent) -> void:
	var game = app.get_node_or_null("Main")
	if event is InputEventKey and event.pressed and game and (game.run.variant or game.local_mode == "campaign"):
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_P]:
			get_viewport().set_input_as_handled()
			if event.echo:
				return
			if event.keycode == KEY_P:
				if not restart_dialog and not game.game_over:
					if visible:
						close()
					else:
						pause_run(game)
			elif game.campaign_completed:
				return
			elif restart_dialog:
				app.restart_attempt(game)
			else:
				request_restart(game)
			return
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel.call()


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
	_button("Cancel", cancel)
	_button("Restart", app.restart_attempt.bind(game))


func _open(title: String, detail: String) -> void:
	for child in body.get_children():
		if child != message:
			body.remove_child(child)
			child.queue_free()
	var heading := Label.new()
	heading.theme_type_variation = &"H1"
	heading.text = title
	body.add_child(heading)
	body.move_child(heading, 0)
	message.text = detail
	show()
	get_tree().paused = true


func _button(caption: String, action: Callable, enabled := true) -> void:
	var button := Button.new()
	button.text = caption
	button.disabled = not enabled
	button.theme_type_variation = &"ModeButton"
	button.custom_minimum_size.y = 64
	body.add_child(button)
	button.pressed.connect(action)
	if body.get_child_count() == 3:
		var focus := func():
			if is_instance_valid(button) and button.is_inside_tree() and visible:
				button.grab_focus()
		focus.call_deferred()


func close() -> void:
	restart_dialog = false
	hide()
	get_tree().paused = false


func choose(version := 1) -> void:
	variant = version
	var data := Save.read(Save.slot(variant))
	var has_slot := FileAccess.file_exists(Save.slot(variant))
	if not has_slot:
		app._start_local_game()
		return
	_open("Infinite V%d" % variant, "Saved run unavailable." if data.is_empty() else
		"%d pieces · Best %.2f m\nContinue uses this save. Save & Quit again before leaving." % [data.count, data.best/100.0])
	cancel = close
	if not data.is_empty():
		_button("Continue", _resume)
	_button("New run", _confirm_new)
	_button("Back", close)


func _confirm_new() -> void:
	_open("New run?", "Starting over removes the saved tower.")
	cancel = choose.bind(variant)
	_button("Back", choose.bind(variant))
	_button("Discard save and start", func():
		if DirAccess.remove_absolute(Save.slot(variant)) != OK:
			message.text = "Could not remove your save."
			return
		close()
		app._start_local_game()
	)


func _resume() -> void:
	var game = app._replace_game(false, "infinite")
	if not Save.consume(game):
		game.queue_free()
		message.text = "Could not load this save."
		return
	app.local_mode = "infinite"
	app.menu.hide()
	app.audio_manager.play_gameplay_music()
	close()


func pause_run(game) -> void:
	if game.local_mode == "campaign":
		_open("Level paused", game.campaign_level_name)
		cancel = close
		_button("Resume", close)
		_button("Restart Level", request_restart.bind(game))
		_button("Level Select", func():
			close()
			app._exit_to_menu()
		)
		return
	var ready := Save.allowed(game)
	_open("Infinite V%d paused" % variant, "%d pieces · Best %.2f m" % [game.run.count,game.best_height/100.0] if ready
		else "Resume and wait for the piece to settle before saving.")
	cancel = close
	_button("Resume", close)
	_button("Save & Quit", func():
		if not Save.write(game):
			message.text = "Could not save. Your run is still open."
			return
		close()
		app._exit_to_menu()
	, ready)
	_button("Quit without saving", func():
		close()
		app._exit_to_menu()
	)
