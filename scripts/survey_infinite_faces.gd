extends SceneTree

func _initialize() -> void:
	for entry in preload("res://native_piece_catalog.gd").PIECES:
		var model = preload("res://native_piece_factory.gd").create(entry.name)
		var data = preload("res://scripts/infinite_faces.gd").profile(model)
		print(entry.name, " | ", snappedf(data.radius, 0.01), " | ", data.axis)
		model.free()
	quit()
