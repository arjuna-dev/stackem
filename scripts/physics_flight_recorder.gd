extends Node

# Native editor builds only. No physics writes, contact-limit changes or replay input.
# The file is a sequence of FileAccess.get_var(false) records: header, then ticks.
const FOLDER := "res://.godot/physics-flight"
const MAX_BYTES := 64 * 1024 * 1024
const MAX_CAPTURES := 3
var game
var header := {}
var pending := []
var previous := {}
var ring: Array[PackedByteArray] = []
var head := 0
var used := 0
var size_bytes := 0
var tick := 0
var elapsed := 0.0
var trigger := {}
var captures := 0
var hz := 0


func _ready() -> void:
	game = get_parent()
	hz = Engine.physics_ticks_per_second
	ring.resize(15 * hz + 1)
	var revision := []
	var path := ProjectSettings.globalize_path("res://")
	var ok := OS.execute("git", ["-C", path, "rev-parse", "HEAD"], revision) == 0
	var dirty := OS.execute("git", ["-C", path, "diff", "--quiet", "HEAD", "--", "*.gd", "project.godot"]) != 0
	var space: RID = game.get_world_3d().space
	var settings := {}
	for key in game.run.SOLVER:
		settings[key] = PhysicsServer3D.space_get_param(space, key)
	var ground = game.get_node("Ground")
	header = {
		"format": 1, "local_edits": dirty, "run": "%d-%d-%d" % [Time.get_unix_time_from_system(), OS.get_process_id(), get_instance_id()],
		"revision": str(revision[0]).strip_edges() if ok else "unknown",
		"game": ProjectSettings.get_setting("application/config/version"), "variant": game.run.variant,
		"seed": game.run.rng.seed, "time_scale": Engine.time_scale, "engine": Engine.get_version_info().string,
		"backend": ProjectSettings.get_setting("physics/3d/physics_engine", "DEFAULT"), "hz": hz, "space_params": settings,
		"max_steps": Engine.max_physics_steps_per_frame, "gravity": ProjectSettings.get_setting("physics/3d/default_gravity"),
		"ground": [ground.get_instance_id(), ground.global_transform, _geometry(ground)],
		"geometry": {}, "sequence": [], "archived": game.run.archived.size(),
		"body_fields": "id pose linear angular dv dw frozen sleeping dropped credited foundation ccd mass com inverse_inertia contacts",
		"contact_fields": "other own_shape other_shape point other_point normal impulse",
	}
	# A restored run can already have several bodies.
	for body in game.stackable_objects:
		watch(body, "restored")
	# Observe after the controller, including sweeps and V1 retirement.
	process_physics_priority = 100
	process_mode = PROCESS_MODE_ALWAYS
	print("Physics recorder V", game.run.variant, " ready: ", ProjectSettings.globalize_path(FOLDER))


func _geometry(body) -> Array:
	var shapes := []
	for owner in body.get_shape_owners():
		for index in body.shape_owner_get_shape_count(owner):
			var shape = body.shape_owner_get_shape(owner, index)
			var dimensions
			if shape is SphereShape3D:
				dimensions = shape.radius
			elif shape is ConvexPolygonShape3D:
				dimensions = shape.points
			elif shape is BoxShape3D:
				dimensions = shape.size
			shapes.append([body.shape_owner_get_shape_index(owner, index), shape.get_class(),
				body.shape_owner_get_transform(owner), dimensions, shape.margin, body.is_shape_owner_disabled(owner)])
	return shapes


func watch(body, kind := "spawn") -> void:
	if captures >= MAX_CAPTURES:
		return
	var key: String = body.piece_name + (" (base)" if body.live_foundation else "")
	if not header.geometry.has(key):
		header.geometry[key] = _geometry(body)
	header.sequence.append([body.get_instance_id(), key, tick, game.run.rng.state, game.run.physics(body)])
	body.controlled_impulse.connect(_impulse.bind(body.get_instance_id()))
	event(kind, body)


func _impulse(other, impulse: Vector3, point: Vector3, source: int) -> void:
	if captures >= MAX_CAPTURES:
		return
	pending.append(["push", source, other.get_instance_id(), impulse, point])


func event(kind: String, body, details := {}) -> void:
	if captures >= MAX_CAPTURES:
		return
	pending.append([kind, body.get_instance_id() if body else 0, body.global_transform if body else null, details])
	if kind in ["loss", "complete"]:
		_request(kind, body)


