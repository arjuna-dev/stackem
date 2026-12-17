extends SceneTree

const Game = preload("res://main.tscn")
const Tiers = preload("res://infinite_pieces.json")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var tested := 0
	for tier in Tiers.data:
		for shape in tier.pieces:
			var board = Game.instantiate()
			root.add_child(board)
			board.start_local_game("infinite",0,0,["native:Cube"],"",true)
			for target in ["Cube", shape, "Rectangular slab"]:
				var piece = board.current_stackable
				var before = board.run.count
				var axis = board.Faces.preferred_axis(piece)
				assert((piece.global_basis * axis).angle_to(Vector3.UP) > deg_to_rad(15))
				piece.apply_manual_transform(Transform3D(Basis(Quaternion(axis, Vector3.UP)), Vector3.ZERO))
				board._request_drop()
				for frame in 600:
					await physics_frame
					if board.run.count > before or board.game_over:
						break
				if board.game_over or board.run.count == before:
					push_error("Failed support test for %s at %s" % [shape, target])
					quit(1)
					return
				if before < 2:
					board.current_asset = "native:" + (shape if before == 0 else "Rectangular slab")
					board.stackable_objects.pop_back().queue_free()
					board.current_stackable = board.create_stackable_object()
					board._connect_current_stackable()
					board._prepare_current_asset()
			board.queue_free()
			await process_frame
			tested += 1
	print(tested," shapes placed on a cube and supporting a slab")
	var game = Game.instantiate()
	root.add_child(game)
	game.start_local_game("infinite")
	assert(game.current_asset in ["native:Cube", "native:Rectangular slab", "native:Hexagonal slab", "native:Octagonal slab"])
	assert(is_equal_approx(game.current_stackable.angular_damp, game.run.ANGULAR))
	assert(game._infinite_difficulty() == 0)
	# A secure base must not protect a misplaced second piece from a loss.
	for x in [0.0, 8.0]:
		var active = game.current_stackable
		active.apply_manual_transform(Transform3D(Basis.IDENTITY, Vector3(x, 1.5, 0)))
		game._request_drop()
		for frame in 480:
			await physics_frame
			if game.game_over or (x == 0 and game.run.count == 1):
				break
	if not game.game_over or game.run.count != 1:
		push_error("A missed second drop must end Infinite")
		quit(1)
		return
	print("Missed second drop ended Infinite")
	game.queue_free()
	await process_frame
	game = Game.instantiate()
	root.add_child(game)
	game.begin_shared([], "native:Cube", true, self, true)
	assert(is_equal_approx(game.current_stackable.angular_damp, game.run.ANGULAR))
	assert(game.current_stackable.global_basis.y.angle_to(Vector3.UP) > deg_to_rad(20))
	game.current_stackable.apply_manual_transform(Transform3D(Basis.IDENTITY, game.current_stackable.position))
	game.current_stackable.commit_drop()
	for frame in 480:
		await physics_frame
	assert(game.current_stackable.has_contacted and not game.game_over)
	var tower = [{"piece":"native:Cube", "pose":game._transform_to_dictionary(game.current_stackable.global_transform)}]
	game.queue_free()
	await process_frame
	game = Game.instantiate()
	root.add_child(game)
	game.begin_shared(tower, "native:Rectangular slab", true, self, true)
	assert(not game.stackable_objects.front().freeze)
	assert(game.current_stackable.global_basis.y.angle_to(Vector3.UP) > deg_to_rad(20))
	game.current_stackable.apply_manual_transform(Transform3D(Basis.IDENTITY, game.current_stackable.position))
	game.current_stackable.commit_drop()
	for frame in 480:
		await physics_frame
	assert(game.current_stackable.has_contacted and not game.game_over)
	print("Infinite Together restored the tower and landed a second piece")
	game.queue_free()
	await process_frame
	game = Game.instantiate()
	root.add_child(game)
	var batch := []
	for index in 20:
		batch.append("native:Rectangular slab")
	game.start_local_game("race", 0, 0, batch)
	game.terrain.refill_enabled = true
	var first = game.terrain.waiting.keys()[0]
	for i in 21:
		# Isolate replenishment from cumulative drift in a tall artificial stack.
		for placed in game.stackable_objects:
			if placed.is_dropped:
				placed.freeze = true
		var piece = game.terrain.waiting.keys()[0]
		game.terrain.select(piece)
		var tr = piece.global_transform
		tr.origin = Vector3.ZERO
		piece.apply_manual_transform(tr)
		game._request_drop()
		for frame in 650:
			await physics_frame
			if not game.terrain.busy or game.game_over:
				break
		if game.game_over or game.terrain.busy or game.terrain.waiting.size() != 20 - (i+1)%20:
			push_error("Ground refill failed on drop %d" % (i+1))
			quit(1)
			return
	assert(game.dropped_count == 21 and first.is_dropped and game.stackable_objects.has(first))
	print("Highest Tower kept the original tower through drop 21")
	quit()
