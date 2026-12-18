extends SceneTree

const Levels = preload("res://game_levels.gd")
const Game = preload("res://main.tscn")
var failed := false


func _initialize():
	run.call_deferred()


func check(condition, message):
	if not condition:
		failed = true
		push_error(message)


func key(code, echo := false):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	root.push_input(event)


func frames(ticks):
	for tick in ticks:
		await physics_frame


func navigation():
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.campaign_save_path = OS.get_temp_dir().path_join("campaign-%d.cfg" % OS.get_process_id())
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app.audio_manager.fallback_sfx.clear()
	app._enter_game("")
	app.menu.show_campaign_levels()
	await frames(3)
	check(app.menu.level_list.get_child_count() == 12, "Level list")
	app.menu.level_list.get_child(9).pressed.emit()
	await frames(4)
	var board = app.get_node("Main")
	key(KEY_P)
	check(paused, "Pause")
	key(KEY_P)
	key(KEY_ENTER)
	key(KEY_ENTER,true)
	check(paused and app.get_node("Main")==board,"Repeat restart")
	key(KEY_ESCAPE)
	check(not paused,"Cancel")
	key(KEY_ENTER)
	key(KEY_ENTER)
	await frames(4)
	check(app.get_node("Main")!=board and not paused,"Restart")
	board = app.get_node("Main")
	board._request_drop()
	await frames(400)
	check(board.game_over and not board.campaign_completed and app.completed_campaign_levels.is_empty(),"Top defeat")
	key(KEY_ENTER)
	await frames(4)
	board = app.get_node("Main")
	check(not paused and board.current_stackable != null,"Restart after loss")
	Input.action_press("move_left")
	await frames(40)
	Input.action_release("move_left")
	Input.action_press("move_back")
	await frames(20)
	Input.action_release("move_back")
	board._request_drop()
	await frames(400)
	check(board.campaign_completed and paused,"Victory")
	check(app.completed_campaign_levels.keys()==["drop_square"],"Individual records")
	app.completed_campaign_levels = {}
	app._load_campaign_progress()
	check(app.completed_campaign_levels.keys()==["drop_square"],"Reload")
	var panel = board.get_node("GameHUD/ResultPanel/Content")
	panel.get_child(3).pressed.emit()
	await frames(4)
	board = app.get_node("Main")
	check(board.campaign_level_number==11 and not paused,"Next")
	board.terrain.finish(true,"UI fixture")
	board.get_node("GameHUD/ResultPanel/Content/Restart").pressed.emit()
	await frames(5)
	board = app.get_node("Main")
	check(not paused and board.campaign_level_number==11 and not board.game_over,"Replay")
	board.terrain.finish(false,"UI fixture")
	board.get_node("GameHUD/ResultPanel/Content/Menu").pressed.emit()
	await frames(4)
	check(not app.has_node("Main") and not paused and app.menu.level_content.visible,"Level Select")
	check(Levels.unlocked(0,{},false) and not Levels.unlocked(1,{},false),"Public start")
	check(Levels.unlocked(1,{"classic_contact":true},false) and not Levels.unlocked(2,{"classic_balance":true},false),"Sequential unlocks")
	DirAccess.remove_absolute(app.campaign_save_path)
	app.queue_free()
	await process_frame


func move_to_authored_start(board):
	var piece = board.current_stackable
	var pose: Transform3D = piece.global_transform
	pose.origin.x = board.terrain.level.offset.x
	pose.origin.z = board.terrain.level.offset.y
	for tick in 84:
		piece.apply_manual_transform(pose)
		await physics_frame


func failures():
	for index in [0,3,6]:
		var board = Game.instantiate()
		board.mouse_controls = true
		root.add_child(board)
		var data = Levels.level(index)
		board.start_local_game("campaign",0,index+1,["native:Cube","native:Rectangular slab"],data.name)
		await frames(4)
		var scene = board.terrain
		var base = scene.waiting.keys()[0]
		scene.select(base)
		while scene.lifting:
			await physics_frame
		await move_to_authored_start(board)
		check(base.transform_gizmo.visible,"Gizmo missing")
		board._request_drop()
		for tick in 240:
			await physics_frame
			if not scene.busy:
				break
		check(not base.freeze and not base.sleeping and not scene.busy,"Contact gate")
		scene.select(base)
		check(not board.current_stackable,"Reselected")
		scene.select(scene.waiting.keys()[0])
		while scene.lifting:
			await physics_frame
		await move_to_authored_start(board)
		if index == 0:
			Input.action_press("move_left")
			await frames(70)
			Input.action_release("move_left")
		if index == 6:
			scene.level.balls[0].at = Vector3(3.5,6,0)
		board._request_drop()
		await frames(300)
		if scene.action:
			check(not board.game_over and not scene.action.disabled and scene.balls.is_empty(),"Premature test")
			if index == 3:
				scene.level.min_cm = scene.height_cm
				scene.level.max_cm = scene.height_cm
				check(scene._in_range(),"Inclusive range")
				scene.level.max_cm -= 1
			scene.commit()
			await frames(400)
		check(board.game_over and not board.campaign_completed,"Expected defeat for %d"%index)
		paused = false
		board.queue_free()
		await process_frame


