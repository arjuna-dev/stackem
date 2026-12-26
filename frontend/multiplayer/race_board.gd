extends "res://scripts/terrain_board.gd"

const Solo = preload("res://scripts/solo_infinite.gd")
const Defaults = preload("res://scripts/playtest.gd")
var room
var view = preload("res://frontend/multiplayer/arena_view.gd").new()
var sky := false
var seed_value := 0
var seq := 0
var elapsed := 0.0
var quiet := 0.0
var fallen := {}
var pads := []
var base
var parked
var recovering
var pending_spawn := {}
var in_flight
var collapse := false
var eliminated := false
var height := 0
var waiting_ack := false
var changing := false
var rest_poses := {}


func begin(board, controller, state: Dictionary) -> void:
	game = board
	room = controller
	sky = room.mode == "height"
	seed_value = int(state.seed)
	game.competitive = true
	game.local_mode = "race"
	game.piece_queue = state.order.duplicate()
	game.start_button.hide()
	game._apply_mode_camera_and_world()
	game.run.configure(game)
	_setup_highlight(hover_material, 0.6)
	_setup_highlight(selected_material, 1)
	zones = [Vector4(0,0,6,6)]
	_build_pads()
	for child in get_children():
		if child.is_in_group("start_pad"):
			pads.append(child)
			for node in child.get_children():
				if node is MeshInstance3D:
					node.material_override.emission_energy_multiplier = 0.35
	var cam = game.camera
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.pitch = -32 if sky else -52
	cam.focus_position = Vector3(0,2,0)
	cam.size = 18 if sky else 39
	cam.mouse_orbit_scale = Solo.MOUSE_ORBIT_SCALE
	cam.trackpad_orbit_gain = Solo.TRACKPAD_ORBIT_GAIN
	cam.trackpad_pan_gain = Solo.TRACKPAD_PAN_GAIN
	add_child(view)
	view.setup(game,state.players,room.pid)
	cam._update_camera()
	for player in state.players:
		if player.id != room.pid:
			for i in state.order.size():
				view.add_shape(player.id,i+1,state.order[i])
	if sky:
		_spawn(state.order[0],1)
	else:
		_fill_ground()
		for piece in waiting:
			piece.multiplayer_piece_index = waiting[piece]+1
			piece.ray_cast.hide()
	view.publish(room)


func _event(action: String, piece = null, fields := {}) -> void:
	if room.phase != "playing":
		return
	seq += 1
	fields.action = action
	fields.seq = seq
	if piece:
		fields.id = piece.multiplayer_piece_index
	room.send(fields)


func accept(state: Dictionary, me: Dictionary) -> void:
	if state.has("spawn"):
		var entry = state.spawn
		if entry.owner != room.pid:
			view.add_shape(entry.owner,int(entry.id),entry.piece)
		elif int(entry.id) == game.stackable_objects.size()+1:
			# The server may issue the next piece just as a late collapse
			# starts locally. Keep its index reserved until recovery.
			pending_spawn = entry
	if not pending_spawn.is_empty() and not changing and not game.current_stackable and fallen.is_empty() and me.fallen == 0 and not busy and me.lives > 0 and int(me.seq) == seq:
		game.piece_queue.append(pending_spawn.piece)
		_spawn(pending_spawn.piece,int(pending_spawn.id))
		pending_spawn = {}
	if int(me.seq) == seq:
		waiting_ack = false
	if me.lives <= 0 and not eliminated:
		eliminated = true
		game.round_locked = true
		_park()


func start_play() -> void:
	# The first Sky Race piece was built behind the loading barrier.
	if sky and seq == 0 and game.current_stackable:
		_event("pick",game.current_stackable)


func _spawn(asset: String, id: int) -> void:
	game.current_asset = asset
	var piece = game.create_stackable_object(false)
	piece.multiplayer_piece_index = id
	piece.set_downloaded_model(game._native_model())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + id
	var orientation := Solo.orientation(piece,rng)
	var pos := Solo.offset(rng)
	pos.y = PAD_HEIGHT + height/100.0 + Solo.gap(id-1) - piece.bottom_offset(orientation)
	piece.global_transform = Transform3D(orientation,pos)
	piece.sync_manual_transform()
	_control(piece,false)
	focus_tower()


