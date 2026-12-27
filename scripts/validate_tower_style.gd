extends SceneTree

const Style = preload("res://scripts/tower_style.gd")
const Game = preload("res://main.tscn")
const Terrain = preload("res://scripts/terrain_board.gd")
const View = preload("res://frontend/multiplayer/arena_view.gd")
const PALETTE := [Color("FF4059"), Color("38BDF8"), Color("36D8D0"), Color("A78BFA"),
	Color("FFC744"), Color("34D399"), Color("FF7840"), Color("E4F0FF")]


func _initialize() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	run.call_deferred()


func run() -> void:
	check_palette()
	var cosmetics = root.get_node("Cosmetics")
	var baseline := {}
	var mapped := {}
	for theme in [false, true]:
		for spectrum in [false, true]:
			cosmetics.equipped.theme = "cosmic_obsidian" if theme else "default"
			cosmetics.equipped.blocks = "obsidian_spectrum" if spectrum else "default"
			var board = Game.instantiate()
			root.add_child(board)
			var world: Environment = board.get_node("WorldEnvironment").environment
			assert(world.background_color == Color("#060812" if theme else "#10191E"),
				"Gameplay background must reflect the approved theme")
			if theme:
				assert(world.background_mode == Environment.BG_SKY and world.sky.sky_material is ShaderMaterial)
			board.run.variant = 2
			board.run.current = {"shape":"Cube", "scale":Vector3.ONE*1.5, "size":1.5, "angle":0.0,
				"basis":Basis.IDENTITY, "band":3}
			board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
			var ground = board.get_node("Ground/MeshInstance3D")
			assert(ground.mesh.size == board.get_node("Ground/CollisionShape3D").shape.size)
			var floor_mat = ground.material_override
			assert(floor_mat.get_shader_parameter("body") == Color("252A34" if theme else "303842"))
			assert(floor_mat.get_shader_parameter("accent") == Color("A78BFA" if theme else "FF7840"))
			check_landing(floor_mat, theme)
			var footprint: Vector3 = board.current_stackable.get_world_bounds(Transform3D.IDENTITY).size
			var inner: Vector2 = floor_mat.get_shader_parameter("inner_size")
			assert(inner.x > footprint.x and inner.y > footprint.z)
			check_pad(board)
			for shape in ["Cube", "Cylinder", "Sphere", "Torus", "Spool", "Bridge"]:
				board.current_asset = "native:" + shape
				board.run.current = {"shape":shape, "scale":Vector3.ONE, "size":1.0, "angle":0.0,
					"basis":Basis.IDENTITY, "band":2}
				var piece = board.create_stackable_object(false)
				piece.set_downloaded_model(board._native_model())
				var model: Node = piece.downloaded_model
				var body: MeshInstance3D = model.find_children("*_visual*", "MeshInstance3D", true, false)[0]
				var before := physics_signature(piece)
				assert(not before.hulls.is_empty())
				if not theme and not spectrum:
					baseline[shape] = before
				assert(before == baseline[shape], "Cosmetics changed physics")
				var material = body.material_override
				if spectrum:
					assert(material is ShaderMaterial)
					var accent: Color = material.get_shader_parameter("accent")
					assert(accent in PALETTE)
					assert(mapped.get(shape, accent) == accent, "Theme changed block finish")
					mapped[shape] = accent
					for part in model.get_children():
						if part is MeshInstance3D and part.has_meta("native_edge"):
							assert(part.material_override.albedo_color == accent)
						elif part is MeshInstance3D and part.material_override is ShaderMaterial:
							accent = part.material_override.get_shader_parameter("accent")
				else:
					assert(material is StandardMaterial3D)
				piece.commit_drop()
				assert(body.material_override == material)
				if shape == "Cube":
					check_replay(board, piece, body, spectrum)
				else:
					board._freeze_power_piece(piece)
				assert(piece.freeze and piece.has_meta("power_locked"))
				assert(body.material_override.albedo_color == Color("#607D9B"))
				assert(physics_signature(piece) == before, "Lock appearance changed collisions or mass")
				for edge in model.find_children("*_edge_lines*", "MeshInstance3D", true, false):
					assert(not edge.visible)
			assert(floor_mat.get_shader_parameter("inner_size") == inner)
			check_opponents(board)
			board.queue_free()
			await process_frame
	assert(mapped.values().any(func(c): return c != mapped.Cube))
	cosmetics.configure("", "")
	print("Tower style passed")
	quit()


func check_landing(material, cosmic: bool, raised := false):
	assert(material is ShaderMaterial and material.shader == preload("res://scripts/platform.gdshader"))
	assert(material.get_shader_parameter("landing") == Color("DDE5F4" if cosmic else "FFFFFF"),
		"Every platform must share the white or platinum landing finish")
	if cosmic:
		assert(material.get_shader_parameter("landing_glow") == 0.35)
	else:
		assert(material.get_shader_parameter("landing_glow") > 1.0, "Standard landing needs an HDR edge")
		if raised:
			assert(material.get_shader_parameter("inner_size") == Vector2(material.get_shader_parameter("size").x, material.get_shader_parameter("size").z))
	assert(material.get_shader_parameter("cosmic") == cosmic)


