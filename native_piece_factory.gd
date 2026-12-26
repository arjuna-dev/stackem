class_name NativePieceFactory
extends RefCounted

const PolyhedraMap = preload("res://native_polyhedra_map.gd")

const SHOW_NATIVE_EDGE_LINES := true
const EDGE_NORMAL_DOT_THRESHOLD := 0.92
const EDGE_LINE_OFFSET_SCALE := 1.003


static func create_infinite(piece_name: String) -> Node3D:
	var model := create(piece_name)
	if piece_name.to_lower() == "cross prism":
		# Split the visible cross into three non-overlapping bars. One hull
		# would put invisible diagonal ramps across the four inside corners.
		for child in model.get_children():
			if child.name.ends_with("-convcolonly"):
				child.free()
		for side in [-1, 0, 1]:
			var bar := BoxMesh.new()
			bar.size = Vector3(0.7, 2.2, 0.7) if side == 0 else Vector3(0.75, 0.7, 0.7)
			_add_collision(model, bar, Transform3D(Basis.IDENTITY, Vector3(side * 0.725, 0, 0)), "arm_%d" % side)
	return model


static func create(piece_name: String) -> Node3D:
	var root = Node3D.new()
	root.name = piece_name
	var piece_seed = abs(piece_name.hash())
	var exact_resource = PolyhedraMap.RESOURCES.get(piece_name.to_lower(), "")
	if not exact_resource.is_empty():
		var imported_mesh = load(exact_resource)
		if imported_mesh is Mesh:
			_add_part(root, imported_mesh, Transform3D.IDENTITY, piece_name)
			return root
	if _is_swept_name(piece_name):
		_add_swept(root, piece_name)
		return root
	var exact_mesh = _special_mesh_for(piece_name)
	if exact_mesh != null:
		_add_part(root, exact_mesh, Transform3D.IDENTITY, piece_name)
		return root
	var family = _family_for(piece_name)
	match family:
		0:
			_add_part(root, _sphere_for(piece_name), Transform3D.IDENTITY, piece_name)
		1:
			_add_part(root, _box_for(piece_name), Transform3D.IDENTITY, piece_name)
		2:
			_add_part(root, _cylinder_for(piece_name), Transform3D.IDENTITY, piece_name)
		3:
			_add_part(root, _prism_for(piece_name), Transform3D.IDENTITY, piece_name)
		4:
			_add_compound(root, piece_name, piece_seed)
		5:
			_add_part(root, _capsule_for(piece_name), Transform3D.IDENTITY, piece_name)
		_:
			_add_part(root, _torus_for(piece_name), Transform3D.IDENTITY, piece_name)
	return root


static func _family_for(piece_name: String) -> int:
	var name = piece_name.to_lower()
	if (
		"torus" in name or "ring" in name or "annulus" in name
		or "washer" in name or "link" in name
	):
		return 6
	if (
		"capsule" in name or "pill" in name or "spherocylinder" in name
		or "spindle" in name or "lemon" in name
	):
		return 5
	if (
		"compound" in name or "cross" in name or "plus" in name
		or "piece" in name or "fork" in name or "hook" in name
		or "bridge" in name or "arch" in name or "jack" in name
		or "pod" in name or "connector" in name or "dumbbell" in name
		or "barbell" in name or "table" in name or "chair" in name
		or "stool" in name or "horseshoe" in name or "trident" in name
	):
		return 4
	if "prism" in name or "wedge" in name or "ramp" in name or "roof" in name:
		return 3
	if (
		"cylinder" in name or "cone" in name or "frustum" in name
		or "pyramid" in name or "bipyramid" in name or "cupola" in name
	):
		return 2
	if (
		"cube" in name or "block" in name or "slab" in name
		or "plate" in name or "beam" in name or "brick" in name
		or "frame" in name
	):
		return 1
	return 0


