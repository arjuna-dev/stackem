extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app.infinite_menu.variant = 2
	var board = app._replace_game(false, "infinite")
	board.undo_slot = "user://forge-undo-test-%d.run" % OS.get_process_id()
	board.placement_checks_enabled = false
	board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	board.run.upcoming = board.run.current.duplicate(true)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	for remaining in [2, 1, 0]:
		var piece = board.current_stackable
		piece.global_position = Vector3(0, 2, 0)
		piece.sync_manual_transform()
		board._request_drop()
		for i in 360:
			await physics_frame
			if board.run.count == 1:
				break
		assert(board.run.count == 1 and board.undo_ready)
		board._request_undo()
		board = app.get_node("Main")
		assert(board.undo_left == remaining and board.run.count == 0)
		assert(board.current_stackable and not board.current_stackable.is_dropped)
		assert(not board.undo_ready)
		assert(board.undo_button.disabled)
	assert(board.undo_left == 0)
	app.get_node("AudioManager").stop_all()
	app.queue_free()
	await process_frame
	print("Forge undo passed")
	quit()
