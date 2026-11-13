extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_local_game(
		"free_stack_25d",
		0,
		0,
		["native:Cube", "native:Triangular prism"],
		""
	)
	await process_frame
	await process_frame

	_assert(game.mode_25d_enabled, "2.5D mode flag was not enabled")
	_assert(game.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "2.5D camera must be orthographic")
	_assert(game.camera.fixed_25d_mode, "2.5D camera must be fixed")
	_assert(game.get_node_or_null("Mode25DBarriers") != null, "2.5D barriers were not created")
	_assert(game.current_stackable.axis_lock_linear_z, "Active 2.5D piece must lock depth translation")
	_assert(game.current_stackable.axis_lock_angular_x, "Active 2.5D piece must lock tilt around X")
	_assert(game.current_stackable.axis_lock_angular_y, "Active 2.5D piece must lock tilt around Y")
	_assert(not game.current_stackable.axis_lock_angular_z, "Active 2.5D piece must allow in-plane rotation")

	var attempted = game.current_stackable.global_transform
	attempted.origin.z = 4.0
	attempted.basis = Basis(Vector3.RIGHT, 0.7) * Basis(Vector3.BACK, 0.4)
	game.current_stackable.apply_manual_transform(attempted)
	await process_frame
	_assert(
		is_equal_approx(game.current_stackable.global_position.z, 0.0),
		"2.5D piece escaped the gameplay depth plane"
	)
	var euler = game.current_stackable.global_basis.get_euler()
	_assert(absf(euler.x) < 0.001, "2.5D piece retained X tilt")
	_assert(absf(euler.y) < 0.001, "2.5D piece retained Y tilt")
	game.camera.set_25d_mode(false)
	_assert(
		game.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,
		"Leaving 2.5D mode must restore perspective projection"
	)

	print("[2.5D validate] camera, barriers, translation lock, and rotation lock passed")
	game.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
