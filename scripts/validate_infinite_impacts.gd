extends SceneTree

# Regression for launches seen with distributed contacts on the lower tower
# and the stale kinematic target at V1's first retirement.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for version in [1, 2]:
		for rapid in [false, true]:
			if not await stack(version, rapid):
				quit(1)
				return
	quit()


func stack(version: int, rapid: bool) -> bool:
	var board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.auto_lock = version == 1
	board.run.rng.seed = 1337
	var rng := RandomNumberGenerator.new()
	rng.seed = 1437
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	await physics_frame
	var last := {}
	var total := 14 if rapid else 20
	for i in total:
		var piece = board.current_stackable
		var pose := Basis(Quaternion(board.Faces.preferred_axis(piece), Vector3.UP))
		var gap := 1.8
		var offset := Vector3.ZERO
		if rapid:
			pose = Basis(Vector3.UP, rng.randf_range(-PI, PI)) * pose
			pose = Basis(Vector3.RIGHT, rng.randf_range(-0.026, 0.026)) * pose
			gap = rng.randf_range(0.45, 2.4)
			offset = Vector3(rng.randf_range(-0.13, 0.13), 0, rng.randf_range(-0.13, 0.13))
		var y: float = board.get_tower_height_cm() / 100.0 - piece.bottom_offset(pose) + gap
		piece.global_transform = Transform3D(pose, offset + Vector3.UP * y)
		piece.sync_manual_transform()
		await physics_frame
		await physics_frame
		board._request_drop()
		for tick in 360:
			await physics_frame
			for body in board.stackable_objects:
				if not body.is_dropped:
					continue
				var v: Vector3 = body.linear_velocity
				var pos: Vector3 = body.position + Vector3.UP * board.run.origin_y
				if last.has(body):
					var prior = last[body]
					if not v.is_finite() or v.distance_to(prior[0]) > 12 or pos.distance_to(prior[1]) > 0.2:
						push_error("V%d launch on drop %d tick %d: %s %s" % [version, i + 1, tick, body.piece_name, v])
						return false
				last[body] = [v, pos]
			if board.game_over or (rapid and board.run.count > i and tick > 4):
				break
		if board.game_over or board.run.count != i + 1:
			push_error("V%d lost expected contact on drop %d" % [version, i + 1])
			return false
	if not rapid and board.anchored_count != (2 if version == 1 else 0):
		push_error("Unexpected retirement count: %d" % board.anchored_count)
		return false
	print("V%d seed 1337: %d drops, rapid=%s, retired=%d" % [version, total, rapid, board.anchored_count])
	board.queue_free()
	await process_frame
	await physics_frame
	return true
