extends SceneTree

# Regenerate with godot --headless --script res://scripts/measure_piece_gaps.gd
# after changing the catalog or collision geometry. A cell's bounding box
# underestimates clearance, so uncertain shapes pass through the screen.
const Draw = preload("res://scripts/piece_draw.gd")


static func clearance(shape: String) -> float:
	var model := Draw.Parts.build({"shape":shape, "scale":Vector3.ONE, "angle":0.0})
	var gap := INF
	for part in model.get_children():
		if part.name.ends_with("-convcolonly"):
			var bounds: AABB = part.mesh.get_aabb()
			gap = minf(gap, Vector3.ZERO.clamp(bounds.position, bounds.end).length())
	model.free()
	return gap if is_finite(gap) else 0.0


func _initialize():
	var gaps := {}
	for family in Draw.FAMILIES:
		for shape in Draw.Groups.data[family]:
			var gap := clearance(shape)
			if gap > 0.001:
				gaps[shape] = gap
	var file := FileAccess.open("res://piece_gaps.json", FileAccess.WRITE)
	file.store_line(JSON.stringify(gaps, "  "))
	file.close()
	quit()
