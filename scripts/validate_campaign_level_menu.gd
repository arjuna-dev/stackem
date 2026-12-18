extends SceneTree

const Levels = preload("res://game_levels.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu = load("res://frontend/menu/game_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame

	menu.show_campaign_levels()
	await process_frame
	var buttons = menu.level_list.get_children()
	_assert(buttons.size() == 12, "All twelve local levels must be listed")
	for button in buttons:
		_assert(not button.disabled, "Dev mode must unlock every level")

	var launch = {"index": -1, "pieces": []}
	menu.campaign_level_requested.connect(
		func(index: int, pieces: Array):
			launch.index = index
			launch.pieces = pieces
	)
	for index in Levels.LEVELS.size():
		menu._select_level(index)
		_assert(launch.index == index, "Wrong level launched")
		_assert(launch.pieces == Levels.level(index).pieces, "Changed level contents")
	print("All terrain levels launch directly")
	menu.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
