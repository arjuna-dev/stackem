extends SceneTree

const Pieces = preload("res://utils/available_objects.gd")
const Levels = preload("res://game_levels.gd")
const Modes = preload("res://game_modes.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for index in Levels.LEVELS.size():
		for shape in Levels.level(index).pieces:
			if not shape.begins_with("native:"):
				push_error("Non geometric campaign piece")
				quit(1)
				return
	for mode in [Modes.FREE_STACK, Modes.FREE_STACK_25D]:
		var game = load("res://main.tscn").instantiate()
		root.add_child(game)
		game.start_local_game(mode)
		for index in 3:
			await physics_frame
			var piece = game.current_stackable
			if game.current_asset != Pieces.OBJECTS[index] or not piece.asset_loaded:
				push_error("Unexpected opening piece in " + mode)
				quit(1)
				return
			game._request_drop()
			await piece.first_contact
			await process_frame
			await process_frame
			var next = game.current_stackable
			var offset = next.position.x - piece.position.x
			var expected = game.SPAWN_OFFSET if index % 2 == 0 else -game.SPAWN_OFFSET
			if not next.input_enabled or absf(offset - expected) > 0.02:
				push_error("Next piece must be ready and offset on contact in " + mode)
				quit(1)
				return
			for frame in 265:
				await physics_frame
			if game.game_over or game.current_stackable == piece or piece.position.y < 1.0:
				push_error("Opening stack failed in %s at %s" % [mode, piece.piece_name])
				quit(1)
				return
		print(mode, " opening tower height in cm: ", game.get_tower_height_cm())
		game.queue_free()
		await process_frame
	var online = load("res://main.tscn").instantiate()
	root.add_child(online)
	online.set_multiplayer_controller(self)
	for index in Pieces.OBJECTS.size():
		online.set_multiplayer_asset(index, index)
		await process_frame
		if online.current_asset != Pieces.OBJECTS[index] or not online.current_stackable.asset_loaded:
			push_error("Online piece mismatch at index %d" % index)
			quit(1)
			return
	online.queue_free()
	await process_frame
	print("Campaign queues, opening stacks and online piece indices passed")
	quit(0)
