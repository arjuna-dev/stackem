extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var failed := false
	for won in [true, false]:
		var board = preload("res://main.tscn").instantiate()
		root.add_child(board)
		var level = preload("res://game_levels.gd").level(0)
		board.start_local_game("campaign", 0, 1, level.pieces, level.name)
		await physics_frame
		var panel = board.get_node("GameHUD/ResultPanel")
		board.terrain.finish(won, "Campaign result test")
		if board.terrain.status.is_visible_in_tree():
			push_error("Campaign objectives can cover the result panel")
			failed = true
		var content = panel.get_node("Content")
		var title := "Level Complete" if won else "Level Failed"
		if not panel.is_visible_in_tree() or not paused or content.get_node("Title").text != title:
			push_error("Missing campaign result: " + title)
			failed = true
		var actions := []
		board.restart_requested.connect(func(): actions.append("restart"))
		board.next_level_requested.connect(func(): actions.append("next"))
		var button = content.get_node("Restart")
		if won:
			button = null
			for child in content.get_children():
				if child is Button and child.text == "Next Level":
					button = child
		if button and button.is_visible_in_tree() and button.can_process() and not button.disabled:
			button.pressed.emit()
		if actions != ["next" if won else "restart"]:
			push_error("Missing campaign action: " + title)
			failed = true
		paused = false
		board.free()
	if not failed:
		print("Campaign results passed")
	quit(int(failed))
