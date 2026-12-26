extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1920, 1080)
	root.notify_mouse_entered()
	var app = load("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app._enter_game("guest")
	await process_frame
	await process_frame
	var panel = app.get_node("LeaderboardPanel")
	var config: ConfigFile = app.arena.config
	config.set_value(preload("res://game_modes.gd").board_scope("high_rise"), "history", [{"score":4567,"count":12}])
	var button: Button = panel.get_node("OpenButton")
	var pos := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion, true)
	await process_frame
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	if not panel.drawer.visible:
		push_error("Leaderboard click did not open drawer")
		quit(1)
		return
	assert(panel.drawer.get_rect().size == root.get_visible_rect().size, "Leaderboard fills the screen")
	assert(panel.rows.get_child_count() == 3, "Opening the board shows saved scores without a server")
	panel.view_select.select(1)
	panel._render_online({"records":{}})
	assert(panel.status.text.contains("No scores"), "Empty server leaderboard is displayed")
	panel.view_select.select(1)
	panel._show_error("Leaderboard request failed (HTTP 500).")
	assert(panel.view_select.selected == 0 and panel.rows.get_child_count() == 3,
		"Server failure falls back to saved scores")
	panel._render({"records":[{"username":"Rival", "owner_id":"rival-id", "score":1234,
		"metadata":{"pieces":5, "elapsed_ms":65000, "played_at":1700000000000, "challenge":true,
		"powers":{"swap":1,"undo":0,"lock":1,"glue":0}}}]})
	var row: Button = panel.rows.get_child(1)
	var detail: VBoxContainer = panel.rows.get_child(2)
	assert(not detail.visible and row.get_child(0).get_child_count() == 5)
	row.pressed.emit()
	assert(detail.visible and detail.get_child(0).text.contains("Swap 1"))
	var received := []
	panel.challenge_requested.connect(func(scope, owner, code): received.append([scope, owner, code]))
	detail.get_child(1).pressed.emit()
	assert(received.size() == 1 and received[0][1] == "rival-id")
	print("Leaderboard click passed")
	app.queue_free()
	await process_frame
	quit()
