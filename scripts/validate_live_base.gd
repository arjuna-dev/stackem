extends SceneTree

# With auxiliary sphere contacts the eleventh centered drop launched
# the foundation off the board. Keep every body dynamic in this test.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for version in [1, 2]:
		if not await check_foundation(version):
			quit(1)
			return
	quit()


func check_foundation(version: int) -> bool:
	var board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.rng.seed = 1337
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	# Register the new kinematic body before positioning it, including when
	# the previous board was freed between physics ticks.
	await physics_frame
	for index in 15:
		var piece = board.current_stackable
		var axis: Vector3 = board.Faces.preferred_axis(piece)
		var orientation := Basis(Quaternion(axis, Vector3.UP))
		var y: float = board.get_tower_height_cm() / 100.0 - piece.bottom_offset(orientation) + 1.8
		piece.global_transform = Transform3D(orientation, Vector3.UP * y)
		piece.sync_manual_transform()
		await physics_frame
		board._request_drop()
		for tick in 360:
			await physics_frame
			var base = board.stackable_objects[0]
			if board.game_over or base.freeze or Vector2(base.position.x, base.position.z).length() > 0.1:
				push_error("Foundation displaced at drop %d: %s" % [index + 1, base.position])
				return false
		if board.run.count != index + 1:
			push_error("Drop did not land")
			return false
	print("V%d: 15 centered drops with a stable dynamic foundation" % version)
	board.queue_free()
	await process_frame
	return true