static func _add_part(
	root: Node3D,
	mesh: Mesh,
	transform: Transform3D,
	piece_name: String
) -> void:
	var visual = MeshInstance3D.new()
	visual.name = "%s_visual" % piece_name.to_snake_case()
	visual.mesh = mesh
	visual.transform = transform
	var material = StandardMaterial3D.new()
	var hue = float(abs(piece_name.hash()) % 1000) / 1000.0
	material.albedo_color = Color.from_hsv(hue, 0.62, 0.9)
	material.roughness = 0.82
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	visual.material_override = material
	root.add_child(visual)

	if SHOW_NATIVE_EDGE_LINES:
		var edge_mesh = _edge_mesh_for(mesh)
		if edge_mesh != null:
			var edge_visual = MeshInstance3D.new()
			edge_visual.name = "%s_edge_lines" % piece_name.to_snake_case()
			edge_visual.set_meta("native_edge", true)
			edge_visual.mesh = edge_mesh
			edge_visual.transform = transform.scaled_local(
				Vector3.ONE * EDGE_LINE_OFFSET_SCALE
			)
			edge_visual.material_override = _edge_line_material()
			edge_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(edge_visual)

	if mesh is TorusMesh:
		# Each pair of adjacent tube cross sections forms one convex rim segment.
		# Godot repeats the seam vertex at the end of each row.
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var stride: int = mesh.ring_segments + 1
		for i in mesh.rings:
			var points := vertices.slice(i * stride, (i + 2) * stride)
			_add_collision(root, _convex_hull_mesh(points), transform, "rim_%d" % i)
		return

	# A single convex hull would bridge the empty space between star tips.
	if piece_name.to_lower() in ["star prism", "hexagrammic prism"]:
		var count = 5 if piece_name.to_lower() == "star prism" else 6
		var profile = _star_profile(count, 1.2, 0.48)
		var center = PackedVector2Array()
		for i in range(0, profile.size(), 2):
			center.append(profile[i + 1])
			var tip = PackedVector2Array([profile[i - 1], profile[i], profile[i + 1]])
			_add_collision(root, _build_extruded_profile(tip, 0.65), transform, "tip_%d" % i)
		_add_collision(root, _build_extruded_profile(center, 0.65), transform, "core")
	else:
		_add_collision(root, mesh, transform, piece_name)


static func _add_collision(root: Node3D, mesh: Mesh, transform: Transform3D, piece_name: String) -> void:
	var collision = MeshInstance3D.new()
	collision.name = "%s_collision-convcolonly" % piece_name.to_snake_case()
	collision.mesh = mesh
	collision.transform = transform
	collision.visible = false
	root.add_child(collision)


static func _special_mesh_for(piece_name: String) -> ArrayMesh:
	var name = piece_name.to_lower()
	# Low-profile Infinite alternatives with a broad flat face on both sides.
	if name == "hexagonal slab":
		return _build_prism(6, 1.4, 0.55)
	if name == "octagonal slab":
		return _build_prism(8, 1.3, 0.55)
	var curved = _curved_mesh_for(name)
	if curved != null:
		return curved
	if "star" in name or "pentagram" in name or "hexagram" in name:
		var points = 6 if "hexagram" in name else 5
		return _build_extruded_profile(_star_profile(points, 1.2, 0.48), 0.65)
	var symbol_profile = _symbol_profile(name)
	if not symbol_profile.is_empty():
		return _build_extruded_profile(symbol_profile, 0.7)
	if name == "tetrahedron" or name == "triangular pyramid":
		return _build_tetrahedron()
	if name == "octahedron" or name == "square bipyramid":
		return _build_bipyramid(4, 1.0, 1.35)
	if name == "icosahedron":
		return _build_icosahedron()
	if name == "dodecahedron":
		return _build_dodecahedron()
	if name == "cuboctahedron":
		return _build_cuboctahedron()
	if name == "truncated octahedron":
		return _build_truncated_octahedron()
	if name == "rhombic dodecahedron":
		return _build_rhombic_dodecahedron()
	var sides = _polygon_sides(name)
	if "antiprism" in name:
		return _build_antiprism(sides, 1.0, 2.0)
	if "bipyramid" in name or "double pyramid" in name:
		return _build_bipyramid(sides, 1.0, 1.4)
	if "pyramid" in name and "truncated" not in name:
		return _build_frustum(sides, 1.0, 0.0, 2.4)
	if "frustum" in name or "truncated" in name and "pyramid" in name:
		return _build_frustum(sides, 1.1, 0.55, 2.0)
	if "prism" in name and "star" not in name:
		return _build_prism(sides, 1.0, 2.0)
	return null


