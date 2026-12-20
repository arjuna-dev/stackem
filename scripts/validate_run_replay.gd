extends SceneTree

# Requires a rendered viewport. Run with --windowed --resolution 960x540.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("Replay capture requires a display")
		quit()
		return
	var board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	var data = preload("res://game_levels.gd").level(0)
	board.start_local_game("campaign", 0, 1, data.pieces, data.name)
	await process_frame
	for i in 3:
		var piece = board.stackable_objects[i]
		piece.is_dropped = true
		piece.position = Vector3(0, 1.32 + i * 2, 0)
	board.dropped_count = 3
	board.terrain.height_cm = 600
	board.terrain.finish(true, "Stable")
	var replay = board.replay
	await RenderingServer.frame_post_draw
	await process_frame
	await replay._render_video()
	if replay.frames.size() != 150 or not replay.victory or replay.victory.get_size() != Vector2i(1200, 1500):
		push_error("Missing video or postcard")
		quit(1)
		return
	var path := OS.get_temp_dir().path_join("stackem_replay_%d" % OS.get_process_id())
	var png: Error = replay.victory.save_png(path + ".png")
	var avi: Error = replay.Movie.write(path + ".avi", replay.frames, replay.resolution, replay.FPS)
	var valid := png == OK and avi == OK
	if valid:
		var movie := FileAccess.open(path + ".avi", FileAccess.READ)
		valid = movie.get_buffer(4).get_string_from_ascii() == "RIFF" and movie.get_32() == movie.get_length() - 8
		valid = valid and Image.load_from_file(path + ".png").get_size() == replay.victory.get_size()
		movie.close()
	for ext in [".png", ".avi"]:
		DirAccess.remove_absolute(path + ext)
	replay.watch.pressed.emit()
	valid = valid and replay.cursor == 0
	await create_timer(5.2).timeout
	if not valid or replay.cursor != -1 or not paused:
		push_error("Export or paused playback failed")
		quit(1)
		return
	board.free()
	paused = false
	board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	board.start_local_game("campaign", 0, 1, data.pieces, data.name)
	var falling = board.stackable_objects[0]
	falling.is_dropped = true
	replay = board.replay
	for i in 61:
		replay.elapsed = i / 10.0
		falling.position = Vector3(0, 8.0 - replay.elapsed, 0)
		replay._sample()
	board.terrain.finish(false, "Fell")
	var model = replay.models[falling.get_instance_id()]
	replay._pose(0)
	valid = replay.tower.has_volume() and is_equal_approx(model.position.y, 7.0)
	replay._pose(0.75)
	valid = valid and is_equal_approx(model.position.y, 2.5)
	replay._pose(1)
	if not valid or not is_equal_approx(model.position.y, 2.0) or replay.victory:
		push_error("Loss replay timing failed")
		quit(1)
		return
	print("Replay export, postcard, paused playback and slow motion passed")
	quit()
