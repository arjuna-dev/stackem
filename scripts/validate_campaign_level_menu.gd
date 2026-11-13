extends SceneTree

const Levels = preload("res://game_levels.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu = load("res://frontend/menu/game_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame

	menu.show_campaign_levels(0)
	await process_frame
	var buttons = menu.level_list.get_children()
	_assert(buttons.size() == 5, "All five local levels must be listed")
	for button in buttons:
		_assert(not button.disabled, "Dev mode must unlock every level")

	var launch = {"index": -1, "pieces": []}
	menu.campaign_level_requested.connect(
		func(index: int, pieces: Array):
			launch.index = index
			launch.pieces = pieces
	)
	menu._select_level(1)
	_assert(menu.order_content.visible, "Selectable level did not open order editor")
	var original_first = menu.selected_piece_order[0]
	menu._move_piece(0, 1)
	_assert(
		menu.selected_piece_order[1] == original_first,
		"Piece order did not move down"
	)
	menu._play_selected_level()
	_assert(launch.index == 1, "Wrong ordered level launched")
	_assert(launch.pieces == menu.selected_piece_order, "Reordered queue was not emitted")

	menu._select_level(4)
	_assert(launch.index == 4, "507-piece sandbox did not launch")
	_assert(launch.pieces.size() == 507, "Sandbox must contain all 507 native pieces")

	_assert(Levels.DEV_MODE, "Development unlock mode must be active")
	print("[campaign menu validate] dev unlocks, ordering, and 507 sandbox passed")
	menu.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