static func _curved_mesh_for(name: String) -> ArrayMesh:
	if "quarter sphere" in name:
		return _build_uv_solid(
			Vector3.ONE, 0.0, PI * 0.5, 0.0, PI * 0.5, 12, 10, true
		)
	if (
		"hemisphere" in name or name == "dome" or "spherical cap" in name
		or "spherical segment" in name
	):
		return _build_uv_solid(Vector3.ONE, 0.0, PI * 0.5, 0.0, TAU, 24, 10, true)
	if "oblate spheroid" in name:
		return _build_uv_solid(Vector3(1.35, 0.72, 1.35), 0.0, PI, 0.0, TAU, 24, 14)
	if "prolate spheroid" in name:
		return _build_uv_solid(Vector3(0.78, 1.55, 0.78), 0.0, PI, 0.0, TAU, 24, 14)
	if "ellipsoid" in name or "ovoid" in name:
		return _build_uv_solid(Vector3(1.35, 1.0, 0.75), 0.0, PI, 0.0, TAU, 24, 14)
	if name in ["egg", "pear", "teardrop", "droplet prism"]:
		return _build_revolved_profile(name, 24, 16)
	if name in ["lens", "spherical lens", "lemon", "spindle"]:
		return _build_uv_solid(Vector3(1.2, 0.65, 1.2), 0.0, PI, 0.0, TAU, 24, 12)
	return null


static func _build_uv_solid(
	radii: Vector3,
	latitude_start: float,
	latitude_end: float,
	longitude_start: float,
	longitude_end: float,
	longitude_segments: int,
	latitude_segments: int,
	close_cut := false
) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	var closed_longitude = is_equal_approx(longitude_end - longitude_start, TAU)
	var longitude_count = longitude_segments if closed_longitude else longitude_segments + 1
	for latitude_index in latitude_segments + 1:
		var v = float(latitude_index) / latitude_segments
		var latitude = lerpf(latitude_start, latitude_end, v)
		for longitude_index in longitude_count:
			var u = float(longitude_index) / longitude_segments
			var longitude = lerpf(longitude_start, longitude_end, u)
			vertices.append(Vector3(
				sin(latitude) * cos(longitude) * radii.x,
				cos(latitude) * radii.y,
				sin(latitude) * sin(longitude) * radii.z
			))
	for latitude_index in latitude_segments:
		for longitude_index in longitude_segments:
			var next_longitude = (
				(longitude_index + 1) % longitude_count
				if closed_longitude
				else longitude_index + 1
			)
			var a = latitude_index * longitude_count + longitude_index
			var b = latitude_index * longitude_count + next_longitude
			var c = (latitude_index + 1) * longitude_count + next_longitude
			var d = (latitude_index + 1) * longitude_count + longitude_index
			faces.append(PackedInt32Array([a, b, c, d]))
	if close_cut:
		var center_index = -1
		if not closed_longitude:
			center_index = vertices.size()
			vertices.append(Vector3.ZERO)
		var cut_ring = PackedInt32Array()
		var ring_start = latitude_segments * longitude_count
		for longitude_index in longitude_count:
			cut_ring.append(ring_start + longitude_count - 1 - longitude_index)
		if center_index >= 0:
			cut_ring.append(center_index)
		faces.append(cut_ring)
		if not closed_longitude:
			var start_face = PackedInt32Array([center_index])
			var end_face = PackedInt32Array([center_index])
			for latitude_index in range(latitude_segments, -1, -1):
				start_face.append(latitude_index * longitude_count)
			for latitude_index in latitude_segments + 1:
				end_face.append(
					latitude_index * longitude_count + longitude_count - 1
				)
			faces.append(start_face)
			faces.append(end_face)
	return _mesh_from_faces(vertices, faces)


static func _edge_mesh_for(mesh: Mesh) -> Mesh:
	var faces = mesh.get_faces()
	if faces.size() < 3:
		return null
	var edges: Dictionary = {}
	for index in range(0, faces.size(), 3):
		var a = faces[index]
		var b = faces[index + 1]
		var c = faces[index + 2]
		var normal = (b - a).cross(c - a).normalized()
		if normal.length_squared() <= 0.0:
			continue
		_collect_edge(edges, a, b, normal)
		_collect_edge(edges, b, c, normal)
		_collect_edge(edges, c, a, normal)

	var line_vertices: Array[Vector3] = []
	for key in edges:
		var edge = edges[key]
		if _should_draw_edge(edge):
			line_vertices.append(edge["a"])
			line_vertices.append(edge["b"])
	if line_vertices.is_empty():
		return null

	var line_mesh = ImmediateMesh.new()
	line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for vertex in line_vertices:
		line_mesh.surface_add_vertex(vertex)
	line_mesh.surface_end()
	return line_mesh


static func _collect_edge(
	edges: Dictionary,
	a: Vector3,
	b: Vector3,
	normal: Vector3
) -> void:
	var key_a = _edge_vertex_key(a)
	var key_b = _edge_vertex_key(b)
	var key = "%s|%s" % [key_a, key_b] if key_a < key_b else "%s|%s" % [key_b, key_a]
	if not edges.has(key):
		edges[key] = {
			"a": a,
			"b": b,
			"normals": [normal],
		}
		return
	edges[key].normals.append(normal)


