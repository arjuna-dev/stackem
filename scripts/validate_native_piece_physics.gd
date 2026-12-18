extends SceneTree

const NativeCatalog = preload("res://native_piece_catalog.gd")
const NativeFactory = preload("res://native_piece_factory.gd")
const PolyhedraMap = preload("res://native_polyhedra_map.gd")
const MaterialCatalog = preload("res://physics_material_catalog.gd")


var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(NativeCatalog.PIECES.size() == 206, "Native catalog is incomplete")
	_assert(
		PolyhedraMap.RESOURCES.size() == 123,
		"Exact polyhedra resource map is incomplete"
	)
	_validate_material_catalog()
	_validate_full_catalog()
	var body = load("res://obj_x.tscn").instantiate()
	root.add_child(body)
	await process_frame

	body.set_piece_identity("Torus")
	body.set_downloaded_model(NativeFactory.create("Torus"))
	_assert(body.asset_loaded, "Native piece did not finish loading")
	_assert(body.piece_name == "Torus", "Native piece name was not retained")
	_assert(body.mass > 1.0, "Collision volume did not produce a useful mass")
	_assert(
		is_equal_approx(body.stackem_physics_material.bounce, 0.0),
		"Animal/native default bounce must be zero"
	)
	_assert(
		is_equal_approx(body.stackem_physics_material.friction, 0.9),
		"Animal/native default friction must be 0.9"
	)
	_assert(body.stackem_physics_material.rough, "Rough mode must default on")

	# Let the physics server register the new shapes before querying them.
	await physics_frame
	await physics_frame
	var probe := SphereShape3D.new()
	probe.radius = 0.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform = body.global_transform
	var space = body.get_world_3d().direct_space_state
	_assert(space.intersect_shape(query).is_empty(), "Torus hole blocks a fitting sphere")
	query.transform = body.global_transform.translated_local(Vector3.RIGHT * 0.95)
	_assert(not space.intersect_shape(query).is_empty(), "Torus rim has no collision")

	probe.radius = 0.65
	query.transform = body.global_transform.translated_local(Vector3.UP * 0.5)
	_assert(space.intersect_shape(query).is_empty(), "Sphere cannot settle into the opening")
	query.transform = body.global_transform
	_assert(not space.intersect_shape(query).is_empty(), "Wide sphere slips through the rim")

	var initial_mass = body.mass
	body.set_density("Gold")
	_assert(body.mass > initial_mass, "Higher density did not increase mass")
	body.set_face_snapping(true)
	_assert(body.face_snapping, "Face snapping setting was not applied")

	_assert_surface_triangles("Hexagonal prism", 20)
	_assert_surface_triangles("Octagonal antiprism", 28)
	_assert_surface_triangles("Square pyramid", 6)
	_assert_surface_triangles("Truncated pentagonal pyramid", 16)
	_assert_surface_triangles("Octahedron", 8)
	_assert_surface_triangles("Tetrahedron", 4)
	_assert_surface_triangles("Icosahedron", 20)
	_assert_surface_triangles("Dodecahedron", 36)
	_assert_unique_vertices("Cuboctahedron", 12)
	_assert_unique_vertices("Truncated octahedron", 24)
	_assert_unique_vertices("Rhombic dodecahedron", 14)
	_assert_minimum_triangles("Star prism", 20)
	_assert_minimum_triangles("Arrow prism", 16)
	_assert_minimum_parts("Helix", 18)
	_assert_minimum_parts("Dumbbell", 3)
	_assert_minimum_parts("Table piece", 5)
	_assert_minimum_parts("Arch", 3)
	_assert_bounds("Oblate spheroid", Vector3(2.5, 1.3, 2.5))
	_assert_bounds("Prolate spheroid", Vector3(1.4, 2.8, 1.4))
	_assert_bounds("Ellipsoid", Vector3(2.5, 1.8, 1.3))
	_assert_bounds("Egg", Vector3(1.5, 2.5, 1.5))
	_assert_closed_curved_piece("Hemisphere")
	_assert_closed_curved_piece("Quarter sphere")
	_assert_edge_lines("Cube")
	_assert_edge_lines("Rhombic dodecahedron")

	if not failed:
		print("[native physics validate] catalog, collisions, materials, and mass passed")
	body.queue_free()
	await process_frame
	quit(1 if failed else 0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _assert_surface_triangles(piece_name: String, expected: int) -> void:
	var piece = NativeFactory.create(piece_name)
	var visual: MeshInstance3D = piece.get_child(0)
	var mesh = visual.mesh
	var arrays = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index_data = arrays[Mesh.ARRAY_INDEX]
	var triangle_count = (
		vertices.size() / 3
		if index_data == null
		else (index_data as PackedInt32Array).size() / 3
	)
	_assert(
		triangle_count == expected,
		"%s expected %d triangles, got %d" % [
			piece_name,
			expected,
			triangle_count,
		]
	)
	piece.free()


func _assert_minimum_triangles(piece_name: String, minimum: int) -> void:
	var piece = NativeFactory.create(piece_name)
	var visual: MeshInstance3D = piece.get_child(0)
	var mesh = visual.mesh
	var arrays = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index_data = arrays[Mesh.ARRAY_INDEX]
	var triangle_count = (
		vertices.size() / 3
		if index_data == null
		else (index_data as PackedInt32Array).size() / 3
	)
	_assert(
		triangle_count >= minimum,
		"%s expected at least %d triangles, got %d" % [
			piece_name,
			minimum,
			triangle_count,
		]
	)
	piece.free()


func _assert_minimum_parts(piece_name: String, minimum_visual_parts: int) -> void:
	var piece = NativeFactory.create(piece_name)
	var visuals = 0
	for child in piece.get_children():
		if child is MeshInstance3D and not child.name.ends_with("-convcolonly"):
			visuals += 1
	_assert(
		visuals >= minimum_visual_parts,
		"%s expected at least %d visual parts, got %d" % [
			piece_name,
			minimum_visual_parts,
			visuals,
		]
	)
	piece.free()


func _assert_bounds(piece_name: String, minimum_size: Vector3) -> void:
	var piece = NativeFactory.create(piece_name)
	var visual: MeshInstance3D = piece.get_child(0)
	var size = visual.mesh.get_aabb().size
	_assert(
		size.x >= minimum_size.x
		and size.y >= minimum_size.y
		and size.z >= minimum_size.z,
		"%s has unexpected bounds %s" % [piece_name, size]
	)
	piece.free()


func _assert_unique_vertices(piece_name: String, expected: int) -> void:
	var piece = NativeFactory.create(piece_name)
	var visual: MeshInstance3D = piece.get_child(0)
	var arrays = visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var unique: Array[Vector3] = []
	for vertex in vertices:
		var found = false
		for existing in unique:
			if vertex.is_equal_approx(existing):
				found = true
				break
		if not found:
			unique.append(vertex)
	_assert(
		unique.size() == expected,
		"%s expected %d unique vertices, got %d" % [
			piece_name,
			expected,
			unique.size(),
		]
	)
	piece.free()


func _validate_full_catalog() -> void:
	var seen := {}
	var available = preload("res://utils/available_objects.gd").OBJECTS.duplicate()
	_assert(available.size() == 10, "Online rooms expect ten shapes")
	for definition in NativeCatalog.PIECES:
		var piece_name = str(definition.name)
		var piece = NativeFactory.create(piece_name)
		available.erase("native:" + piece_name)
		var parts: Array[String] = []
		var visual_count = 0
		var collision_count = 0
		var has_volume = false
		for child in piece.get_children():
			if not child is MeshInstance3D or child.mesh == null:
				continue
			if child.name.ends_with("-convcolonly"):
				collision_count += 1
				var vertices := {}
				for point in child.mesh.get_faces():
					vertices[Vector3i(((child.transform * point) * 10000).round())] = true
				var points = vertices.keys()
				points.sort()
				var signature = str(points).sha256_text()
				_assert(not parts.has(signature), piece_name + " contains overlapping copies")
				parts.append(signature)
			else:
				visual_count += 1
				has_volume = has_volume or child.mesh.get_aabb().size.length() > 0.01
		parts.sort()
		var key = str(parts)
		_assert(not seen.has(key), "%s duplicates %s" % [piece_name, seen.get(key, "")])
		seen[key] = piece_name
		_assert(visual_count > 0, "%s has no visual geometry" % piece_name)
		_assert(collision_count > 0, "%s has no collision geometry" % piece_name)
		_assert(has_volume, "%s has zero-sized geometry" % piece_name)
		piece.free()
	_assert(available.is_empty(), "Playable names missing or repeated: %s" % [available])


func _validate_material_catalog() -> void:
	var names: Array[String] = []
	for material in MaterialCatalog.MATERIALS:
		names.append(str(material.name))
		_assert(float(material.density) > 0.0, "%s density is invalid" % material.name)
	for liquid in ["Gasoline", "Ethanol", "Vegetable oil", "Water", "Mercury"]:
		_assert(liquid not in names, "%s must be excluded from density choices" % liquid)
	for required in [
		"Silica aerogel", "Natural cork", "ABS plastic", "Granite",
		"Aluminum", "Steel", "Gold", "Osmium",
	]:
		_assert(required in names, "%s is missing from density choices" % required)


func _assert_closed_curved_piece(piece_name: String) -> void:
	var piece = NativeFactory.create(piece_name)
	var visual: MeshInstance3D = piece.get_child(0)
	_assert(
		visual.material_override.cull_mode == BaseMaterial3D.CULL_DISABLED,
		"%s active material must render both sides" % piece_name
	)
	var bounds = visual.mesh.get_aabb()
	_assert(bounds.size.length() > 1.0, "%s mesh has invalid bounds" % piece_name)
	var arrays = visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var edges: Dictionary = {}
	for index in range(0, vertices.size(), 3):
		for edge in [[index, index + 1], [index + 1, index + 2], [index + 2, index]]:
			var a = _vertex_key(vertices[edge[0]])
			var b = _vertex_key(vertices[edge[1]])
			var key = "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]
			edges[key] = int(edges.get(key, 0)) + 1
	for key in edges:
		_assert(
			edges[key] == 2,
			"%s is not closed at edge %s (count %d)" % [
				piece_name,
				key,
				edges[key],
			]
		)
	piece.free()


func _assert_edge_lines(piece_name: String) -> void:
	var piece = NativeFactory.create(piece_name)
	var edge_visual = null
	for child in piece.get_children():
		if child is MeshInstance3D and child.name.ends_with("_edge_lines"):
			edge_visual = child
			break
	_assert(edge_visual != null, "%s is missing visual edge lines" % piece_name)
	_assert(edge_visual.mesh.get_faces().size() == 0, "%s edge lines must not be collision triangles" % piece_name)
	piece.free()


func _vertex_key(vertex: Vector3) -> String:
	var normalized = vertex
	if absf(normalized.x) < 0.000005:
		normalized.x = 0.0
	if absf(normalized.y) < 0.000005:
		normalized.y = 0.0
	if absf(normalized.z) < 0.000005:
		normalized.z = 0.0
	return "%.5f,%.5f,%.5f" % [normalized.x, normalized.y, normalized.z]
