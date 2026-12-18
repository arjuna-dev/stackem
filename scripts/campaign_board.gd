extends "res://scripts/terrain_board.gd"

const Levels = preload("res://game_levels.gd")
const Opening = preload("res://scripts/campaign_opening.gd")
var level: Dictionary
var pads := []
var pads_by_rid := {}
var balls := []
var opening
var action: Button
var committed := false
var stable_time := 0.0
var height_cm := 0
var placed := 0
var last_status := ""
var held_name: Label
var status: Label
var hovered: Node3D
var lifting := false
var lift_y: float
var original_edge_materials := {}
var hover_material := StandardMaterial3D.new()
var selected_material := StandardMaterial3D.new()


func begin(owner_game, data: Dictionary) -> void:
	game = owner_game
	level = data
	zones = level.zones
	game.camera.pitch = level.pitch
	game.camera.distance_from_target = 42
	game.camera.focus_position = level.focus
	game.camera.size = level.zoom
	game.camera._update_camera()
	_setup_hud()
	_setup_highlight(hover_material, 0.6)
	_setup_highlight(selected_material, 1.0)
	if level.type == Levels.DROP:
		game.get_node("Ground").hide()
		game.get_node("Ground").collision_layer = 0
		game.get_node("Ground").collision_mask = 0
		opening = Opening.new()
		add_child(opening)
		opening.build(level)
	else:
		_build_pads()
		for pad in get_children():
			if pad.is_in_group("start_pad"):
				pads.append(pad)
				pads_by_rid[pad.get_rid()] = pad
				if level.type == Levels.CATCH:
					var material := PhysicsMaterial.new()
					material.friction = level.pad_friction
					material.rough = true
					pad.physics_material_override = material
		for spec in level.balls:
			_marker(spec.at, spec.radius)
	if level.selectable:
		_fill_ground()
	else:
		_spawn_next()
	_update_status()


func _setup_hud() -> void:
	var hud = game.get_node("GameHUD")
	hud.get_node("ExitButton").text = "PAUSE"
	hud.get_node("PhysicsPanel").visible = Levels.DEV_MODE
	hud.get_node("PhysicsPanel/Controls/FaceSnap").hide()
	if level.type == Levels.CATCH:
		hud.get_node("PhysicsPanel/Controls/Friction").value = level.piece_friction
	game.drop_hud_button.disabled = true
	game.stats_label.hide()
	var objectives := VBoxContainer.new()
	objectives.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objectives.add_theme_constant_override("separation", 2)
	hud.add_child(objectives)
	objectives.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	objectives.offset_left = -380
	objectives.offset_right = 380
	objectives.offset_top = 78
	_objective_line(objectives, "%s   ·   %s" % [level.name, level.type], 24)
	var copy = {
		Levels.CLASSIC: ["Stack every piece", "Only the first piece may touch the foundation."],
		Levels.RANGE: ["Build within the target height", "Use every piece. Only the first may touch the foundation."],
		Levels.CATCH: ["Build a structure that catches the ball", "Use every piece. Multiple pieces may touch the foundation."],
		Levels.DROP: ["Drop the piece through the opening", "Avoid the top surface. Lowering is disabled."]
	}
	_objective_line(objectives, copy[level.type][0], 32)
	_objective_line(objectives, copy[level.type][1], 19)
	status = _objective_line(objectives, "", 21)
	held_name = hud.get_node("InfinitePieceName")
	if level.type in [Levels.RANGE, Levels.CATCH]:
		action = Button.new()
		action.text = "Validate Tower" if level.type == Levels.RANGE else "Release Ball"
		action.theme = game.StackTheme.create()
		action.theme_type_variation = &"PrimaryButton"
		action.position = Vector2(24, 690)
		action.size = Vector2(290, 60)
		action.focus_mode = Control.FOCUS_NONE
		action.disabled = true
		action.pressed.connect(commit)
		hud.add_child(action)
	_setup_control_guides(hud, objectives)


