extends SceneTree

class TestBody extends RigidBody3D:
	var is_dropped := true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var board = load("res://main.tscn").instantiate()
	root.add_child(board)
	var a := TestBody.new()
	var b := TestBody.new()
	a.mass = 2.0
	b.mass = 3.0
	a.gravity_scale = 0.0
	b.gravity_scale = 0.0
	board.add_child(a)
	board.add_child(b)
	a.global_position = Vector3(0, 20, 0)
	b.global_position = Vector3(0, 22, 0)
	for body in [a, b]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		body.add_child(shape)
	await physics_frame
	board.network_round = true
	board.infinite_together = true
	b.set_meta("glue_pending",true)
	board._on_coop_glue_contact(a,b)
	await physics_frame
	assert(not b.freeze and b.has_meta("glue_targets"), "Shared glue must join the moving bodies")
	assert(not a.freeze and not b.freeze)
	assert(b.get_meta("glue_targets") == [a])
	b.apply_central_impulse(Vector3(5, 0, 0))
	for i in 30:
		await physics_frame
	assert(a.linear_velocity.x > 0.1, "Impulse must transfer to attached piece")
	var center_speed: float = (a.mass * a.linear_velocity.x + b.mass * b.linear_velocity.x) / (a.mass + b.mass)
	assert(absf(center_speed - 1.0) < 0.15, "Center speed must reflect combined mass")
	assert(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()) < 0.08, "Glued bodies must rotate together")
	assert(absf(a.global_position.distance_to(b.global_position) - 2.0) < 0.15, "Glue must preserve the relative position")
	board.queue_free()
	print("Glue physics passed")
	quit()
