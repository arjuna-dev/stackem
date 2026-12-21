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
	var overlay = board.get_node_or_null("Countdown")
	if not overlay or board.can_process():
		push_error("Missing countdown before play")
		quit(1)
		return
	for n in [3,2,1]:
		assert(overlay.label.text == str(n))
		assert(not board.can_process())
		await create_timer(1.0).timeout
	assert(board.can_process())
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
	print("Countdown and quit passed")
	quit()