func focus_tower() -> void:
	if view.overview:
		return
	game.camera.focus_position = Vector3(0,2+height/100.0,0)
	game.camera.focus_offset = Vector3.ZERO


func _control(piece, lift: bool) -> void:
	game.current_stackable = piece
	if not sky and not view.overview:
		game.camera.set_focus_target(piece)
	game.current_asset = game.piece_queue[piece.multiplayer_piece_index-1]
	piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	piece.freeze = true
	piece.is_dropped = false
	piece.has_contacted = false
	piece.foundation = false
	piece.collision_layer = 1
	piece.collision_mask = 1
	piece.rotation_collision_mask = 1
	piece.sync_manual_transform()
	piece.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	piece.ray_cast.visible = true
	piece.ray_cast.enabled = true
	piece.ray_cast.set_process(true)
	Defaults.apply_defaults(piece,Solo.FRICTION)
	piece.set_input_enabled(not lift)
	if not piece.dropped.is_connected(game._on_object_dropped):
		game._connect_current_stackable()
	_highlight(hovered,null)
	hovered = null
	_highlight(piece,selected_material)
	lifting = lift
	lift_y = PAD_HEIGHT + height/100.0 + 1.8 - piece.bottom_offset(piece.basis)
	_event("pick",piece)


# The camera is outside the containment walls, including in arena view.
# Exclude only those walls from the ray, keeping physical collisions intact.
func inventory_at(screen: Vector2):
	var start: Vector3 = game.camera.project_ray_origin(screen)
	var end: Vector3 = start + game.camera.project_ray_normal(screen) * game.camera.far
	var query := PhysicsRayQueryParameters3D.create(start, end, 3, view.walls)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and waiting.has(hit.collider):
		return hit.collider
	return null


func select(piece) -> void:
	if busy or (sky and changing) or eliminated or waiting_ack or game.current_stackable or not waiting.has(piece):
		return
	waiting.erase(piece)
	_control(piece,true)


func released(piece) -> void:
	rest_poses.erase(piece)
	# A recovered rigid body can retain its previous sleeping flag.
	piece.can_sleep = false
	piece.sleeping = false
	_highlight(piece,null)
	fallen.erase(piece)
	if not base:
		base = piece
		base.foundation = true
	game.current_stackable = null
	in_flight = piece
	busy = true
	quiet = 0
	_event("release",piece)


func _park() -> void:
	var piece = game.current_stackable
	if not piece:
		return
	piece.set_input_enabled(false)
	piece.collision_layer = 0
	piece.collision_mask = 0
	piece.hide()
	_highlight(piece,null)
	# A second collapse while lifting a fallen item must not overwrite the
	# unplayed Sky Race piece. Resume this pickup first after the island rests.
	if fallen.has(piece):
		recovering = piece
	else:
		parked = piece
	game.current_stackable = null
	lifting = false


func _fall(piece) -> void:
	if fallen.has(piece):
		return
	if not collapse:
		_park()
	collapse = true
	busy = true
	quiet = 0
	if base == piece:
		base = null
	if in_flight == piece:
		in_flight = null
	fallen[piece] = true
	waiting[piece] = piece.multiplayer_piece_index-1
	_event("fall",piece)


# Contact-monitor lists can lag a lift or separation by a physics tick.
func _touching(piece, surface) -> bool:
	var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	if state:
		for i in state.get_contact_count():
			if state.get_contact_collider(i) == surface.get_rid():
				return true
	return false


# A tall stack can oscillate indefinitely above the speed threshold.
# Compare against a fixed pose, so continuous drift resets the quiet timer.
func _moving(piece: RigidBody3D) -> bool:
	if piece.sleeping:
		rest_poses.erase(piece)
		return false
	var speed := maxf(piece.linear_velocity.length(),piece.angular_velocity.length())
	if speed > 0.2:
		rest_poses.erase(piece)
		return speed > 0.06
	var pose := piece.global_transform
	if not rest_poses.has(piece):
		rest_poses[piece] = pose
		return speed > 0.06
	var anchor: Transform3D = rest_poses[piece]
	if pose.origin.distance_to(anchor.origin) > 0.005 or pose.basis.get_rotation_quaternion().angle_to(anchor.basis.get_rotation_quaternion()) > 0.005:
		rest_poses[piece] = pose
		return speed > 0.06
	return false