func _request(reason: String, body = null) -> void:
	if trigger.is_empty() and captures < MAX_CAPTURES:
		trigger = {"tick": tick, "reason": reason, "body": body.get_instance_id() if body else 0}


func _input(input: InputEvent) -> void:
	if input is InputEventKey and input.pressed and not input.echo and input.keycode == KEY_L \
			and input.ctrl_pressed and input.alt_pressed and input.shift_pressed:
		_request("manual")
		if get_tree().paused:
			_flush()


func _sample(body, rows: Array) -> void:
	var id: int = body.get_instance_id()
	var before: Array = previous.get(id, [])
	var pose: Transform3D = body.global_transform
	var v: Vector3 = body.linear_velocity
	var w: Vector3 = body.angular_velocity
	var dv := Vector3.ZERO
	var dw := Vector3.ZERO
	if not before.is_empty():
		dv = v - before[1]
		dw = w - before[2]
		var moved := pose.origin.distance_to(before[0].origin)
		if body.is_dropped and before[5] and before[6] == game.run.origin_y:
			if not v.is_finite() or not w.is_finite() or dv.length() > 12 or dw.length() > 16 or moved > 0.25:
				_request("velocity or displacement", body)
		elif not body.is_dropped and pose != before[0]:
			pending.append(["control", id, pose])
		# Periodic keyframes for unchanged sleeping/retired bodies.
		if tick % hz and (body.sleeping or body.freeze) and before[3] == body.sleeping \
				and before[4] == body.freeze and before[5] == body.is_dropped and pose == before[0] and v == before[1] and w == before[2]:
			return
	previous[id] = [pose, v, w, body.sleeping, body.freeze, body.is_dropped, game.run.origin_y]
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	var contacts := []
	if state and body.is_dropped:
		for i in state.get_contact_count():
			var point := state.get_contact_local_position(i)
			var other := state.get_contact_collider_position(i)
			var normal := state.get_contact_local_normal(i)
			if absf((point - other).dot(normal)) > 0.08:
				_request("contact depth", body)
			contacts.append([state.get_contact_collider_id(i), state.get_contact_local_shape(i),
				state.get_contact_collider_shape(i), point, other, normal, state.get_contact_impulse(i)])
	rows.append([id, pose, v, w, dv, dw, body.freeze, body.sleeping, body.is_dropped,
		body.credited, body.foundation, body.continuous_cd, body.mass, body.center_of_mass,
		state.inverse_inertia if state else null, contacts])


func _physics_process(delta: float) -> void:
	if get_tree().paused or captures >= MAX_CAPTURES:
		return
	tick += 1
	elapsed += delta
	var rows := []
	for body in game.stackable_objects:
		_sample(body, rows)
	if previous.size() > game.stackable_objects.size():
		for id in previous.keys():
			if not is_instance_id_valid(id):
				previous.erase(id)
	var packet := var_to_bytes({"tick": tick, "engine_tick": Engine.get_physics_frames(),
		"seconds": elapsed, "delta": delta, "count": game.run.count, "origin_y": game.run.origin_y,
		"ground": game.get_node("Ground").global_transform, "events": pending, "bodies": rows})
	pending.clear()
	while used and (used == ring.size() or size_bytes + packet.size() > MAX_BYTES):
		size_bytes -= ring[head].size()
		ring[head] = PackedByteArray()
		head = (head + 1) % ring.size()
		used -= 1
	ring[(head + used) % ring.size()] = packet
	used += 1
	size_bytes += packet.size()
	if not trigger.is_empty() and tick - trigger.tick >= hz * 5:
		_flush()


func _exit_tree() -> void:
	if not trigger.is_empty():
		_flush()


func _flush() -> void:
	if trigger.is_empty():
		return
	captures += 1
	var folder := ProjectSettings.globalize_path(FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("%s-%d.bin" % [header.run, captures])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		header.trigger = trigger
		header.trailing_events = pending
		header.frames = used
		file.store_var(header)
		for i in used:
			var packet := ring[(head + i) % ring.size()]
			file.store_32(packet.size())
			file.store_buffer(packet)
		file.close()
		print("Physics capture: ", path, " ", trigger)
	else:
		push_warning("Cannot write physics capture: " + path)
	trigger = {}