static func _should_draw_edge(edge: Dictionary) -> bool:
	var normals: Array = edge.normals
	if normals.size() == 1:
		return true
	for first_index in normals.size():
		for second_index in range(first_index + 1, normals.size()):
			if normals[first_index].dot(normals[second_index]) < EDGE_NORMAL_DOT_THRESHOLD:
				return true
	return false


static func _edge_vertex_key(vertex: Vector3) -> String:
	return "%.5f,%.5f,%.5f" % [vertex.x, vertex.y, vertex.z]


static func _edge_line_material() -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.055, 0.045, 0.035, 0.78)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = false
	return material


static func _build_revolved_profile(
	name: String,
	radial_segments: int,
	height_segments: int
) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	for height_index in height_segments + 1:
		var t = float(height_index) / height_segments
		var y = lerpf(-1.35, 1.35, t)
		var radius = sin(t * PI)
		if name == "egg":
			radius *= 0.72 + 0.42 * (1.0 - t)
		elif name == "pear":
			radius *= 0.55 + 0.75 * (1.0 - t)
		else:
			radius *= 0.38 + 0.9 * (1.0 - t)
		for radial_index in radial_segments:
			var angle = TAU * radial_index / radial_segments
			vertices.append(Vector3(cos(angle) * radius, y, sin(angle) * radius))
	for height_index in height_segments:
		for radial_index in radial_segments:
			var next = (radial_index + 1) % radial_segments
			var a = height_index * radial_segments + radial_index
			var b = height_index * radial_segments + next
			var c = (height_index + 1) * radial_segments + next
			var d = (height_index + 1) * radial_segments + radial_index
			faces.append(PackedInt32Array([a, b, c, d]))
	return _mesh_from_faces(vertices, faces)


static func _is_swept_name(piece_name: String) -> bool:
	var name = piece_name.to_lower()
	return (
		"helix" in name or "helical" in name or "spiral" in name
		or "corkscrew" in name or "auger" in name or "wave" in name
		or "sinusoidal" in name or "serpentine" in name
	)


static func _star_profile(points: int, outer_radius: float, inner_radius: float) -> PackedVector2Array:
	var profile = PackedVector2Array()
	for index in points * 2:
		var radius = outer_radius if index % 2 == 0 else inner_radius
		var angle = -PI * 0.5 + TAU * index / (points * 2)
		profile.append(Vector2(cos(angle), sin(angle)) * radius)
	return profile


static func _symbol_profile(name: String) -> PackedVector2Array:
	var profiles = {
		"l prism": PackedVector2Array([
			Vector2(-1, -1), Vector2(0, -1), Vector2(0, 0),
			Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1),
		]),
		"t prism": PackedVector2Array([
			Vector2(-1.2, -1), Vector2(1.2, -1), Vector2(1.2, -0.3),
			Vector2(0.35, -0.3), Vector2(0.35, 1), Vector2(-0.35, 1),
			Vector2(-0.35, -0.3), Vector2(-1.2, -0.3),
		]),
		"u prism": PackedVector2Array([
			Vector2(-1, -1), Vector2(-0.35, -1), Vector2(-0.35, 0.35),
			Vector2(0.35, 0.35), Vector2(0.35, -1), Vector2(1, -1),
			Vector2(1, 1), Vector2(-1, 1),
		]),
		"v prism": PackedVector2Array([
			Vector2(-1, -1), Vector2(-0.35, -1), Vector2(0, 0.35),
			Vector2(0.35, -1), Vector2(1, -1), Vector2(0.35, 1),
			Vector2(-0.35, 1),
		]),
		"chevron prism": PackedVector2Array([
			Vector2(-1.2, -0.55), Vector2(-0.65, -1), Vector2(0, -0.25),
			Vector2(0.65, -1), Vector2(1.2, -0.55), Vector2(0, 0.85),
		]),
		"arrow prism": PackedVector2Array([
			Vector2(-1.2, -0.35), Vector2(0.2, -0.35), Vector2(0.2, -0.9),
			Vector2(1.2, 0), Vector2(0.2, 0.9), Vector2(0.2, 0.35),
			Vector2(-1.2, 0.35),
		]),
		"lightning prism": PackedVector2Array([
			Vector2(-0.25, -1.2), Vector2(0.75, -1.2), Vector2(0.15, -0.2),
			Vector2(0.75, -0.2), Vector2(-0.55, 1.2), Vector2(-0.1, 0.2),
			Vector2(-0.75, 0.2),
		]),
	}
	for key in profiles:
		if key == name:
			return profiles[key]
	if "cross prism" in name or "plus prism" in name:
		return PackedVector2Array([
			Vector2(-0.35, -1.1), Vector2(0.35, -1.1),
			Vector2(0.35, -0.35), Vector2(1.1, -0.35),
			Vector2(1.1, 0.35), Vector2(0.35, 0.35),
			Vector2(0.35, 1.1), Vector2(-0.35, 1.1),
			Vector2(-0.35, 0.35), Vector2(-1.1, 0.35),
			Vector2(-1.1, -0.35), Vector2(-0.35, -0.35),
		])
	return PackedVector2Array()


