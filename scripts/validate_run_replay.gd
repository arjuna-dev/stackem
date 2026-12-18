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
	board.run.variant = 1
	board.start_local_game("infinite")
	await create_timer(1.4).timeout
	board._confirm_solo_height(board.run.CAP_CM)
	paused = true
	var replay = board.replay
	if replay.frames.size() < 2 or not replay.victory or replay.victory.get_size() != Vector2i(root.get_texture().get_size()):
		push_error("Missing recording or full resolution screenshot")
		quit(1)
		return
	var path := OS.get_temp_dir().path_join("stackem_replay_%d" % OS.get_process_id())
	var png: Error = replay.victory.save_png(path + ".png")
	var avi: Error = replay.Movie.write(path + ".avi", replay.frames, replay.resolution, replay.SPEED / replay.interval)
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
	await create_timer(1.0).timeout
	if not valid or replay.cursor != -1 or not paused:
		push_error("Export or paused playback failed")
		quit(1)
		return
	print("Replay export, screenshot and paused playback passed")
	quit()
