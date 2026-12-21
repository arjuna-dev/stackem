extends Node3D

const Factory = preload("res://native_piece_factory.gd")
const PAD_HEIGHT = 0.32
var game
var refill_enabled := false
var waiting := {}
var busy := false
var zones: Array


func setup(owner_game, areas: Array) -> void:
	game = owner_game
	zones = areas
	_build_pads()
	game.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	game.camera.pitch = -52
	game.camera.distance_from_target = 42
	game.camera.focus_position = Vector3(0, 1, 0)
	game.camera.size = 37 if game.piece_queue.size() > 12 else 31
	game.camera._update_camera()
	_fill_ground()
	game.piece_name_label.text = "Click a piece, then drop it on a glowing base"
	game.drop_hud_button.disabled = true


func _build_pads() -> void:
	for zone in zones:
		var pad = StaticBody3D.new()
		pad.position = Vector3(zone.x, PAD_HEIGHT / 2, zone.y)
		add_child(pad)
		pad.add_to_group("start_pad")
		var box = BoxShape3D.new()
		box.size = Vector3(zone.z, PAD_HEIGHT, zone.w)
		var shape = CollisionShape3D.new()
		shape.shape = box
		pad.add_child(shape)
		var surface = MeshInstance3D.new()
		var mesh = BoxMesh.new()
		mesh.size = box.size
		surface.mesh = mesh
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color("e1fff2")
		mat.emission_enabled = true
		mat.emission = Color("94ffe1")
		mat.emission_energy_multiplier = 1.8
		surface.material_override = mat
		pad.add_child(surface)


func _fill_ground() -> void:
	for index in game.piece_queue.size():
		game.current_asset = game.piece_queue[index]
		var piece = game.create_stackable_object(false)
		piece.set_input_enabled(false)
		piece.set_downloaded_model(game._native_model())
		var count = game.piece_queue.size()
		var angle = TAU * index / count
		var radius = 13.0 if count > 12 else 10.0
		var pos = Vector3(cos(angle) * radius * 1.25, 0, sin(angle) * radius)
		pos.y = -piece.get_world_bounds(Transform3D.IDENTITY).position.y + 0.015
		piece.position = pos
		piece.sync_manual_transform()
		piece.collision_layer = 2
		piece.collision_mask = 0
		waiting[piece] = index


func pick(screen: Vector2) -> void:
	var piece = inventory_at(screen)
	if piece:
		select(piece)


func inventory_at(screen: Vector2):
	var start = game.camera.project_ray_origin(screen)
	var end = start + game.camera.project_ray_normal(screen) * 200
	var hit = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 3))
	if hit and waiting.has(hit.collider):
		return hit.collider
	return null


func select(piece) -> void:
	if busy or game.game_over or game.campaign_completed or not waiting.has(piece):
		return
	if is_instance_valid(game.current_stackable):
		return
	game.asset_index = waiting[piece]
	waiting.erase(piece)
	game.current_asset = game.piece_queue[game.asset_index]
	game.current_stackable = piece
	piece.collision_layer = 1
	piece.collision_mask = 1
	piece.set_input_enabled(true)
	game._connect_current_stackable()
	game._apply_active_piece_physics()
	game.piece_name_label.text = piece.piece_name
	var pickup_pose = piece.global_transform
	pickup_pose.origin.y += 1.5
	piece.apply_manual_transform(pickup_pose)


func landed() -> void:
	game.current_stackable = null
	game.drop_hud_button.disabled = true
	game.piece_name_label.text = "Checking the tower..."
	var still = 0
	var frames = 0
	var sample = {}
	while not game.game_over and still < 20:
		frames += 1
		await get_tree().physics_frame
		still = still + 1 if game.is_tower_settled(0.22) else 0
		# Contacts can jitter even when no body has shifted appreciably.
		if frames % 30 == 1:
			var quiet = not sample.is_empty()
			for piece in game.stackable_objects:
				if not piece.is_dropped:
					continue
				if sample.has(piece) and sample[piece].distance_to(piece.position) > 0.08:
					quiet = false
				sample[piece] = piece.position
			if quiet:
				break
		if frames >= 600:
			game._fail_local_game("The tower did not settle.")
			return
	if game.game_over:
		return
	busy = false
	game.piece_name_label.text = "Click the next piece"
	var height = maxi(0, game.get_tower_height_cm() - 32)
	if refill_enabled and waiting.is_empty():
		_fill_ground()
	game.stack_settled.emit(game.dropped_count, height)
	if game.local_mode == "campaign":
		if height >= game.campaign_target_cm:
			game.campaign_completed = true
			game.piece_name_label.text = "Level complete!"
			game.campaign_level_completed.emit(game.campaign_level_number)
		elif waiting.is_empty():
			game._fail_local_game("No pieces left. Try another arrangement.")


var hovered: Node3D
var lifting := false
var lift_y: float
var original_edge_materials := {}
var hover_material := StandardMaterial3D.new()
var selected_material := StandardMaterial3D.new()

func _setup_highlight(material: StandardMaterial3D, strength: float) -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.055, 0.045, strength)


func _highlight(piece, material) -> void:
	if is_instance_valid(piece):
		for mesh in piece.downloaded_model.find_children("*_edge_lines", "MeshInstance3D", true, false):
			if material != null:
				if not original_edge_materials.has(mesh):
					original_edge_materials[mesh] = mesh.material_override
				mesh.material_override = material
			elif original_edge_materials.has(mesh):
				mesh.material_override = original_edge_materials[mesh]
				original_edge_materials.erase(mesh)
