extends SceneTree

func _initialize():
	run.call_deferred()


func run():
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app._enter_game("")
	app._start_local_game()
	await process_frame
	await process_frame
	var board = app.get_node("Main")
	assert(board.has_method("debug_run_header") and board.has_method("debug_event_line"))
	assert("GAME START" in board.debug_run_header("infinite", false))
	assert("PIECE 5" in board.debug_event_line("released", {"piece_number":5, "shape":"cone"}))
	assert(not board.has_node("Countdown") and board.can_process())
	board.run.count = 1
	app.infinite_menu.pause_run(board)
	assert(app.infinite_menu.message.text.begins_with("1 piece ·"), "A one-piece pause must use the singular count")
	app.infinite_menu.close()
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var prompt = app.get_node_or_null("QuitPrompt")
	if not prompt or not prompt.visible:
		push_error("Quit request needs confirmation")
		quit(1)
		return
	assert(paused)
	prompt.hide()
	assert(not paused and board.can_process())
	paused = true
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	prompt.hide()
	assert(paused)
	paused = false
	board.network_round = true
	root.close_requested.emit()
	assert(prompt.visible and not paused and "forfeit" in prompt.dialog_text)
	prompt.hide()
	board.network_round = false
	board.run.count = 7
	board._confirm_solo_height(1234)
	app.queue_free()
	await process_frame
	print("Immediate start and quit passed")
	quit()
