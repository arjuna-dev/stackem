extends RefCounted

# A feature tag works on any target. A missing tag on Web must never enable tools.
static func restricted() -> bool:
	return OS.has_feature("playtesting") or OS.has_feature("web") or "--playtesting" in OS.get_cmdline_user_args()


static func apply_defaults(piece, friction: float, tower := true) -> void:
	const Tower = preload("res://scripts/infinite_tower.gd")
	const Materials = preload("res://physics_material_catalog.gd")
	piece.set_face_snapping(false)
	piece.apply_physics_settings(0, friction, not tower, false,
		Tower.ANGULAR if tower else 0.05, Tower.LINEAR if tower else 0.05)
	piece.set_density(Materials.MATERIALS[23].name)
