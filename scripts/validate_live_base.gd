extends SceneTree

# With auxiliary sphere contacts the eleventh centered drop launched
# the foundation off the board. Keep every body dynamic in this test.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for version in [1, 2]:
		if not await check_foundation(version, "Cube", 15) or not await check_foundation(version, "Round platform", 6):
			quit(1)
			return
		for foundation in ["Spool", "Round platform"]:
			if not await check_foundation(version, foundation, 5, true) or not await check_foundation(version, foundation, 5, true, 0.15):
				quit(1)
				return
	quit()


func check_foundation(version: int, foundation: String, drops: int, mixed := false, offset := 0.0) -> bool:
	var board = preload("res://main.tscn").instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.rng.seed = 1337
	board.run.current = {"shape":foundation, "scale":Vector3.ONE, "size":1.0, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	# Supply a fixed challenge sequence so both variants exercise the same
	# contacts even when High Rise draws from its original shape picker.
	board.run.challenge_pieces = [board.run.current]
	for index in drops:
		var shape := "Cube"
		if mixed and offset == 0.0:
			shape = ["Cube", "Rectangular slab", "Round platform"][index % 3]
		var size := 0.5 if mixed else 1.0
		board.run.challenge_pieces.append({"shape":shape, "scale":Vector3.ONE*size, "size":size, "angle":0.0, "basis":Basis.IDENTITY, "band":2})
	board.start_local_game("infinite", 0, 0, ["native:" + foundation], "", true)
	# Register the new held body before positioning it, including when
	# the previous board was freed between physics ticks.
	await physics_frame
	var model = board.current_stackable.downloaded_model
	if model.get_meta("recipe", {}) != board.run.current or board.current_asset != "native:" + foundation:
		push_error("Foundation did not use the Infinite piece recipe: %s" % foundation)
		return false
	board.placement_checks_enabled = false
	var max_contact_gap := 0.0
	var offset_contacts := 0
	for index in drops:
		var piece = board.current_stackable
		var axis: Vector3 = board.Faces.preferred_axis(piece)
		var orientation := Basis(Quaternion(axis, Vector3.UP))
		var gap := 0.1 if offset != 0.0 and index > 0 else 1.8
		var y: float = board.get_tower_height_cm() / 100.0 - piece.bottom_offset(orientation) + gap
		piece.global_transform = Transform3D(orientation, Vector3(offset if index > 0 else 0.0, y, 0.0))
		piece.sync_manual_transform()
		await physics_frame
		board._request_drop()
		for tick in 360:
			await physics_frame
			var base = board.stackable_objects[0]
			if offset != 0.0 and index > 0:
				var state = PhysicsServer3D.body_get_direct_state(piece.get_rid())
				if state:
					for contact in state.get_contact_count():
						offset_contacts += 1
						max_contact_gap = maxf(max_contact_gap, state.get_contact_local_position(contact).distance_to(state.get_contact_collider_position(contact)))
			if board.game_over or base.freeze or Vector2(base.position.x, base.position.z).length() > (0.1 if foundation == "Cube" else 0.3):
				push_error("Foundation displaced at drop %d: %s" % [index + 1, base.position])
				return false
		if board.run.count != index + 1:
			push_error("Drop did not land")
			return false
	if offset != 0.0 and (offset_contacts == 0 or max_contact_gap > 0.08):
		push_error("Offset contacts missing or too deep: %d contacts, %.4f m" % [offset_contacts, max_contact_gap])
		return false
	if offset != 0.0:
		print("Offset contacts: %d, maximum gap %.4f m" % [offset_contacts, max_contact_gap])
	print("V%d: %d %s %s drops on a stable dynamic %s foundation" % [version, drops, "offset" if offset != 0.0 else "centered", "mixed" if mixed else "cube", foundation])
	board.queue_free()
	await process_frame
	return true