static func _build_extruded_profile(profile: PackedVector2Array, depth: float) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	var count = profile.size()
	for side in 2:
		var z = -depth * 0.5 if side == 0 else depth * 0.5
		for point in profile:
			vertices.append(Vector3(point.x, point.y, z))
	var triangles = Geometry2D.triangulate_polygon(profile)
	for index in range(0, triangles.size(), 3):
		faces.append(PackedInt32Array([
			triangles[index + 2], triangles[index + 1], triangles[index],
		]))
		faces.append(PackedInt32Array([
			count + triangles[index],
			count + triangles[index + 1],
			count + triangles[index + 2],
		]))
	for index in count:
		var next = (index + 1) % count
		faces.append(PackedInt32Array([index, next, count + next, count + index]))
	return _mesh_from_faces(vertices, faces)


static func _polygon_sides(name: String) -> int:
	var mappings = {
		"triangular": 3, "triangle": 3, "square": 4, "rectangular": 4,
		"rhombic": 4, "kite": 4, "trapezoidal": 4, "pentagonal": 5,
		"hexagonal": 6, "heptagonal": 7, "octagonal": 8,
		"nonagonal": 9, "decagonal": 10, "hendecagonal": 11,
		"dodecagonal": 12, "tridecagonal": 13, "tetradecagonal": 14,
		"pentadecagonal": 15, "hexadecagonal": 16,
		"octadecagonal": 18, "icosagonal": 20,
	}
	for key in mappings:
		if key in name.split(" "):
			return mappings[key]
	return 5


static func _build_prism(sides: int, radius: float, height: float) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	for layer in 2:
		var y = -height * 0.5 if layer == 0 else height * 0.5
		for index in sides:
			var angle = TAU * index / sides
			vertices.append(Vector3(cos(angle) * radius, y, sin(angle) * radius))
	var bottom = PackedInt32Array()
	var top = PackedInt32Array()
	for index in sides:
		bottom.append(sides - 1 - index)
		top.append(sides + index)
	faces.append(bottom)
	faces.append(top)
	for index in sides:
		var next = (index + 1) % sides
		faces.append(PackedInt32Array([index, next, sides + next, sides + index]))
	return _mesh_from_faces(vertices, faces)


static func _build_antiprism(sides: int, radius: float, height: float) -> ArrayMesh:
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	for index in sides:
		var angle = TAU * index / sides
		vertices.append(Vector3(cos(angle) * radius, -height * 0.5, sin(angle) * radius))
	for index in sides:
		var angle = TAU * (index + 0.5) / sides
		vertices.append(Vector3(cos(angle) * radius, height * 0.5, sin(angle) * radius))
	var bottom = PackedInt32Array()
	var top = PackedInt32Array()
	for index in sides:
		bottom.append(sides - 1 - index)
		top.append(sides + index)
	faces.append(bottom)
	faces.append(top)
	for index in sides:
		var next = (index + 1) % sides
		faces.append(PackedInt32Array([index, next, sides + index]))
		faces.append(PackedInt32Array([next, sides + next, sides + index]))
	return _mesh_from_faces(vertices, faces)


static func _build_frustum(
	sides: int,
	bottom_radius: float,
	top_radius: float,
	height: float
) -> ArrayMesh:
	if top_radius <= 0.001:
		var tip_vertices: Array[Vector3] = [Vector3(0, height * 0.5, 0)]
		for index in sides:
			var angle = TAU * index / sides
			tip_vertices.append(Vector3(
				cos(angle) * bottom_radius,
				-height * 0.5,
				sin(angle) * bottom_radius
			))
		var tip_faces: Array[PackedInt32Array] = []
		var base_face = PackedInt32Array()
		for index in sides:
			base_face.append(sides - index)
			tip_faces.append(PackedInt32Array([0, 1 + index, 1 + (index + 1) % sides]))
		tip_faces.append(base_face)
		return _mesh_from_faces(tip_vertices, tip_faces)
	var vertices: Array[Vector3] = []
	var faces: Array[PackedInt32Array] = []
	for index in sides:
		var angle = TAU * index / sides
		vertices.append(Vector3(
			cos(angle) * bottom_radius,
			-height * 0.5,
			sin(angle) * bottom_radius
		))
	for index in sides:
		var angle = TAU * index / sides
		vertices.append(Vector3(
			cos(angle) * top_radius,
			height * 0.5,
			sin(angle) * top_radius
		))
	var bottom = PackedInt32Array()
	var top = PackedInt32Array()
	for index in sides:
		bottom.append(sides - 1 - index)
		top.append(sides + index)
	faces.append(bottom)
	faces.append(top)
	for index in sides:
		var next = (index + 1) % sides
		faces.append(PackedInt32Array([index, next, sides + next, sides + index]))
	return _mesh_from_faces(vertices, faces)


