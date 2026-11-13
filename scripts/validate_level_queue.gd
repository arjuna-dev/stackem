extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var order = [
		"native:Torus",
		"native:Cube",
		"native:Hemisphere",
	]
	game.start_local_game("campaign", 600, 2, order)
	await process_frame
	_assert(game.piece_queue == order, "Configured level queue was not installed")
	_assert(game.current_asset == order[0], "First ordered piece was not active")
	_assert(
		game.get_node("GameHUD/PieceName").text == "Torus",
		"Ordered active piece name is wrong"
	)
	print("[level queue validate] selected order controls gameplay queue")
	game.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
