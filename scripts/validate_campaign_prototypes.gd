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
	check(scene.waiting.size() == (level.pieces.size() if level.selectable else 0), "Inventory")
	for i in level.pieces.size():
		if board.game_over:
			break
		if level.selectable:
			var candidate = scene.waiting.keys()[0]
			scene.pick(board.camera.unproject_position(candidate.position))
			check(board.current_stackable == candidate, "pick %d %d"%[index,i])
			if board.current_stackable != candidate:
				break
		var piece = board.current_stackable
		check(scene.held_name.visible and scene.held_name.text == piece.piece_name, "Catalog label")
		check(board.camera.is_position_in_frustum(piece.position), "Spawn off screen")
		var offset = target(index,i) - level.offset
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
		scene.commit()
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
		for piece in board.stackable_objects:
			check(not piece.is_dropped or not piece.freeze, "Construction locked")
	else:
		check(board.get_node("GameHUD/ResultPanel/Content").get_child_count() == (5 if index==11 else 6), "Next Level visibility")
	paused = false
	board.queue_free()
	await process_frame
	await process_frame


func run():
	for index in Levels.LEVELS.size():
		if OS.get_cmdline_user_args().is_empty() or str(index+1) in OS.get_cmdline_user_args():
			await attempt(index)
	quit(int(failed))
