extends SceneTree

func _initialize() -> void:
	var replay = preload("res://scripts/run_replay.gd").new()
	assert(not replay.has_method("_construction"), "Full game recording still enabled")
	assert(not replay.has_method("_save_build") and not replay.has_method("_sample"))
	assert(replay.film != null and replay._frames().is_empty())
	replay._process(60)
	assert(replay._frames().is_empty())
	var frame := Image.create(40,20,false,Image.FORMAT_RGB8)
	frame.fill(Color.RED)
	replay.cinema.append(frame.save_jpg_to_buffer())
	var decoded := Image.new()
	assert(decoded.load_jpg_from_buffer(replay._frames()[0]) == OK)
	assert(decoded.get_size() == frame.get_size())
	replay.free()
	print("Replay capture passed")
	quit()
