extends SceneTree

const Game = preload("res://main.tscn")
const Terrain = preload("res://scripts/terrain_board.gd")

func _initialize() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	run.call_deferred()


func run() -> void:
	var cosmetics = root.get_node("Cosmetics")
	var baseline := {}
	for themed in [false, true]:
		cosmetics.equipped.theme = "cosmic_obsidian" if themed else "default"
		cosmetics.equipped.blocks = "obsidian_spectrum" if themed else "default"
		var board = Game.instantiate()
		root.add_child(board)
		var environment: Environment = board.get_node("WorldEnvironment").environment
		assert(environment.background_color == Color("#171123" if themed else "#080C10"),
			"Gameplay background must reflect the equipped theme")
		var pad_board := Terrain.new()
		board.add_child(pad_board)
		pad_board.game = board
		pad_board.zones = [Vector4(0, 0, 6, 6)]
		pad_board._build_pads()
		var pad = pad_board.get_child(0)
		var pad_collider: CollisionShape3D = pad.get_child(0)
		assert(pad_collider.shape.size == Vector3(6, 0.32, 6))
		assert(pad.position == Vector3(0, 0.16, 0))
		assert(pad.get_node("PlatformRim").material_override.albedo_color == Color("#A78BFA" if themed else "#FF7840"))
		var edge_colors: Array[Color] = []
		for shape in ["Cube", "Cylinder", "Sphere"]:
			board.run.variant = 2
			board.current_asset = "native:" + shape
			var piece = board.create_stackable_object(false)
			piece.set_downloaded_model(board._native_model())
			var model: Node = piece.downloaded_model
			var body: MeshInstance3D = model.find_children("*_visual*", "MeshInstance3D", true, false)[0]
			var contact_shape: CollisionShape3D = piece.get_node_or_null("CollisionShape3D")
			var before := physics_signature(piece)
			if not themed:
				baseline[shape] = before
			else:
				assert(before == baseline[shape], "Cosmetics must leave collision geometry and physics identical")
				assert(body.material_override.metallic > 0.5)
				assert(body.material_override.albedo_color.h.is_equal_approx(baseline[shape].hue))
			for edge in model.find_children("*_edge_lines*", "MeshInstance3D", true, false):
				if themed:
					edge_colors.append(edge.material_override.albedo_color)
			board._freeze_power_piece(piece)
			assert(piece.freeze and piece.has_meta("power_locked"))
			assert(body.material_override.albedo_color == Color("#607D9B"))
			assert(physics_signature(piece) == before, "Lock appearance must preserve collision and mass")
			assert(contact_shape == piece.get_node_or_null("CollisionShape3D"))
			for edge in model.find_children("*_edge_lines*", "MeshInstance3D", true, false):
				assert(not edge.visible)
		if themed:
			assert(edge_colors.size() >= 2 and edge_colors[0] != edge_colors[1])
		board.queue_free()
		await process_frame
	cosmetics.configure("", "")
	print("Tower style passed")
	quit()


func physics_signature(piece: RigidBody3D) -> Dictionary:
	var hulls := []
	for child in piece.get_children():
		if child is CollisionShape3D and child.shape and not child.disabled:
			var vertices = child.shape.points if child.shape is ConvexPolygonShape3D else child.shape.get_debug_mesh().get_aabb()
			hulls.append([child.transform, child.shape.margin, vertices])
	var body: MeshInstance3D = piece.downloaded_model.find_children("*_visual*", "MeshInstance3D", true, false)[0]
	return {
		"mass": piece.mass,
		"center": piece.center_of_mass,
		"friction": piece.physics_material_override.friction,
		"hulls": hulls,
		"hue": body.material_override.albedo_color.h,
	}