func _setup_control_guides(hud: CanvasLayer, objectives: VBoxContainer) -> void:
	var piece: Label = game.controls_label
	var camera_guide: Label = game.get_node("DesktopUI/CameraGuide")
	var vertical := "R / F — Raise or lower" if level.lower else "R — Raise"
	var shifted := "Shift + Up / Down — Raise or lower" if level.lower else "Shift + Up — Raise"
	piece.text = "\n".join([
		"A / D — Left or right     W / S — Away or closer",
		vertical + "     Up / Down — Tilt",
		"Left / Right — Roll     Shift + Left / Right — Turn",
		shifted + "     Space — Drop",
		"Command — Caffeinated Mode",
		"%s — Precision Mode" % game.precision_key_label(),
	])
	camera_guide.text = "\n".join([
		"Q / E — Turn camera     Wheel or pinch — Zoom",
		"Middle drag or two fingers — Orbit",
		"Hold Shift — Pan",
		"P / Esc — Pause     Enter — Restart     F11 — Full screen",
	])
	for guide in [piece, camera_guide]:
		guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layout := _layout_hud.bind(hud, objectives, piece, camera_guide)
	get_viewport().size_changed.connect(layout)
	for guide in [piece, camera_guide]:
		guide.resized.connect(layout)
	layout.call()


func _layout_hud(hud: CanvasLayer, objectives: VBoxContainer, piece: Label, camera_guide: Label) -> void:
	const CLEARANCE := 14.0
	const MARGIN := 24.0
	if not is_inside_tree():
		return
	var viewport_width := get_viewport().get_visible_rect().size.x
	var restart: Button = hud.get_node("RestartButton")
	var pause_button: Button = hud.get_node("ExitButton")
	var column_width := minf(530.0, maxf(1.0, viewport_width * 0.5 - 130.0 - MARGIN - CLEARANCE))
	piece.offset_right = MARGIN + column_width
	camera_guide.offset_left = -MARGIN - column_width
	var objective_half_width := minf(380.0, viewport_width * 0.5 - MARGIN)
	objectives.offset_left = -objective_half_width
	objectives.offset_right = objective_half_width
	var top := maxf(restart.get_rect().end.y, pause_button.get_rect().end.y) + CLEARANCE
	if piece.visible and MARGIN + column_width + CLEARANCE > viewport_width * 0.5 - objective_half_width:
		top = maxf(top, maxf(piece.get_rect().end.y, camera_guide.get_rect().end.y) + CLEARANCE)
	objectives.offset_top = top


func _objective_line(parent: VBoxContainer, caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.08))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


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


func _process(_delta: float) -> void:
	if not game or game.game_over or not level.selectable:
		return
	var candidate = null
	if not busy and not game.current_stackable:
		candidate = inventory_at(get_viewport().get_mouse_position())
	if candidate != hovered:
		_highlight(hovered, null)
		hovered = candidate
		_highlight(hovered, hover_material)


func _update_status() -> void:
	var detail = "%d / %d released" % [game.dropped_count, game.piece_queue.size()]
	if level.type == Levels.RANGE:
		detail += "   ·   Height %.2f m   ·   Target %.2f–%.2f m" % [height_cm / 100.0, level.min_cm / 100.0, level.max_cm / 100.0]
	if level.type == Levels.DROP and level.wind != Vector3.ZERO:
		var wind: Vector3 = game.camera.global_basis.inverse() * level.wind
		var direction := roundi(atan2(-wind.y, wind.x) / (PI / 4))
		var arrows := ["→","↘","↓","↙","←","↖","↑","↗"]
		detail += "   ·   Wind %s  %.2f m/s²" % [arrows[wrapi(direction,0,8)], level.wind.length()]
	if busy:
		detail += "   ·   In flight"
	elif stable_time > 0:
		detail += "   ·   Stable %.1f / %.1f s" % [stable_time, level.seconds]
	elif not game.current_stackable and not waiting.is_empty():
		detail += "   ·   Click a piece"
	elif committed:
		detail += "   ·   Testing"
	if last_status != detail:
		last_status = detail
		status.text = detail


func _spawn_next() -> void:
	game.current_asset = game.piece_queue[game.dropped_count]
	var piece = game.create_stackable_object(false)
	piece.set_downloaded_model(game._native_model())
	_activate(piece)


func select(piece) -> void:
	if game.game_over or busy or game.current_stackable or not waiting.has(piece):
		return
	game.current_asset = game.piece_queue[waiting[piece]]
	waiting.erase(piece)
	_highlight(hovered, null)
	hovered = null
	_activate(piece, true)


