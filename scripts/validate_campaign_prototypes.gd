extends SceneTree

const Levels = preload("res://game_levels.gd")
const Board = preload("res://main.tscn")
var failed := false

func _initialize():
	run.call_deferred()

func check(ok, message):
	if not ok:
		failed = true
		push_error(message)

func hold(action, ticks):
	Input.action_press(action)
	for i in ticks:
		await physics_frame
	Input.action_release(action)


func target(index, i):
	# Place pairs of beams side by side to branch without adding a full layer.
	var pairs = {2:[7,8], 3:[3,4], 4:[1,2,4,5], 5:[1,2,5,6,8,9]}
	if pairs.has(index) and i in pairs[index]:
		return Vector2(0, -0.5 if pairs[index].find(i) % 2 == 0 else 0.5)
	if index in [6,7,8]:
		return [Vector2.ZERO,Vector2(0,-1.75),Vector2(0,1.75),Vector2(-2.25,0),Vector2(2.25,0),
			Vector2(0,-1.75), Vector2(0,1.75),Vector2.ZERO,Vector2.ZERO][i]
	return Vector2(-1.4,0) if index == 11 else Vector2.ZERO


func attempt(index):
	var board = Board.instantiate()
	root.add_child(board)
	var level = Levels.level(index)
	board.start_local_game("campaign",0,index+1,level.pieces,level.name)
	var scene = board.terrain
	await physics_frame
	await physics_frame
	var heading: Label = scene.status.get_parent().get_child(1)
	check(heading.get_theme_font_size("font_size") == 32 and heading.get_theme_color("font_color").g > 0.8,
		"Objective appearance")
	var hud_rect: Rect2 = scene.status.get_parent().get_rect()
	check(absf(hud_rect.get_center().x - root.get_visible_rect().size.x / 2.0) < 2.0 and hud_rect.position.y > 64, "Objective placement")
	var expected_seconds := 1.0 if level.type == Levels.CATCH else (3.0 if index >= 9 else 0.5)
	check(level.seconds == expected_seconds, "Validation duration")
	check(scene.waiting.size() == (level.pieces.size() if level.selectable else 0), "Inventory")
	for i in level.pieces.size():
		if board.game_over:
			break
		if level.selectable:
			var candidate = scene.waiting.keys()[0]
			var screen: Vector2 = board.camera.unproject_position(candidate.position)
			check(scene.inventory_at(screen) == candidate, "Inventory hover target")
			scene.pick(screen)
			check(scene.lifting and not candidate.input_enabled, "Lift state")
			check(board.current_stackable == candidate, "pick %d %d"%[index,i])
			if board.current_stackable != candidate:
				break
		while scene.lifting:
			await physics_frame
		var piece = board.current_stackable
		check(piece.movement_multiplier(true,true) == 0.25 and piece.movement_multiplier(false,true) == 2.0,
			"Precision and boost priority")
		check(scene.held_name.visible and scene.held_name.text == piece.piece_name, "Catalog label")
		check(board.camera.is_position_in_frustum(piece.position), "Spawn off screen")
		var offset = target(index,i) - Vector2(piece.position.x, piece.position.z)
		await hold("move_right" if offset.x > 0 else "move_left", roundi(abs(offset.x)*20))
		await hold("move_back" if offset.y > 0 else "move_forward", roundi(abs(offset.y)*20))
		if index >= 10:
			await hold("rotate_object_down", 40)
		if piece.piece_name in ["star prism","cross prism"] and index < 9:
			await hold("rotate_object_down",120)
		var y = piece.position.y
		await hold("move_down", 120 if index < 9 else 4)
		if index >= 9:
			check(piece.position.y == y, "Precision lowering")
		await hold("drop_object",1)
		for tick in 700:
			await physics_frame
			if index >= 9 and piece.position.y < 0 and piece.get_world_top_y() > -1.5:
				check(not board.campaign_completed, "Partial passage")
			if board.game_over or not scene.busy:
				break
		if scene.busy or board.game_over:
			break
		for tick in 45:
			await physics_frame
	if scene.action and not board.game_over:
		scene.action.pressed.emit()
		check(scene.balls.size()==level.balls.size(),"ball count")
	if index == 3:
		await physics_frame
		var elapsed = scene.stable_time
		paused = true
		for tick in 20:
			await physics_frame
		check(scene.stable_time == elapsed, "Validation advanced on pause")
		paused = false
	for tick in 1800:
		if board.game_over:
			break
		await physics_frame
	print(index+1," ",level.name," ",board.campaign_completed," released ",board.dropped_count," height ",scene.height_cm," supported ",scene.placed)
	check(board.campaign_completed,level.name)
	if index < 9:
		check(scene.placed == level.pieces.size() and scene.stable_time >= expected_seconds, "Supported validation")
	if index < 9:
		for piece in board.stackable_objects:
			check(not piece.is_dropped or not piece.freeze, "Construction locked")
	else:
		check(board.dropped_count == level.pieces.size(), "Precision drops")
	check_result(board, true, index)
	paused = false
	board.queue_free()
	await process_frame
	await process_frame


func check_result(board, won: bool, index: int):
	var panel = board.get_node("GameHUD/ResultPanel")
	var content = panel.get_node("Content")
	check(board.game_over and panel.is_visible_in_tree() and paused, "Missing result on " + str(index+1))
	check(not board.terrain.status.is_visible_in_tree(), "Objectives overlap the result")
	check(content.get_node("Title").text == ("Level Complete" if won else "Level Failed"), "Result title")
	var next := false
	for child in content.get_children():
		if child is Button and child.text == "Next Level":
			next = child.is_visible_in_tree() and child.can_process() and not child.disabled
	check(next == (won and index+1 < Levels.LEVELS.size()), "Next Level availability")


func missed_drop():
	var board = Board.instantiate()
	root.add_child(board)
	var level = Levels.level(9)
	board.start_local_game("campaign", 0, 10, level.pieces, level.name)
	await physics_frame
	await physics_frame
	await hold("move_right", 100)
	await hold("drop_object", 1)
	for tick in 700:
		if board.game_over:
			break
		await physics_frame
	check(board.dropped_count == 1 and not board.campaign_completed, "Expected missed drop")
	check_result(board, false, 9)
	paused = false
	board.free()


func run():
	for index in Levels.LEVELS.size():
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args() == PackedStringArray(["--playtesting"]) or str(index+1) in OS.get_cmdline_user_args():
			await attempt(index)
	if OS.get_cmdline_user_args().is_empty() or "--playtesting" in OS.get_cmdline_user_args():
		await missed_drop()
		if not failed:
			print("All campaign wins and missed drop passed")
	quit(int(failed))