static func _build_bipyramid(sides: int, radius: float, half_height: float) -> ArrayMesh:
	var height = half_height if half_height > 0.0 else 1.3
	var vertices: Array[Vector3] = [
		Vector3(0, height, 0),
		Vector3(0, -height, 0),
	]
	for index in sides:
		var angle = TAU * index / sides
		vertices.append(Vector3(cos(angle) * radius, 0, sin(angle) * radius))
	var faces: Array[PackedInt32Array] = []
	for index in sides:
		var next = (index + 1) % sides
		faces.append(PackedInt32Array([0, 2 + index, 2 + next]))
		faces.append(PackedInt32Array([1, 2 + next, 2 + index]))
	return _mesh_from_faces(vertices, faces)


static func _build_icosahedron() -> ArrayMesh:
	var data = _icosahedron_data()
	return _mesh_from_faces(data.vertices, data.faces)


static func _icosahedron_data() -> Dictionary:
	var phi = (1.0 + sqrt(5.0)) * 0.5
	var vertices: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0),
		Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi),
		Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1),
		Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	for index in vertices.size():
		vertices[index] = vertices[index].normalized() * 1.35
	var raw_faces = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var faces: Array[PackedInt32Array] = []
	for face in raw_faces:
		faces.append(PackedInt32Array(face))
	return {"vertices": vertices, "faces": faces}


static func _build_dodecahedron() -> ArrayMesh:
	var data := _dodecahedron_data()
	return _mesh_from_faces(data.vertices, data.faces)


static func _dodecahedron_data() -> Dictionary:
	var source = _icosahedron_data()
	var source_vertices: Array[Vector3] = source.vertices
	var source_faces: Array[PackedInt32Array] = source.faces
	var vertices: Array[Vector3] = []
	for face in source_faces:
		var center = (
			source_vertices[face[0]]
			+ source_vertices[face[1]]
			+ source_vertices[face[2]]
		) / 3.0
		vertices.append(center.normalized() * 1.35)
	var faces: Array[PackedInt32Array] = []
	for source_vertex_index in source_vertices.size():
		var adjacent: Array[int] = []
		for face_index in source_faces.size():
			if source_vertex_index in source_faces[face_index]:
				adjacent.append(face_index)
		var normal = source_vertices[source_vertex_index].normalized()
		var tangent = normal.cross(
			Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
		).normalized()
		var bitangent = normal.cross(tangent).normalized()
		adjacent.sort_custom(
			func(left_index: int, right_index: int):
				var pa = vertices[left_index].normalized()
				var pb = vertices[right_index].normalized()
				var angle_a = atan2(pa.dot(bitangent), pa.dot(tangent))
				var angle_b = atan2(pb.dot(bitangent), pb.dot(tangent))
				return angle_a < angle_b
		)
		var face = PackedInt32Array(adjacent)
		var a = vertices[face[0]]
		var b = vertices[face[1]]
		var c = vertices[face[2]]
		if (b - a).cross(c - a).dot(normal) < 0.0:
			face.reverse()
		faces.append(face)
	return {"vertices": vertices, "faces": faces}


static func _build_tetrahedron() -> ArrayMesh:
	var vertices: Array[Vector3] = [
		Vector3(1, 1, 1).normalized() * 1.45,
		Vector3(-1, -1, 1).normalized() * 1.45,
		Vector3(-1, 1, -1).normalized() * 1.45,
		Vector3(1, -1, -1).normalized() * 1.45,
	]
	var faces: Array[PackedInt32Array] = [
		PackedInt32Array([0, 1, 2]),
		PackedInt32Array([0, 3, 1]),
		PackedInt32Array([0, 2, 3]),
		PackedInt32Array([1, 3, 2]),
	]
	return _mesh_from_faces(vertices, faces)


