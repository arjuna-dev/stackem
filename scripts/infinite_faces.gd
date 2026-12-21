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