func _physics_process(delta: float) -> void:
	if not game:
		return
	elapsed += delta
	if elapsed >= 0.08:
		elapsed = 0
		view.publish(room)
	if eliminated:
		return
	if lifting:
		var piece = game.current_stackable
		var before: float = piece.position.y
		var pose: Transform3D = piece.global_transform
		pose.origin.y = move_toward(before,maxf(before,lift_y),delta*28.0)
		piece.apply_manual_transform(pose)
		if piece.position.y >= lift_y-0.005 or is_equal_approx(before,piece.position.y):
			lifting = false
			piece.set_input_enabled(true)
	var floor_body = game.get_node("Ground")
	var still := true
	var stack_moved := false
	for piece in game.stackable_objects:
		if not piece.is_dropped:
			continue
		var contacts = piece.get_colliding_bodies()
		piece.continuous_cd = contacts.is_empty() and piece.linear_velocity.length()*delta > game.SOLO_CCD_STEP
		if (contacts.has(floor_body) and _touching(piece, floor_body)) or (
				piece != base and contacts.has(pads[0]) and _touching(piece, pads[0])):
			_fall(piece)
		if _moving(piece):
			still = false
			if piece != in_flight and not fallen.has(piece):
				stack_moved = true
	if stack_moved and not changing and not collapse and game.run.count > 0:
		changing = true
		quiet = 0
		_event("moving")
	if not (busy or changing) or (in_flight and not in_flight.has_contacted and not in_flight.sleeping):
		return
	quiet = quiet + delta if still else 0.0
	if quiet < 0.42:
		return
	# Follow contacts from the one valid foundation, excluding ground
	# inventory and the controlled piece even if it props up the stack.
	var supported := {}
	if base and base.get_colliding_bodies().has(pads[0]):
		supported[base] = true
	var queue := supported.keys()
	while not queue.is_empty():
		var piece = queue.pop_back()
		for other in piece.get_colliding_bodies():
			if other is RigidBody3D and other.is_dropped and not fallen.has(other) and not supported.has(other):
				supported[other] = true
				queue.append(other)
	var settled_height := 0
	for piece in game.stackable_objects:
		if piece.is_dropped and not piece.can_sleep:
			piece.can_sleep = true
		if not piece.is_dropped or fallen.has(piece):
			continue
		if not supported.has(piece):
			# A gap in the contact graph alone is not a floor impact.
			# A moving or temporarily propped piece still needs validation.
			if not piece.sleeping or game.current_stackable:
				return
			_fall(piece)
			return
		settled_height = maxi(settled_height,roundi((piece.get_world_top_y()-PAD_HEIGHT)*100))
	height = settled_height
	view.publish(room)
	_event("rest",null,{"height":height,"count":supported.size()})
	waiting_ack = true
	in_flight = null
	busy = false
	collapse = false
	changing = false
	game.run.count = supported.size()
	if recovering or (parked and fallen.is_empty()):
		var piece = recovering if recovering else parked
		if recovering:
			recovering = null
		else:
			parked = null
		# Keep the same identity and rotation, clearing a changed support.
		piece.position.y = maxf(piece.position.y, PAD_HEIGHT + height/100.0 + 1.8 - piece.bottom_offset(piece.basis))
		piece.show()
		_control(piece,false)
	if sky:
		if not fallen.is_empty() and not view.overview:
			game.camera.size = 40
			game.camera.focus_position = Vector3.ZERO
		elif not view.overview:
			game.camera.size = 18
			focus_tower()


func _process(_delta: float) -> void:
	if not game or eliminated:
		return
	var candidate = null
	if not busy and not waiting_ack and not (sky and changing) and not game.current_stackable:
		candidate = inventory_at(get_viewport().get_mouse_position())
	if candidate != hovered:
		_highlight(hovered,null)
		hovered = candidate
		_highlight(hovered,hover_material)