static func _build_cuboctahedron() -> ArrayMesh:
	var points = PackedVector3Array()
	for zero_axis in 3:
		for sign_a in [-1.0, 1.0]:
			for sign_b in [-1.0, 1.0]:
				var point = Vector3.ZERO
				var axes = [0, 1, 2]
				axes.erase(zero_axis)
				point[axes[0]] = sign_a
				point[axes[1]] = sign_b
				points.append(point * 0.95)
	return _convex_hull_mesh(points)


static func _build_truncated_octahedron() -> ArrayMesh:
	var points = PackedVector3Array()
	for zero_axis in 3:
		var remaining = [0, 1, 2]
		remaining.erase(zero_axis)
		for swap in 2:
			for sign_a in [-1.0, 1.0]:
				for sign_b in [-1.0, 1.0]:
					var point = Vector3.ZERO
					point[remaining[swap]] = sign_a
					point[remaining[1 - swap]] = sign_b * 2.0
					points.append(point * 0.62)
	return _convex_hull_mesh(points)


static func _build_rhombic_dodecahedron() -> ArrayMesh:
	var points = PackedVector3Array()
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				points.append(Vector3(x, y, z) * 0.72)
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		points.append(axis * 1.45)
		points.append(-axis * 1.45)
	return _convex_hull_mesh(points)


static func _convex_hull_mesh(points: PackedVector3Array) -> ArrayMesh:
	var shape = ConvexPolygonShape3D.new()
	shape.points = points
	return shape.get_debug_mesh()


static func _mesh_from_faces(
	vertices: Array[Vector3],
	faces: Array[PackedInt32Array]
) -> ArrayMesh:
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces:
		for triangle_index in range(1, face.size() - 1):
			var indices = [face[0], face[triangle_index], face[triangle_index + 1]]
			var a = vertices[indices[0]]
			var b = vertices[indices[1]]
			var c = vertices[indices[2]]
			if (b - a).cross(c - a).length_squared() < 0.0000001:
				continue
			for index in indices:
				surface.add_vertex(vertices[index])
	surface.generate_normals()
	return surface.commit()


static func _sphere_for(name: String) -> SphereMesh:
	var mesh = SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 20
	mesh.rings = 12
	if "oblate" in name.to_lower():
		mesh.height = 1.1
	elif "prolate" in name.to_lower() or name in ["Egg", "Pear", "Teardrop"]:
		mesh.height = 3.0
	return mesh


static func _box_for(name: String) -> BoxMesh:
	var mesh = BoxMesh.new()
	var normalized = name.to_lower()
	mesh.size = Vector3(2.0, 2.0, 2.0)
	if normalized in ["square slab", "rectangular slab", "puck", "coin"]:
		mesh.size = Vector3(3.0, 0.55, 2.4)
	elif normalized in ["beam", "bridge", "barbell"]:
		mesh.size = Vector3(4.0, 0.7, 0.8)
	elif normalized in ["column", "brick"]:
		mesh.size = Vector3(1.2, 3.0, 1.2)
	return mesh


static func _cylinder_for(name: String) -> CylinderMesh:
	var mesh = CylinderMesh.new()
	var normalized = name.to_lower()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 2.5
	mesh.radial_segments = 20
	if "cone" in name.to_lower() or "pyramid" in name.to_lower():
		mesh.top_radius = 0.05
	if "frustum" in name.to_lower():
		mesh.top_radius = 0.55
	if normalized in ["wheel", "thick ring"]:
		mesh.height = 0.65
	return mesh


static func _prism_for(name: String) -> PrismMesh:
	var mesh = PrismMesh.new()
	mesh.size = Vector3(2.4, 2.0, 2.0)
	mesh.left_to_right = 0.35 if "ramp" in name.to_lower() else 0.5
	return mesh


static func _capsule_for(name: String) -> CapsuleMesh:
	var mesh = CapsuleMesh.new()
	mesh.radius = 0.85
	mesh.height = 3.0
	mesh.radial_segments = 20
	mesh.rings = 8
	if name.to_lower() == "pill":
		mesh.height = 2.2
	return mesh


static func _torus_for(name: String) -> TorusMesh:
	var mesh = TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 1.35
	mesh.rings = 24
	mesh.ring_segments = 12
	if "thin" in name.to_lower():
		mesh.inner_radius = 0.9
	elif "thick" in name.to_lower() or "horn" in name.to_lower():
		mesh.inner_radius = 0.3
	return mesh


