extends SceneTree

const Game = preload("res://main.tscn")
const Draw = preload("res://scripts/piece_draw.gd")


func _initialize() -> void:
	run.call_deferred()


func recipe(shape: String, size: float) -> Dictionary:
	return {"shape":shape, "size":size, "scale":Vector3.ONE * size,
		"angle":0.0, "basis":Basis.IDENTITY, "band":Draw.band_of({"size":size})}


func run() -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 2
	board.run.rng.seed = 812
	board.run.current = recipe("Cube", 0.2)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	await physics_frame
	var base = board.current_stackable
	base.is_dropped = true
	base.credited = true
	base.freeze = true
	base.set_meta("power_locked", true)
	board.run.count = 1

	# A very large piece above only a tiny support is reduced, not replaced.
	board.run.current = recipe("Cube", 3.0)
	var started := Time.get_ticks_usec()
	board._apply_structure_size_guard()
	var guarded: Dictionary = board.run.current
	assert(guarded.shape == "Cube" and guarded.size < 3.0 and guarded.size > 0.0)
	assert(guarded.basis == Basis.IDENTITY and guarded.angle == 0.0)
	assert(guarded.band == Draw.band_of({"size":guarded.size}, board.run.settings))
	assert(guarded.scale.is_equal_approx(Vector3.ONE * guarded.size))
	# The guard can go below the configured tiny range on a very small base.
	base.scale = Vector3.ONE * 0.05
	board.run.current = recipe("Cube", 3.0)
	board._apply_structure_size_guard()
	assert(board.run.current.size < 0.2 and board.run.current.band == Draw.TINY)
	base.scale = Vector3.ONE

	# A distant, older locked branch contributes, even if recent pieces are tiny.
	var branch = board.create_stackable_object(false)
	branch.set_downloaded_model(Draw.Parts.build(recipe("Cube", 1.0)))
	branch.position = Vector3(5, 0, 0)
	branch.is_dropped = true
	branch.credited = true
	branch.freeze = true
	branch.set_meta("power_locked", true)
	board.stackable_objects.erase(branch)
	board.stackable_objects.push_front(branch)
	for i in 4:
		var small = board.create_stackable_object(false)
		small.set_downloaded_model(Draw.Parts.build(recipe("Cube", 0.2)))
		small.is_dropped = true
		small.credited = true
		small.freeze = true
	board.run.current = recipe("Cube", 3.0)
	board._apply_structure_size_guard()
	assert(is_equal_approx(board.run.current.size, 3.0), "Older locked branch was ignored")
	# Bounding boxes deliberately make the check optimistic about bridging.
	# An uncredited body must not be mistaken for support.
	branch.credited = false
	board.run.current = recipe("Cube", 3.0)
	board._apply_structure_size_guard()
	assert(board.run.current.size < 3.0, "Uncredited body counted as support")
	branch.credited = true
	var original_bodies: Array = board.stackable_objects.duplicate()
	for i in 100:
		board.stackable_objects.append(original_bodies[i % original_bodies.size()])
	var measured := Time.get_ticks_usec()
	for i in 100:
		board.run.current = recipe("Cube", 3.0)
		board._apply_structure_size_guard()
	var average_us := (Time.get_ticks_usec() - measured) / 100.0
	print("Structure guard average us ", average_us, " for ", board.stackable_objects.size(), " bodies")
	board.stackable_objects = original_bodies

	# The draw stays random after a tiny piece, even with an older broad support.
	var saw_very_large := false
	for i in 300:
		board.run.upcoming = recipe("Cube", 0.2)
		board._random_shape()
		if board.run.upcoming.band == Draw.VERY_LARGE:
			saw_very_large = true
			break
	assert(saw_very_large, "A previous tiny piece must not ban very large draws")

	# Exercise the real spawning path: no fixed-slab replacement on a bad probe.
	for body in board.stackable_objects:
		body.collision_layer = 0
	board.run.upcoming = recipe("Cube", 0.8)
	assert(not board._assess_piece(board.run.upcoming).passed, "Fixture must fail the old placement probe")
	board._spawn_next_piece()
	assert(board.current_stackable.piece_name == "Cube", "Random shape was replaced")
	assert(board.run.current.shape == "Cube")
	print("Structure size guard passed; fixture us ", Time.get_ticks_usec() - started)
	board.queue_free()
	await process_frame
	await real_drop()
	print("Structure size guard passed")
	quit()


func real_drop() -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 2
	board.run.rng.seed = 1337
	board.run.current = recipe("Cube", 1.0)
	board.run.upcoming = recipe("Octagonal slab", 0.8)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	await physics_frame
	var base = board.current_stackable
	base.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 5, 0))
	base.sync_manual_transform()
	board._request_drop()
	for i in 600:
		await physics_frame
		if board.run.count == 1 and board.current_stackable != base:
			break
	assert(not board.game_over and board.run.count == 1, "Foundation did not land")
	assert(board.current_stackable.piece_name == "Octagonal slab", "Spawn changed the random shape after a real drop")
	assert(board._lock_tower(), "Could not lock the foundation")
	var slab = board.current_stackable
	board.run.upcoming = recipe("Cube", 0.3)
	slab.global_transform = Transform3D(Basis.IDENTITY,
		Vector3(0, base.get_world_top_y() + 1.0 - slab.bottom_offset(Basis.IDENTITY), 0))
	slab.sync_manual_transform()
	board._request_drop()
	for i in 600:
		await physics_frame
		if board.run.count == 2 and board.current_stackable != slab:
			break
	assert(not board.game_over and board.run.count == 2, "Slab did not land on locked foundation")
	# Build three real small branches on the broad slab. The final large draw
	# must remain large because the older locked support is still available.
	for index in 3:
		var piece = board.current_stackable
		board.run.upcoming = recipe("Cube", 3.0 if index == 2 else 0.3)
		piece.global_transform = Transform3D(Basis.IDENTITY,
			Vector3((index - 1) * 0.85, slab.get_world_top_y() + 1.0 - piece.bottom_offset(Basis.IDENTITY), 0))
		piece.sync_manual_transform()
		board._request_drop()
		for i in 600:
			await physics_frame
			if board.run.count == index + 3 and board.current_stackable != piece:
				break
		assert(not board.game_over and board.run.count == index + 3, "Branch drop failed")
	assert(board.run.current.shape == "Cube" and is_equal_approx(board.run.current.size, 3.0),
		"Broad older foundation did not allow the large draw")
	board.queue_free()
	await process_frame
