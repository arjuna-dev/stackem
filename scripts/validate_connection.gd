extends SceneTree

func _initialize() -> void:
	var arena = preload("res://frontend/multiplayer/arena.gd").new()
	assert(arena.health_url(" http://192.168.1.2:7350/ ") == "http://192.168.1.2:7350/healthcheck")
	assert(arena.health_url("192.168.1.2") == "")
	assert(arena.health_url("https://") == "")
	arena.free()
	print("Connection check passed")
	quit()
