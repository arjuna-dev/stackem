extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.run.rng.seed = 1337
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	await physics_frame
	var piece = board.current_stackable
	var orientation := Basis(Quaternion(board.Faces.preferred_axis(piece), Vector3.UP))
	var y: float = board.get_tower_height_cm() / 100.0 - piece.bottom_offset(orientation) + 1.8
	piece.global_transform = Transform3D(orientation, Vector3.UP * y)
	piece.sync_manual_transform()
	await physics_frame
	board._request_drop()
	await physics_frame
	if piece.linear_velocity.length() > 3.0:
		push_error("Piece gained excessive speed on release: %s" % piece.linear_velocity)
		quit(1)
		return
	board.queue_free()
	await process_frame
	var shared = preload("res://main.tscn").instantiate()
	root.add_child(shared)
	shared.begin_shared([], "native:Cube", true, self)
	if shared.current_stackable.freeze_mode != RigidBody3D.FREEZE_MODE_STATIC:
		push_error("Shared held piece uses a kinematic body with Jolt")
		quit(1)
		return
	print("Release velocity passed")
	quit()
