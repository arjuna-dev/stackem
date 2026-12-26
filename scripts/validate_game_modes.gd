extends SceneTree

const GameModes = preload("res://game_modes.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(GameModes.is_25d_mode(GameModes.FREE_STACK_25D), "2.5D mode id is not recognized")
	_assert(not GameModes.is_25d_mode(GameModes.FREE_STACK), "Free stack must not be treated as 2.5D")
	var mode_25d = GameModes.local_mode(GameModes.FREE_STACK_25D)
	_assert(mode_25d.id == GameModes.FREE_STACK_25D, "2.5D local mode metadata is missing")
	_assert(
		str(mode_25d.leaderboard_scope) == "local_25d_stack",
		"2.5D leaderboard scope metadata is missing"
	)
	_assert(GameModes.online_mode_ids() == ["coop","pieces","height","survival","coop_high_rise"], "Wrong room modes")
	var menu = load("res://frontend/menu/game_menu.tscn").instantiate()
	root.add_child(menu)
	_assert(menu.main_content.get_node("Infinite/LocalGame").text == "High Rise", "Original mode name")
	_assert(menu.main_content.get_node("Infinite/V2").text == "Stack Forge", "Forge mode name")
	menu.main_content.get_node("Multiplayer").pressed.emit()
	_assert(menu.mode_list.get_child_count() == 5, "Expected five multiplayer choices")
	for i in 5:
		_assert(menu.mode_list.get_child(i).text == GameModes.online_mode_name(i), "Room labels differ")
	menu.queue_free()
	print("Mode selection passed")
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
