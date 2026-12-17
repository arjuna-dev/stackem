extends SceneTree

const Board = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func start(version: int):
	var board = Board.instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.rng.seed = 1337
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	return board


func pose(piece, basis: Basis, position: Vector3) -> void:
	piece.global_transform = Transform3D(basis, position)
	piece.sync_manual_transform()


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func contact(board, position: Vector3, tilt := 0.0) -> void:
	var piece = board.current_stackable
	pose(piece, Basis(Vector3.BACK, tilt), position)
	board._request_drop()
	for i in 300:
		await physics_frame
		if board.current_stackable != piece or board.game_over:
			return
	check(false, "Contact did not advance")


func validate(version: int) -> void:
	var board = start(version)
	check(is_equal_approx(board.camera.mouse_orbit_scale, 0.6), "orbit scale")
	await contact(board, Vector3(0, 2, 0))
	check(board.run.count == 1 and board.best_height > 0 and not board.game_over, "Foundation contact")
	var dropped = board.current_stackable
	await contact(board, Vector3(0, 4.5, 0), 0.19)
	check(board.run.count == 2 and not dropped.sleeping, "Spawn waited for rest")
	var peak: int = board.best_height
	var held = board.current_stackable
	await frames(120)
	check(board.current_stackable == held and board.run.count == 2, "Duplicate spawn")
	# A moving body saved alongside the held piece resumes with its velocity.
	dropped.apply_central_impulse(Vector3.RIGHT * dropped.mass * 0.5)
	await frames(2)
	var path := OS.get_temp_dir().path_join("stack-live-%d-%d.run" % [OS.get_process_id(), version])
	check(Save.write(board,path), "Moving save")
	var data := Save.read(path)
	check(not data.is_empty(), "Read save")
	if data.is_empty():
		return
	var saved: Vector3 = data.bodies[-1].linear_velocity
	board.queue_free()
	await process_frame
	board = start(version)
	board.queue_free()
	await process_frame
	board = Board.instantiate()
	root.add_child(board)
	board.run.variant = version
	check(Save.consume(board,path) and not Save.consume(board,path), "Single use restore")
	check(board.best_height >= peak and board.run.count == 2 and board.stackable_objects[1].linear_velocity.is_equal_approx(saved), "Moving state and peak")
	# Deliberate recovery below the original landing height using the held body.
	held = board.current_stackable
	dropped = board.stackable_objects[1]
	pose(held, Basis.IDENTITY, Vector3(6, 1.9, 0))
	pose(dropped, Basis.IDENTITY, Vector3(6, 5.7, 0))
	await frames(180)
	check(not board.game_over and dropped.position.y > 2 and board.current_stackable == held, "Catch or duplicate spawn")
	check(board.best_height == data.best, "Unsupported catch inflated score")
	pose(dropped, Basis.IDENTITY, Vector3(12, 3.5, 12))
	dropped.sleeping = false
	dropped.linear_velocity = Vector3.DOWN * 2.0
	await frames(260)
	check(board.game_over and board.best_height == data.best, "Ground loss or changed peak")
	board.queue_free()
	await process_frame
	board = start(version)
	await contact(board, Vector3(0, 2, 0))
	var pending = board.current_stackable
	pose(pending, Basis.IDENTITY,Vector3(15, 100, 0))
	pending.gravity_scale = 0.0
	board._request_drop()
	pending.linear_velocity.x = 0.01
	await frames(1900)
	check(not board.game_over and board.current_stackable == pending and board.run.count == 1, "Airborne piece or timeout lost")
	check(Save.write(board,path), "Pending save")
	board.queue_free()
	await process_frame
	board = Board.instantiate()
	root.add_child(board)
	board.run.variant = version
	check(Save.consume(board,path) and board.current_stackable.is_dropped and board.dropped_count == 2, "Pending restore")
	pose(board.current_stackable,Basis.IDENTITY,Vector3(31,40,0))
	await frames(4)
	check(board.game_over and board.best_height > 0, "Boundary loss")
	board.queue_free()
	await process_frame
	print("Infinite V",version," live contact, moving saves, catch, loss and peak checks complete")


func key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	root.push_input(event)


