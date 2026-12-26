extends RefCounted

const Pieces = preload("res://native_piece_factory.gd")
const CRIMSON := "crimson_dodecahedron"
const CYBER := "cyber_black_icosahedron"
const TEAL := Color("#36D8D0")
const CRIMSON_GLOW := Color("#FF304F")
const STYLES := {
	CRIMSON: [Color("#252A34"), Color("#596477"), CRIMSON_GLOW, CRIMSON_GLOW],
	CYBER: [Color("#101318"), Color("#30343B"), Color("#454B53"), TEAL],
}


static func geometry(id: String) -> Dictionary:
	if id == CRIMSON:
		return Pieces._dodecahedron_data()
	return Pieces._icosahedron_data()


static func body_mesh(polyhedron: Dictionary) -> ArrayMesh:
	return Pieces._mesh_from_faces(polyhedron.vertices, polyhedron.faces)


static func coding_strokes(id: String, time: float) -> Array[PackedVector2Array]:
	if id == CRIMSON:
		var marks: Array[PackedVector2Array] = [
			PackedVector2Array([Vector2(-39, -12), Vector2(-17, 0), Vector2(-39, 12)]),
		]
		if fmod(time, 1.35) < 0.95:
			marks.append(PackedVector2Array([Vector2(1, 13), Vector2(36, 13)]))
		return marks
	var pulse := sin(time * 3.0) * 3.0
	return [
		PackedVector2Array([Vector2(-26, -11), Vector2(-44, 1), Vector2(-26, 13)]),
		PackedVector2Array([Vector2(7, -16 + pulse), Vector2(-7, 17 + pulse)]),
		PackedVector2Array([Vector2(26, -11), Vector2(44, 1), Vector2(26, 13)]),
	]
