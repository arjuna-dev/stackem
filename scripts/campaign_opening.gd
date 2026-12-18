extends Node3D

const Factory = preload("res://native_piece_factory.gd")
const DEPTH := 1.5
var top := StaticBody3D.new()
var walls := StaticBody3D.new()
var profile: PackedVector2Array
var entered := false
var resting := 0.0


func build(level: Dictionary) -> void:
	if level.opening == "square":
		var w: float = level.half_width
		profile = PackedVector2Array([Vector2(-w,-w),Vector2(w,-w),Vector2(w,w),Vector2(-w,w)])
	else:
		profile = Factory._star_profile(level.points, 1.2 * level.scale, 0.48 * level.scale)
	var surface := PackedVector3Array()
	var interior := PackedVector3Array()
	# Each sector runs from a profile edge to the outer perimeter.
	for i in profile.size():
		var a := Vector3(profile[i-1].x, 0, profile[i-1].y)
		var b := Vector3(profile[i].x, 0, profile[i].y)
		var c := a.normalized() * 70
		var d := b.normalized() * 70
		surface.append_array([a,b,c,b,d,c])
		var low_a := a + Vector3.DOWN * DEPTH
		var low_b := b + Vector3.DOWN * DEPTH
		interior.append_array([a,low_a,b,b,low_a,low_b])
	_surface(top, surface, Color("34464d"))
	_surface(walls, interior, Color("62ebc9"))


func _surface(body: StaticBody3D, faces: PackedVector3Array, color: Color) -> void:
	var collision := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	collision.shape = shape
	body.add_child(collision)
	var visual := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for point in faces:
		mesh.surface_add_vertex(point)
	mesh.surface_end()
	visual.mesh = mesh
	body.add_child(visual)
	add_child(body)


func check(piece, delta: float) -> String:
	var contacts = piece.get_colliding_bodies()
	if contacts.has(top):
		var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
		for i in state.get_contact_count():
			if state.get_contact_collider(i) == top.get_rid():
				return "Hit the top surface."
	var center: Vector3 = piece.global_position
	if center.y <= 0 and not entered:
		if not Geometry2D.is_point_in_polygon(Vector2(center.x, center.z), profile):
			return "Missed the opening."
		entered = true
	if entered and piece.get_world_top_y() < -DEPTH:
		entered = false
		resting = 0
		return "passed"
	var stopped: bool = piece.sleeping or (piece.linear_velocity.length() < 0.01 and piece.angular_velocity.length() < 0.01)
	resting = resting + delta if stopped and contacts.has(walls) else 0.0
	return "Lodged inside the opening." if resting >= 3.0 else ""