func controls(version: int) -> void:
	var app = load("res://app.tscn").instantiate()
	root.add_child(app)
	app.infinite_menu.variant = version
	app._start_local_game()
	await process_frame
	await process_frame
	var board = app.get_node("Main")
	key(KEY_P)
	check(paused and app.infinite_menu.visible,"P pause")
	key(KEY_P,true)
	check(paused,"P echo")
	key(KEY_ENTER)
	check(app.infinite_menu.restart_dialog,"Enter from pause")
	key(KEY_ENTER,true)
	check(app.get_node("Main")==board,"Enter echo")
	key(KEY_ESCAPE)
	check(paused and not app.infinite_menu.restart_dialog,"Return to pause")
	key(KEY_P)
	check(not paused,"P resume")
	board.best_height = 6800
	pose(board.current_stackable,Basis.IDENTITY,Vector3(5,15,0))
	board._request_drop()
	await frames(8)
	var fall_pose = board.current_stackable.global_transform
	key(KEY_ENTER)
	for i in 10:
		await process_frame
	check(board.current_stackable.global_transform.is_equal_approx(fall_pose),"Confirmation did not freeze fall")
	key(KEY_ESCAPE)
	check(not paused and board.current_stackable.global_transform.is_equal_approx(fall_pose),"Cancel changed the fall")
	key(KEY_ENTER)
	key(KEY_P)
	check(paused and app.infinite_menu.restart_dialog,"P during confirm")
	key(KEY_ENTER)
	await process_frame
	await process_frame
	check(app.get_node("Main")!=board and not paused,"Confirmed restart")
	check(app.arena.config.get_value("infinite_v%d" % version,"last_height_cm")==6800,"Restart peak")
	board = app.get_node("Main")
	board._fail_local_game("test")
	key(KEY_P)
	check(not paused,"P after loss")
	key(KEY_ENTER)
	await process_frame
	check(app.get_node("Main")!=board and not paused,"Immediate restart on loss")
	app.queue_free()
	await process_frame


func movement(version: int) -> void:
	var board = start(version)
	await contact(board, Vector3(0,2,0))
	var upper = board.current_stackable
	await contact(board, Vector3(0.7,4.6,0))
	await frames(120)
	var held = board.current_stackable
	# A low side placement should not inherit the top piece's height.
	pose(held,Basis.IDENTITY,Vector3(-2, 5, 0))
	for i in 10:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(-2,0,0)))
		await physics_frame
	check(held.position.y<4.8,"Local lower blocked by distant top")
	# Move at its new height into the upper piece. It must move, while
	# the held piece remains near the side of the obstacle.
	pose(held,Basis.IDENTITY,Vector3(upper.position.x-3,upper.position.y,upper.position.z))
	var before: Vector3 = upper.position
	var target: Vector3 = upper.position
	for i in 12:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY,target))
		await physics_frame
	check(upper.position.distance_to(before)>0.04,"Contact did not push dynamic body")
	check(is_equal_approx(held.position.y,target.y) and held.position.distance_to(upper.position)>0.2,"Held piece rose or tunneled")
	board.run.count = 250
	var y: float = held.position.y
	held.apply_manual_transform(Transform3D(Basis.IDENTITY,held.position-Vector3.UP))
	check(is_equal_approx(held.position.y,y),"Master lowering")
	board.queue_free()
	await process_frame


func windows(version: int) -> void:
	var board = start(version)
	var held = board.stackable_objects.pop_back()
	held.queue_free()
	for i in 22:
		board.run.restore_body(board, {"piece":"native:Cube", "transform":Transform3D(Basis.IDENTITY,Vector3(0,1.352+2.702*i,0)),
			"mass":20470.32,"bounce":0.0,"friction":0.45,"rough":false,"linear":1.0,"angular":1.2,"foundation":i==0})
	board.run.count=22
	board.dropped_count=22
	board.current_stackable=board.create_stackable_object()
	board._connect_current_stackable()
	board._prepare_current_asset()
	var lower = board.stackable_objects[0]
	var supported := {}
	for piece in board.stackable_objects:
		supported[piece] = true
	lower.sleeping=false
	board.run.compact_live(board, supported)
	check(board.anchored_count==0,"Moving older piece locked")
	for piece in board.stackable_objects:
		piece.sleeping=true
	board.run.compact_live(board, supported)
	check(board.anchored_count==(4 if version==1 else 0),"Wrong active window")
	check(lower.freeze==(version==1),"Wrong base physics")
	board.queue_free()
	await process_frame


func score_limits(version: int) -> void:
	var board = start(version)
	board.run.count=4
	board._confirm_solo_height(133600)
	board._confirm_solo_height(133800)
	check(not board.get_node("GameHUD/Elite").visible,"Skipped height triggered ELITE")
	board.best_height=0
	board._confirm_solo_height(133700)
	check(board.get_node("GameHUD/Elite").visible,"Exact ELITE")
	board.run.count+=1
	board._confirm_solo_height(130000)
	check(not board.get_node("GameHUD/Elite").visible and board.best_height==133700,"ELITE duration or peak")
	board._confirm_solo_height(999899)
	check(not board.game_over,"Early cap")
	board._confirm_solo_height(999901)
	check(board.game_over and board.stats_label.text=="HEIGHT  9999.01 m","Cap or score display")
	board.queue_free()
	await process_frame


func run() -> void:
	for version in [1,2]:
		await validate(version)
		await movement(version)
		await controls(version)
		await windows(version)
		await score_limits(version)
	print("Live validation finished")
	quit(int(failed))
