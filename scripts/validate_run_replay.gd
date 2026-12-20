extends SceneTree

func _initialize() -> void:
	var replay = preload("res://scripts/run_replay.gd").new()
	var frame := Image.create(40, 20, false, Image.FORMAT_RGB8)
	frame.fill(Color.RED)
	replay._sample(frame)
	assert(replay.frames.size() == 1)
	assert(replay.resolution == Vector2i(40, 20))
	assert(replay._frames() == replay.frames)
	assert(replay.film != null)
	var decoded := Image.new()
	assert(decoded.load_jpg_from_buffer(replay.frames[0]) == OK)
	assert(decoded.get_size() == replay.resolution)
	replay.free()
	print("Replay capture passed")
	quit()
