extends RefCounted

# Radius of a centred disk on the outermost coplanar patch, in metres.
# Convex support hulls also model multiple contact points on one plane.
static func radius(vertices: PackedVector3Array, up: Vector3) -> float:
	var basis := Basis(Quaternion(up, Vector3.UP))
	var high := -INF
	for point in vertices:
		high = maxf(high, point.dot(up))
	var points := PackedVector2Array()
	for point in vertices:
		if high - point.dot(up) < 0.003:
			var p := basis * point
			points.append(Vector2(p.x, p.z))
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4 or not Geometry2D.is_point_in_polygon(Vector2.ZERO, hull):
		return 0
	var result := INF
	for i in hull.size() - 1:
		result = minf(result, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, hull[i], hull[i+1]).length())
	return result


static func profile(model: Node) -> Dictionary:
	var vertices := PackedVector3Array()
	var face_axes: Array[Vector3] = [Vector3.UP]
	for part in model.get_children():
		if not part.name.ends_with("-convcolonly"):
			continue
		var faces: PackedVector3Array = part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a: Vector3 = part.transform * faces[i]
			var b: Vector3 = part.transform * faces[i+1]
			var c: Vector3 = part.transform * faces[i+2]
			for point in [a,b,c]:
				if not vertices.has(point):
					vertices.append(point)
			var axis := (b - a).cross(c - a).normalized()
			if axis.length_squared() > 0.9 and not face_axes.any(func(other): return absf(other.dot(axis)) > 0.99999):
				face_axes.append(axis)
	var best := {"radius":0.0, "axis":Vector3.UP}
	for axis in face_axes:
		var width := minf(radius(vertices, axis), radius(vertices, -axis))
		if width > best.radius + 0.001:
			best = {"radius":width, "axis":axis}
	return best


static var axes := {}


static func preferred_axis(piece) -> Vector3:
	if piece.downloaded_model.has_meta("recipe"):
		if not piece.has_meta("support_axis"):
			piece.set_meta("support_axis",profile(piece.downloaded_model).axis)
		return piece.get_meta("support_axis")
	if not axes.has(piece.piece_name):
		axes[piece.piece_name] = profile(piece.downloaded_model).axis
	return axes[piece.piece_name]


static func available(game) -> float:
	if game.stackable_objects.is_empty() or (game.run.count == 0 and not game.infinite_together):
		return 1.0
	# During spawning the held piece has already been appended.
	var top = game.stackable_objects.back()
	if not top.is_dropped:
		if game.stackable_objects.size() < 2:
			return 1.0
		top = game.stackable_objects[-2]
	var up: Vector3 = top.global_basis.inverse() * Vector3.UP
	var vertices := PackedVector3Array()
	for part in top.get_children():
		if part is CollisionShape3D and not part.disabled and part.shape is ConvexPolygonShape3D:
			for point in part.shape.points:
				vertices.append(part.transform * point)
	# Measure a slightly inclined patch in its own plane. Rotating a
	# measurement axis here never changes the body or its landing pose.
	var direction := up.normalized()
	var preferred: Vector3 = axes.get(top.piece_name, Vector3.UP)
	if absf(preferred.dot(direction)) >= cos(deg_to_rad(4.0)):
		direction = preferred if preferred.dot(direction) >= 0 else -preferred
	var width := radius(vertices, direction)
	# A disk through the tips overstates the solid area between the arms.
	if top.piece_name in ["cross prism", "star prism", "hexagrammic prism"]:
		width = minf(width, 0.45)
	# Penalize lateral drift over the live section. A narrow or uneven top
	# gets a light, broad recovery slab instead of another awkward shape.
	var base_index: int = game.anchored_count
	if game.run.variant:
		base_index = maxi(0, game.stackable_objects.size() - 18 - int(not game.stackable_objects.back().is_dropped))
	var base = game.stackable_objects[base_index]
	var delta: Vector3 = top.position - base.position
	return maxf(0.0, width - Vector2(delta.x, delta.z).length())