func _activate(piece, from_inventory := false) -> void:
	game.current_stackable = piece
	piece.collision_layer = 1
	piece.collision_mask = 1
	piece.rotation_collision_mask = piece.collision_mask
	piece.set_input_enabled(not from_inventory)
	game._connect_current_stackable()
	game._apply_active_piece_physics()
	if from_inventory:
		var top := maxf(PAD_HEIGHT, game.get_tower_height_cm() / 100.0)
		lift_y = top + level.gap - piece.bottom_offset(piece.basis)
		lifting = true
		_highlight(piece, selected_material)
	else:
		var orientation := Basis.from_euler(level.angles * (PI / 180.0))
		var center := Vector3(level.offset.x, level.gap - piece.bottom_offset(orientation), level.offset.y)
		piece.global_transform = Transform3D(orientation, center)
		piece.sync_manual_transform()
	held_name.text = piece.piece_name
	held_name.show()
	game.drop_hud_button.disabled = from_inventory
	_update_status()


func _lift(delta: float) -> void:
	var piece = game.current_stackable
	var before: Transform3D = piece.global_transform
	var pose := before
	pose.origin.y = move_toward(before.origin.y, maxf(before.origin.y, lift_y), 28.0 * delta)
	piece.global_transform = piece._sweep_held(pose, false)
	if piece.position.y >= lift_y - 0.005 or is_equal_approx(piece.position.y, before.origin.y):
		lifting = false
		piece.set_input_enabled(true)
		game.drop_hud_button.disabled = false


func restrict_pose(current: Transform3D, target: Transform3D) -> Transform3D:
	if not level.horizontal:
		target.origin.x = current.origin.x
		target.origin.z = current.origin.z
	if not level.rotation:
		target.basis = current.basis
	if not level.lower or opening:
		target.origin.y = maxf(current.origin.y, target.origin.y)
	if not level.raise:
		target.origin.y = minf(current.origin.y, target.origin.y)
	return target


func released(piece) -> void:
	busy = true
	_highlight(piece, null)
	piece.foundation = game.dropped_count <= level.roots
	held_name.hide()
	held_name.text = ""
	game.drop_hud_button.disabled = true
	game.drop_button.pressed.disconnect(piece._on_drop_button_pressed)
	if opening:
		piece.constant_force = level.wind * piece.mass
	_update_status()


func _advance() -> void:
	busy = false
	game.current_stackable = null
	game.sfx_requested.emit("contact")
	if game.dropped_count < game.piece_queue.size():
		if not level.selectable:
			_spawn_next()
	elif action:
		action.disabled = false
	_update_status()


func _outside(body) -> bool:
	var pos: Vector3 = body.global_position
	return maxf(absf(pos.x), absf(pos.z)) > level.boundary or pos.y < game.FALL_CLEANUP_Y


func _touches(body, collider) -> bool:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state:
		for i in state.get_contact_count():
			if state.get_contact_collider(i) == collider.get_rid():
				return true
	return false


func _check_construction_contact(piece, floor_body: StaticBody3D) -> bool:
	var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	if state == null:
		return false
	for i in state.get_contact_count():
		var collider_id := state.get_contact_collider(i)
		var collider: StaticBody3D
		var reason: String
		if collider_id == floor_body.get_rid():
			collider = floor_body
			reason = " hit the floor."
		elif not piece.foundation and pads_by_rid.has(collider_id):
			collider = pads_by_rid[collider_id]
			reason = " touched the pad illegally."
		else:
			continue
		print("Campaign contact ", level.id, " piece=", piece.piece_name,
			" collider=", collider.get_path(), " point=", state.get_contact_collider_position(i),
			" released=", game.dropped_count, " supported=", placed)
		finish(false, piece.piece_name + reason)
		return true
	return false


func _quiet(body) -> bool:
	return body.sleeping or (body.linear_velocity.length() < 0.08 and body.angular_velocity.length() < 0.08)