func precision_contacts():
	# Isolate a wall brush below the lip, where a floor hit is impossible.
	var board = Game.instantiate()
	root.add_child(board)
	var data = Levels.level(9)
	board.start_local_game("campaign",0,10,data.pieces,data.name)
	await frames(3)
	var piece = board.current_stackable
	var opening = board.terrain.opening
	var pose = piece.global_transform
	pose.origin.y -= 8
	piece.apply_manual_transform(pose)
	check(piece.position.y > 9,"Gizmo lowering")
	piece.position = Vector3(0.4,-1.4,0)
	piece.sync_manual_transform()
	board._request_drop()
	piece.linear_velocity = Vector3(3,-1,0)
	var brushed := false
	for tick in 240:
		await physics_frame
		brushed = brushed or piece.get_colliding_bodies().has(opening.walls)
		if board.game_over:
			break
	check(brushed and board.campaign_completed,"Interior wall blocked passage")
	paused = false
	board.queue_free()
	await process_frame


func interaction():
	var board = Game.instantiate()
	root.add_child(board)
	var data = Levels.level(0)
	board.start_local_game("campaign",0,1,data.pieces,data.name)
	await frames(3)
	var scene = board.terrain
	var cube = scene.waiting.keys()[0]
	scene.select(cube)
	while scene.lifting:
		await physics_frame
	await move_to_authored_start(board)
	board._request_drop()
	await frames(400)
	check(cube.sleeping and not cube.freeze,"Natural sleep")
	var start = cube.position
	scene.select(scene.waiting.keys()[0])
	while scene.lifting:
		await physics_frame
	var held = board.current_stackable
	for tick in 90:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(-3.5,held.position.y,0)))
		await physics_frame
	for tick in 60:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(-3.5,2,0)))
		await physics_frame
	for tick in 12:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(0,2,0)))
		await physics_frame
	check(not cube.sleeping and cube.position.distance_to(start)>0.03,"Held piece did not wake and move cube")
	paused = false
	board.queue_free()
	await process_frame


func material_trial(base_material: PhysicsMaterial, body_material: PhysicsMaterial, sphere := false) -> float:
	var surface := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50,1,50)
	floor_shape.shape = floor_box
	surface.add_child(floor_shape)
	surface.position = Vector3(0,-0.5,0)
	surface.physics_material_override = base_material
	root.add_child(surface)
	var body := RigidBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = SphereShape3D.new() if sphere else BoxShape3D.new()
	body.add_child(collision)
	body.position = Vector3(0,4 if sphere else 0.51,0)
	body.physics_material_override = body_material
	root.add_child(body)
	var result := 0.0
	if sphere:
		for tick in 100:
			await physics_frame
			result = maxf(result, body.linear_velocity.y)
	else:
		await frames(12)
		body.linear_velocity.x = 5.0
		await frames(30)
		result = body.position.x
	surface.queue_free()
	body.queue_free()
	await process_frame
	return result


func materials():
	var normal := PhysicsMaterial.new()
	normal.friction = 0.45
	var catch_piece := PhysicsMaterial.new()
	catch_piece.friction = Levels.level(6).piece_friction
	var pad := PhysicsMaterial.new()
	pad.rough = true
	pad.friction = Levels.level(6).pad_friction
	var reference = await material_trial(normal, normal)
	var pair = await material_trial(catch_piece, catch_piece)
	var on_pad = await material_trial(pad, catch_piece)
	check(reference > pair and pair > on_pad, "Sliding resistance")
	var previous := 0.0
	var rebound := []
	for index in [6,7,8]:
		var ball := PhysicsMaterial.new()
		ball.bounce = Levels.level(index).balls[0].bounce
		var speed = await material_trial(catch_piece, ball, true)
		check(speed > previous, "Increasing rebound")
		rebound.append(speed)
		previous = speed
	print("Sliding over 30 ticks ", [reference, pair, on_pad], " · Rebound m/s ", rebound)


func run():
	await materials()
	await precision_contacts()
	await interaction()
	await navigation()
	await failures()
	print("Campaign navigation and negative cases finished")
	quit(int(failed))