func check_pad(board):
	var terrain := Terrain.new()
	board.add_child(terrain)
	terrain.game = board
	terrain.zones = [Vector4(1, 2, 6, 4)]
	terrain._build_pads()
	var pad = terrain.get_child(0)
	var collider: CollisionShape3D = pad.get_child(0)
	assert(collider.shape.size == Vector3(6, 0.32, 4))
	assert(pad.position == Vector3(1, 0.16, 2))
	var visible := AABB()
	for part in pad.get_children():
		if part is MeshInstance3D:
			check_landing(part.material_override, board.cosmic_platform, true)
			assert(part.has_node("LandingHalo") == (not board.cosmic_platform), "Raised white pads need localized spill")
			if board.cosmic_platform:
				assert(part.material_override.get_shader_parameter("inner_size") == Vector2(6, 4))
			visible = visible.merge(part.transform * part.get_aabb())
	assert(visible.size.is_equal_approx(collider.shape.size))
	assert(visible.get_center().is_zero_approx())


func check_opponents(board):
	var view = View.new()
	board.add_child(view)
	view.setup(board,[{"id":"self","name":"One","avatar":"green"},
		{"id":"two","name":"Two","avatar":"crimson_dodecahedron"},
		{"id":"three","name":"Three","avatar":"cyber_black_icosahedron"}], "self")
	for marker in view.markers:
		assert((marker.modulate == Color("00e5ff")) == board.cosmic_platform, "Apply theme to arena names")
	var accents := []
	for floor_mesh in view.find_children("ArenaFloor*", "MeshInstance3D", false, false):
		check_landing(floor_mesh.material_override, board.cosmic_platform)
		accents.append(floor_mesh.material_override.get_shader_parameter("accent"))
		assert(floor_mesh.mesh.size == Vector3(40,2,40))
	assert(accents == [Color("ec4851"), Color("ff304f"), Color("36d8d0")])
	var pads := view.find_children("PlatformTop", "MeshInstance3D", true, false)
	assert(pads.size() == 2)
	for pad in pads:
		check_landing(pad.material_override, board.cosmic_platform, true)
	assert(view.walls.size() == 4)


func physics_signature(piece: RigidBody3D) -> Dictionary:
	var hulls := []
	for child in piece.get_children():
		if child is CollisionShape3D and child.shape and not child.disabled:
			var vertices = child.shape.points if child.shape is ConvexPolygonShape3D else child.shape.get_debug_mesh().get_aabb()
			hulls.append([child.transform, child.shape.margin, vertices])
	return {
		"mass": piece.mass, "center": piece.center_of_mass, "inertia": piece.inertia,
		"friction": piece.physics_material_override.friction, "bounce": piece.physics_material_override.bounce,
		"hulls": hulls,
	}


func check_replay(board, piece, body, spectrum: bool) -> void:
	var film = preload("res://scripts/collapse_film.gd").new()
	film.attach(board)
	var index: int = board.stackable_objects.find(piece)
	var regular: Dictionary = board.run.record(piece)
	film.sample()
	assert(film.tracks[index].visuals.front().material == body.material_override)
	board._freeze_power_piece(piece)
	film.sample()
	assert(film.tracks[index].visuals.front().material == body.material_override,
		"Lock-in must update already sampled replay materials")
	var locked: Dictionary = board.run.record(piece)
	assert(locked.power_locked)
	for entry in [regular, locked]:
		board.run.restore_body(board, entry)
		var restored = board.stackable_objects.back().downloaded_model
		var mesh = restored.find_children("*_visual*", "MeshInstance3D", true, false).front()
		if entry.power_locked:
			assert(mesh.material_override.albedo_color == Color("#607D9B"))
		else:
			assert((mesh.material_override is ShaderMaterial) == spectrum)
	board.run.archived.assign([regular, locked])
	film.attach(board)
	assert(film.mark())
	assert((film.tracks[0].visuals.front().material is ShaderMaterial) == spectrum)
	assert(film.tracks[1].visuals.front().material.albedo_color == Color("#607D9B"))
	board.run.archived.clear()


func check_palette() -> void:
	var assembly := Node3D.new()
	var native = preload("res://native_piece_factory.gd")
	for i in PALETTE.size():
		native._add_part(assembly, BoxMesh.new(), Transform3D.IDENTITY, "sample_%d" % i)
		var body = assembly.get_node("sample_%d_visual" % i)
		body.material_override.albedo_color = PALETTE[i]
	Style.finish(assembly, true)
	for i in PALETTE.size():
		var body = assembly.get_node("sample_%d_visual" % i)
		var edge = assembly.get_node("sample_%d_edge_lines" % i)
		assert(body.material_override.get_shader_parameter("accent") == PALETTE[i],
			"Compound shapes must preserve distinct source colors")
		assert(edge.material_override.albedo_color == PALETTE[i])
	assembly.free()