func _physics_process(delta: float) -> void:
	if not game or game.game_over:
		return
	if opening:
		_update_status()
		_check_passage(delta)
		return
	if lifting:
		_lift(delta)
	var floor_body = game.get_node("Ground")
	var supported: Dictionary = game._supported_solids(pads)
	placed = supported.size()
	var highest := PAD_HEIGHT
	for piece in supported:
		highest = maxf(highest, piece.get_world_top_y())
	height_cm = roundi((highest - PAD_HEIGHT) * 100)
	var still := true
	var asleep := true
	for piece in game.stackable_objects:
		if not piece.is_dropped:
			continue
		if _outside(piece):
			return finish(false, piece.piece_name + " left the board.")
		if _check_construction_contact(piece, floor_body):
			return
		still = still and _quiet(piece)
		asleep = asleep and piece.sleeping
	if busy and supported.has(game.current_stackable):
		_advance()
	if game.dropped_count == game.piece_queue.size() and (committed or level.type == Levels.CLASSIC):
		var valid: bool = placed == game.dropped_count and _in_range()
		if level.type == Levels.CATCH and not valid and asleep:
			return finish(false, "Construction lost its support.")
		if level.type == Levels.RANGE and not valid:
			return finish(false, "Outside the target range." if not _in_range() else "Structure lost support.")
		for ball in balls:
			if _outside(ball):
				return finish(false, "Ball escaped the board.")
			var caught := false
			for other in ball.get_colliding_bodies():
				if (other == floor_body or pads.has(other)) and _touches(ball, other):
					return finish(false, "Ball hit the floor or pad.")
				if supported.has(other) and _supports_ball(ball, other):
					caught = true
			still = still and caught and _quiet(ball)
		stable_time = stable_time + delta if valid and still else 0.0
		if stable_time >= level.seconds:
			return finish(true, "Ball retained." if level.type == Levels.CATCH else "Structure stable.")
	_update_status()


func _supports_ball(ball, other) -> bool:
	var state := PhysicsServer3D.body_get_direct_state(ball.get_rid())
	if state:
		for i in state.get_contact_count():
			if state.get_contact_collider(i) == other.get_rid() and state.get_contact_local_normal(i).y > 0.0:
				return true
	return false


func _in_range() -> bool:
	return height_cm >= level.min_cm and height_cm <= level.max_cm


func commit() -> void:
	if not action or action.disabled or game.game_over or committed or game.current_stackable:
		return
	committed = true
	action.disabled = true
	for spec in level.balls:
		var ball := RigidBody3D.new()
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = spec.radius
		shape.shape = sphere
		ball.add_child(shape)
		ball.mass = spec.mass
		ball.physics_material_override = PhysicsMaterial.new()
		ball.physics_material_override.bounce = spec.bounce
		ball.continuous_cd = true
		ball.contact_monitor = true
		ball.max_contacts_reported = 24
		ball.position = spec.at
		add_child(ball)
		_marker(Vector3.ZERO, spec.radius, ball)
		balls.append(ball)
	for marker in get_children():
		if marker is MeshInstance3D:
			marker.hide()


func _marker(at: Vector3, radius: float, parent = null) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ffd16b")
	if not parent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.32
	visual.material_override = mat
	visual.position = at
	(parent if parent else self).add_child(visual)


func _check_passage(delta: float) -> void:
	if not busy:
		return
	var piece = game.current_stackable
	if _outside(piece):
		return finish(false, "Missed the opening.")
	var result: String = opening.check(piece, delta)
	if result == "passed":
		if game.dropped_count < game.piece_queue.size():
			game.stackable_objects.erase(piece)
			piece.queue_free()
		_advance()
		if game.dropped_count == game.piece_queue.size():
			finish(true, "Entire piece passed through the opening.")
	elif result != "":
		finish(false, result)


func finish(won: bool, reason: String) -> void:
	if game.game_over:
		return
	game.game_over = true
	game.campaign_completed = won
	_highlight(hovered, null)
	_highlight(game.current_stackable, null)
	held_name.hide()
	if game.current_stackable:
		game.current_stackable.set_input_enabled(false)
	var panel = game.get_node("GameHUD/ResultPanel")
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	var content = panel.get_node("Content")
	content.get_node("Title").text = "Level Complete" if won else "Level Failed"
	content.get_node("Eyebrow").text = level.name
	if not opening:
		reason += "\n%d / %d released   ·   %d supported   ·   %.2f m" % [game.dropped_count, game.piece_queue.size(), placed, height_cm / 100.0]
	if level.type == Levels.RANGE:
		reason += "   ·   Target %.2f–%.2f m" % [level.min_cm / 100.0, level.max_cm / 100.0]
	content.get_node("Message").text = reason
	content.get_node("Restart").text = "Play Again" if won else "Restart Level"
	content.get_node("Menu").text = "Level Select"
	if won:
		game.campaign_level_completed.emit(game.campaign_level_number)
		if game.campaign_level_number < Levels.LEVELS.size():
			var next := Button.new()
			next.text = "Next Level"
			next.theme_type_variation = &"PrimaryButton"
			next.custom_minimum_size.y = 52
			next.pressed.connect(func(): game.next_level_requested.emit())
			content.add_child(next)
			content.move_child(next, 3)
	else:
		print("Campaign loss ", level.id, " ", reason)
	game.replay.finish(content, won)
	panel.show()
	get_tree().paused = true