static func _add_swept(root: Node3D, name: String) -> void:
	var normalized = name.to_lower()
	var segments = 18
	var turns = 1.75
	for index in segments:
		var t = float(index) / (segments - 1)
		var point: Vector3
		if "wave" in normalized or "sinusoidal" in normalized or "serpentine" in normalized:
			point = Vector3((t - 0.5) * 4.2, sin(t * TAU * 1.5) * 0.8, 0)
		else:
			var angle = t * TAU * turns
			point = Vector3(cos(angle) * 1.0, (t - 0.5) * 3.2, sin(angle) * 1.0)
		var sphere = SphereMesh.new()
		sphere.radius = 0.32
		sphere.height = 0.64
		sphere.radial_segments = 10
		sphere.rings = 6
		_add_part(
			root,
			sphere,
			Transform3D(Basis.IDENTITY, point),
			"%s_%02d" % [name, index]
		)


static func _add_compound(root: Node3D, name: String, piece_seed: int) -> void:
	var normalized = name.to_lower()
	if "dumbbell" in normalized or "barbell" in normalized:
		_add_box_part(root, name, Vector3(3.2, 0.45, 0.45), Vector3.ZERO)
		_add_sphere_part(root, name, 0.75, Vector3(-1.65, 0, 0))
		_add_sphere_part(root, name, 0.75, Vector3(1.65, 0, 0))
		return
	if "table" in normalized or "stool" in normalized or "chair" in normalized:
		_add_box_part(root, name, Vector3(2.5, 0.35, 2.0), Vector3(0, 0.75, 0))
		var leg_positions = [
			Vector3(-0.9, -0.5, -0.65), Vector3(0.9, -0.5, -0.65),
			Vector3(-0.9, -0.5, 0.65), Vector3(0.9, -0.5, 0.65),
		]
		for position in leg_positions:
			_add_box_part(root, name, Vector3(0.3, 2.2, 0.3), position)
		return
	if "bridge" in normalized or "arch" in normalized or "gate" in normalized:
		_add_box_part(root, name, Vector3(0.55, 2.5, 0.8), Vector3(-1.0, 0, 0))
		_add_box_part(root, name, Vector3(0.55, 2.5, 0.8), Vector3(1.0, 0, 0))
		_add_box_part(root, name, Vector3(2.55, 0.55, 0.8), Vector3(0, 1.0, 0))
		return
	if "hook" in normalized or "horseshoe" in normalized or "u piece" in normalized:
		_add_box_part(root, name, Vector3(0.55, 2.6, 0.65), Vector3(-0.9, 0, 0))
		_add_box_part(root, name, Vector3(0.55, 2.6, 0.65), Vector3(0.9, 0, 0))
		_add_box_part(root, name, Vector3(2.35, 0.55, 0.65), Vector3(0, -1.0, 0))
		return
	# Opposite arms share a single bar through the centre.
	var arm_count = _connector_arm_count(normalized, piece_seed)
	if normalized == "jack":
		_add_box_part(root, name, Vector3(2.8, 0.62, 0.62), Vector3.ZERO)
		_add_box_part(root, name, Vector3(0.62, 2.8, 0.62), Vector3.ZERO)
		return
	for index in arm_count:
		var mesh = BoxMesh.new()
		mesh.size = Vector3(2.8, 0.62, 0.62)
		var axis = (
			Vector3.FORWARD
			if index < 4
			else Vector3.RIGHT
		)
		var rotation = Basis(axis, TAU * (index % 4) / min(arm_count, 4))
		_add_part(
			root,
			mesh,
			Transform3D(rotation, Vector3.ZERO),
			"%s_%d" % [name, index]
		)


static func _connector_arm_count(name: String, piece_seed: int) -> int:
	if "six arm" in name or "hexapod" in name:
		return 6
	if "four arm" in name or "tetrapod" in name or "cross" in name or "plus" in name:
		return 4
	if "three arm" in name or "tripod" in name or "y piece" in name or "trident" in name:
		return 3
	return 2 + piece_seed % 4


static func _add_box_part(
	root: Node3D,
	name: String,
	size: Vector3,
	position: Vector3
) -> void:
	var mesh = BoxMesh.new()
	mesh.size = size
	_add_part(
		root,
		mesh,
		Transform3D(Basis.IDENTITY, position),
		"%s_box_%d" % [name, root.get_child_count()]
	)


static func _add_sphere_part(
	root: Node3D,
	name: String,
	radius: float,
	position: Vector3
) -> void:
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	_add_part(
		root,
		mesh,
		Transform3D(Basis.IDENTITY, position),
		"%s_sphere_%d" % [name, root.get_child_count()]
	)
