extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var order = [
		"native:Octagonal prism",
		"native:Cube",
		"native:Rectangular slab",
	]
	game.start_local_game("campaign", 600, 2, order)
	await process_frame
	_assert(game.piece_queue == order, "Configured level queue was not installed")
	_assert(game.current_stackable == null, "A terrain level must start without an active piece")
	_assert(game.terrain.waiting.size() == order.size(), "Terrain piece count")
	var chosen = game.terrain.waiting.keys()[2]
	game.terrain.pick(game.camera.unproject_position(chosen.position))
	_assert(game.current_stackable == chosen and game.current_asset == order[2], "Terrain click failed")
	_assert(game.get_node("GameHUD/PieceName").text == "Rectangular slab", "Selected shape name")
	print("Terrain selection passed")
	game.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
