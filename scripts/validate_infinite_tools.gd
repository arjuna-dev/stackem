extends SceneTree

const Game = preload("res://main.tscn")


func _initialize():
	run.call_deferred()


func run():
	var game = Game.instantiate()
	root.add_child(game)
	game.run.variant = 2
	game.start_local_game("infinite")
	var current: Dictionary = game.run.current
	var next: Dictionary = game.run.upcoming
	for i in 3:
		game._swap_piece()
	assert(game.swaps_left == 0)
	assert(game.run.current == next and game.run.upcoming == current)
	game._swap_piece()
	assert(game.run.current == next)
	game._update_tools()
	assert(game.undo_button.theme != null and game.swap_button.theme != null)
	assert(game.undo_button.text.contains("UNDO") and game.swap_button.text.contains("SWAP"))
	assert(game.swap_button.disabled)
	assert(game.undo_button.disabled)
	assert(preload("res://scripts/infinite_save.gd").write(game, "user://tools-test.run"))
	var data = preload("res://scripts/infinite_save.gd").read("user://tools-test.run")
	assert(data.swaps_left == 0 and data.undo_left == 3)
	DirAccess.remove_absolute("user://tools-test.run")
	# Swapping away from a large compound piece must remove its collision cells.
	var swap_held = game.current_stackable
	swap_held.set_downloaded_model(game.Draw.Parts.build({"shape":"Helix","scale":Vector3.ONE*2.5,"angle":0.0}))
	swap_held.set_downloaded_model(game.Draw.Parts.build({"shape":"Sphere","scale":Vector3.ONE*0.5,"angle":0.0}))
	assert(swap_held.cached_local_collision_bounds.size.distance_to(Vector3.ONE) < 0.05)
	assert(swap_held.get_children().filter(func(child): return child is CollisionShape3D and not child.disabled).size() == 1)
	# Check contact against a sphere as well as the convex collision cells.
	var sphere_pose := Transform3D(Basis.IDENTITY, Vector3(0, 0.15, 0))
	assert(not swap_held._rotation_contact(sphere_pose).is_empty())
	swap_held.global_transform = sphere_pose
	swap_held.sync_manual_transform()
	game._request_drop()
	assert(not swap_held.is_dropped, "An overlapping held piece was released")

	# A large held Helix must recover if its collision bounds start below the floor.
	game.run.current = {"shape":"Helix", "size":2.522197, "scale":Vector3.ONE*2.522197,
		"angle":0.0, "basis":Basis(Vector3.RIGHT, 1.1), "band":4}
	game.current_asset = "native:Helix"
	game.current_stackable.set_piece_identity("Helix")
	game.current_stackable.set_downloaded_model(game.Draw.Parts.build(game.run.current))
	var held = game.current_stackable
	held.global_transform = Transform3D(game.run.current.basis, Vector3(0,-2,0))
	held.sync_manual_transform()
	for i in 3:
		await physics_frame
	assert(held.get_world_bounds(held.global_transform).position.y >= -game.run.origin_y + 0.01)
	var before: Transform3D = held.global_transform
	held.apply_manual_transform(Transform3D(Basis(Vector3.UP,0.1)*before.basis, before.origin+Vector3.RIGHT*0.2))
	assert(held.global_transform.origin.distance_to(before.origin) > 0.01)
	assert(not held.global_basis.is_equal_approx(before.basis))
	game.queue_free()
	await process_frame
	await overlapping_tower_piece()
	print("Infinite tools passed")
	quit()


func overlapping_tower_piece() -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 2
	board.placement_checks_enabled = false
	board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY}
	board.run.upcoming = {"shape":"Sphere", "size":0.5, "scale":Vector3.ONE*0.5, "angle":0.0, "basis":Basis.IDENTITY}
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	var base = board.current_stackable
	base.global_position = Vector3(0,2,0)
	base.sync_manual_transform()
	board._request_drop()
	for i in 360:
		await physics_frame
		if board.run.count == 1:
			break
	assert(board.run.count == 1)
	assert(board._lock_tower())
	var sphere = board.current_stackable
	var start := Transform3D(Basis.IDENTITY, base.global_position + Vector3.RIGHT*3.0)
	sphere.global_transform = start
	sphere.sync_manual_transform()
	await physics_frame
	for i in 20:
		sphere.apply_manual_transform(Transform3D(Basis.IDENTITY, base.global_position))
		await physics_frame
	assert(sphere.global_position.distance_to(base.global_position) > 1.7)
	sphere.global_position = base.global_position
	sphere.sync_manual_transform()
	board._request_drop()
	assert(not sphere.is_dropped)
	board.queue_free()
	await process_frame
