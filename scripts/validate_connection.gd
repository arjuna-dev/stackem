extends SceneTree

func _initialize() -> void:
	var arena = preload("res://frontend/multiplayer/arena.gd").new()
	var config = preload("res://scripts/online_config.gd")
	var old := OS.get_environment("STACKEM_URL")
	OS.unset_environment("STACKEM_URL")
	arena.config.set_value("user","nakama_url","http://192.168.1.2:7350")
	arena.config.set_value("user","hosted_server_migrated",true)
	assert(arena._url() == config.PUBLIC_URL)
	OS.set_environment("STACKEM_URL",config.LOCAL_URL + "/")
	assert(arena._url() == config.LOCAL_URL)
	if old.is_empty():
		OS.unset_environment("STACKEM_URL")
	else:
		OS.set_environment("STACKEM_URL",old)
	arena.free()
	print("Connection check passed")
	quit()
