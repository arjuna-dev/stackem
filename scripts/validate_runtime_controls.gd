extends SceneTree

const CameraScript = preload("res://camera_3d.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pivot = Marker3D.new()
	pivot.name = "Pivot"
	root.add_child(pivot)

	var camera = Camera3D.new()
	camera.set_script(CameraScript)
	camera.target_node_path = NodePath("../Pivot")
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 30.0
	root.add_child(camera)
	camera.make_current()

	var target = load("res://obj_x.tscn").instantiate()
	target.position = Vector3(0, 6, 0)
	root.add_child(target)
	target.mouse_controls = true
	target.set_camera(camera)
	camera.set_focus_target(target)
	var gizmo = target.transform_gizmo
	await process_frame

	var initial_size = camera.size
	var magnify = InputEventMagnifyGesture.new()
	magnify.factor = 1.25
	camera._unhandled_input(magnify)
	_assert(camera.size < initial_size, "Pinch gesture did not zoom in")

	var initial_yaw = camera.target_yaw
	var pan_gesture = InputEventPanGesture.new()
	pan_gesture.delta = Vector2(2, 0)
	camera._unhandled_input(pan_gesture)
	_assert(camera.target_yaw != initial_yaw, "Two-finger gesture did not orbit")

	var axis_endpoint = camera.unproject_position(
		target.global_position
		+ Vector3.RIGHT * gizmo.AXIS_LENGTH * gizmo.scale.x
	)
	var picked_handle = gizmo._pick_handle(axis_endpoint)
	_assert(
		picked_handle == Vector2i(gizmo.HANDLE_TRANSLATE, 0),
		"X translation handle was not ray-picked"
	)

	var initial_position = target.global_position
	gizmo._begin_drag(gizmo.HANDLE_TRANSLATE, 0, axis_endpoint)
	gizmo._update_drag(axis_endpoint + Vector2(120, 0))
	gizmo._end_drag()
	await physics_frame
	await physics_frame
	_assert(
		target.global_position.distance_to(initial_position) > 0.01,
		"Translation handle did not persist the target movement"
	)

	var rotation_start = camera.unproject_position(
		target.global_position + Vector3.RIGHT * gizmo.RING_RADIUS * gizmo.scale.x
	)
	var rotation_end = camera.unproject_position(
		target.global_position + Vector3.BACK * gizmo.RING_RADIUS * gizmo.scale.x
	)
	var initial_basis = target.global_basis
	gizmo._begin_drag(gizmo.HANDLE_ROTATE, 1, rotation_start)
	gizmo._update_drag(rotation_end)
	gizmo._end_drag()
	await physics_frame
	await physics_frame
	_assert(
		not target.global_basis.is_equal_approx(initial_basis),
		"Rotation handle did not persist the target rotation"
	)

	var initial_pitch = camera.pitch
	var vertical_orbit = InputEventPanGesture.new()
	vertical_orbit.delta = Vector2(0, -30)
	for index in range(3):
		camera._unhandled_input(vertical_orbit)
	_assert(
		camera.pitch > 0.0 and not is_equal_approx(camera.pitch, initial_pitch),
		"Camera orbit did not pass above and below the active piece"
	)

	target.global_position = Vector3(4, 9, -3)
	camera._process(0.0)
	_assert(
		camera.focus_position.is_equal_approx(target.global_position),
		"Camera focus did not follow the active piece"
	)

	var next_target = Marker3D.new()
	next_target.position = Vector3(-5, 12, 4)
	root.add_child(next_target)
	camera.size = 12.0
	camera.focus_transition_duration = 0.05
	camera.transition_to_target(next_target)
	await create_timer(0.1).timeout
	_assert(
		camera.focus_target == next_target,
		"Camera transition did not finish on the next piece"
	)
	_assert(
		is_equal_approx(camera.size, camera.default_size),
		"Camera transition did not restore the default zoom"
	)

	print("[controls validate] pinch, orbit, axis translation, and axis rotation passed")
	next_target.queue_free()
	target.queue_free()
	camera.queue_free()
	pivot.queue_free()
	await process_frame
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
