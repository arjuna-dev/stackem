extends SceneTree

const Board = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")
var failed := false


class MemoryArena extends "res://frontend/multiplayer/arena.gd":
	func _ready() -> void:
		set_process_unhandled_input(false)

	func record_result(scope: String, _count: int, height: int, _details: Dictionary = {}) -> void:
		config.set_value(scope, "last_height_cm", height)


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
	board.run.auto_lock = version == 1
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
	var name_label: Label = board.get_node("GameHUD/InfinitePieceName")
	check(name_label.visible and name_label.text == "Cube", "Initial catalog name")
	check(not name_label.get_rect().intersects(board.controls_label.get_rect()), "Shape overlaps controls")
	await contact(board, Vector3(0, 2, 0))
	check(board.run.count == 1 and board.best_height > 0 and not board.game_over, "Foundation contact")
	check(name_label.visible and name_label.text == board.current_asset.trim_prefix("native:"), "Next catalog name")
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
	board.run.auto_lock = version == 1
	check(Save.consume(board,path) and not Save.consume(board,path), "Single use restore")
	name_label = board.get_node("GameHUD/InfinitePieceName")
	check(name_label.visible and name_label.text == data.next_piece.trim_prefix("native:"), "Restored catalog name")
	check(board.best_height >= peak and board.run.count == 2 and board.stackable_objects[1].linear_velocity.is_equal_approx(saved), "Moving state and peak")
	# Deliberate recovery below the original landing height using the held body.
	held = board.current_stackable
	dropped = board.stackable_objects[1]
	# The random successor can be taller than the entire original tower.
	# Use a known flat catcher so this test exercises recovery, not a
	# deliberate intersection with the ground.
	var catcher := {"shape":"Rectangular slab", "scale":Vector3.ONE,
		"size":1.0, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	held.set_downloaded_model(board.Draw.Parts.build(catcher))
	held.set_piece_identity(catcher.shape)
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
	check(not board.get_node("GameHUD/InfinitePieceName").visible, "Released piece name still visible")
	check(Save.write(board,path), "Pending save")
	board.queue_free()
	await process_frame
	board = Board.instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.auto_lock = version == 1
	check(Save.consume(board,path) and board.current_stackable.is_dropped and board.dropped_count == 2, "Pending restore")
	check(not board.get_node("GameHUD/InfinitePieceName").visible, "Pending restore showed a held name")
	pose(board.current_stackable,Basis.IDENTITY,Vector3(31,40,0))
	await frames(4)
	check(board.game_over and board.best_height > 0, "Boundary loss")
	board.queue_free()
	await process_frame
	print("Infinite V",version," live contact, moving saves, catch, loss and peak checks complete")


func unreported_support() -> void:
	var board = start(1)
	await contact(board, Vector3(0, 2, 0))
	var foundation = board.stackable_objects.front()
	var original: Transform3D = foundation.global_transform
	foundation.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	foundation.freeze = true
	foundation.max_contacts_reported = 0
	assert(foundation.global_transform.is_equal_approx(original), "Freezing the support changed its pose")
	var piece = board.current_stackable
	# Simulate a body whose contact monitor cannot report its support.
	piece.max_contacts_reported = 0
	pose(piece, Basis.IDENTITY, Vector3(0, 5, 0))
	board._request_drop()
	await frames(360)
	check(not board.game_over and board.run.count == 2 and board.current_stackable != piece,
		"Unreported physical support stalled the next piece")
	board.queue_free()
	await process_frame


func stalled_release() -> void:
	var board = start(1)
	await contact(board, Vector3(0, 2, 0))
	var piece = board.current_stackable
	pose(piece, Basis.IDENTITY, Vector3(10, 8, 0))
	board._request_drop()
	# Emulate a body that stops moving in midair without becoming supported.
	for i in 720:
		await physics_frame
		if board.game_over:
			break
		piece.linear_velocity = Vector3.ZERO
		piece.angular_velocity = Vector3.ZERO
		pose(piece, Basis.IDENTITY, Vector3(10, 8, 0))
	check(board.game_over and board.run.count == 1, "Stalled uncredited release never resolved")
	board.queue_free()
	await process_frame


func ground_identity(version: int) -> void:
	var board = start(version)
	await contact(board, Vector3(0, 2, 0))
	if version == 1:
		board.stackable_objects.front().freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		board.stackable_objects.front().freeze = true
		var upper = board.current_stackable
		await contact(board, Vector3(0, 4.5, 0))
		check(not board.game_over and board.run.count == 2, "Locked support caused a ground loss")
		upper.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		upper.freeze = true
	var count: int = board.run.count
	# A second static collider with the legacy tag is still not the board floor.
	var decoy := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 1, 4)
	shape.shape = box
	decoy.add_child(shape)
	decoy.add_to_group("stackem_ground")
	board.add_child(decoy)
	decoy.position = Vector3(8, 4, 0)
	var falling = board.current_stackable
	pose(falling, Basis.IDENTITY, Vector3(8, 8, 0))
	board._request_drop()
	await frames(120)
	check(falling.get_colliding_bodies().has(decoy), "Static test collider was not contacted")
	check(not board.game_over and board.run.count == count, "Static collider caused a ground loss or credit")
	var losses: Array[String] = []
	board.tower_lost.connect(func(reason: String): losses.append(reason))
	decoy.queue_free()
	pose(falling, Basis.IDENTITY, Vector3(8, 8, 0))
	falling.sleeping = false
	await frames(220)
	check(losses == ["A piece touched the platform."] and board.run.count == count, "Floor loss missing, repeated, or credited")
	board.queue_free()
	await process_frame


func gestures(version: int) -> void:
	var board = start(version)
	var camera = board.camera
	var event := InputEventPanGesture.new()
	event.delta = Vector2(2, 3)
	var initial_pitch: float = camera.pitch
	camera._unhandled_input(event)
	check(is_equal_approx(camera.current_yaw, 1.2) and is_equal_approx(camera.pitch - initial_pitch, 1.8), "Trackpad orbit gain")
	event.shift_pressed = true
	var expected: Vector3 = (camera.global_basis.x * 2 - camera.global_basis.y * 3) * 0.036 * camera.size
	camera._unhandled_input(event)
	check(camera.focus_offset.is_equal_approx(expected), "Trackpad pan gain")
	board.queue_free()
	await process_frame


func key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	root.push_input(event)
	if not echo:
		var release := InputEventKey.new()
		release.keycode = code
		root.push_input(release)


func controls(version: int, auto_lock: bool) -> void:
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = MemoryArena.new()
	var audio = app.get_node("AudioManager")
	audio.lobby_music_path = ""
	audio.gameplay_music_path = ""
	root.add_child(app)
	preload("res://scripts/player_settings.gd").values.auto_lock = auto_lock
	audio.fallback_sfx.clear()
	app.infinite_menu.variant = version
	app._start_local_game()
	await process_frame
	await process_frame
	var board = app.get_node("Main")
	while not board.can_process():
		await process_frame
	key(KEY_P)
	check(paused and app.infinite_menu.visible,"P pause")
	key(KEY_P,true)
	check(paused,"P echo")
	app.infinite_menu.request_restart(board)
	check(app.infinite_menu.restart_dialog,"Restart from pause")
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
	board = app.get_node("Main")
	while not board.can_process():
		await process_frame
	var name_label: Label = board.get_node("GameHUD/InfinitePieceName")
	check(name_label.visible and name_label.text == board.current_asset.trim_prefix("native:"), "Restart catalog name")
	var score_scope: String = preload("res://game_modes.gd").board_scope("high_rise" if version == 1 else "stack_forge")
	if auto_lock:
		score_scope += "_auto"
	check(app.arena.config.get_value(score_scope,"last_height_cm")==6800,"Restart peak")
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
	board.placement_checks_enabled = false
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


func diagnostics(version: int) -> void:
	var board = Board.instantiate()
	root.add_child(board)
	board.run.variant = version
	board.run.auto_lock = version == 1
	board.run.rng.seed = 1337
	board.start_local_game("infinite")
	check(board.has_method("_piece_details"), "Missing piece detail logs")
	check(board.has_method("_check_spawn_health"), "Missing missing-piece recovery")
	if board.has_method("_piece_details") and board.has_method("_check_spawn_health"):
		var details: Dictionary = board._piece_details(board.current_stackable)
		check(details.get("shape","") == board.current_stackable.piece_name, "Logged shape")
		check(details.has("size") and details.has("dims_m"), "Logged size and dimensions")
		board.run.count = 3
		board.awaiting_spawn = true
		var stale = board.current_stackable
		board.stackable_objects.erase(stale)
		stale.queue_free()
		board.current_stackable = null
		board._check_spawn_health()
		board._check_spawn_health()
		check(not board.awaiting_spawn and is_instance_valid(board.current_stackable), "Missing piece recovery")
		check(board.current_stackable.asset_loaded and not board.current_stackable.is_dropped, "Recovered piece ready")
	board.queue_free()
	await process_frame


func run() -> void:
	await unreported_support()
	await stalled_release()
	var focused := "--focused-loss-hud-camera" in OS.get_cmdline_user_args()
	for version in [1,2]:
		await validate(version)
		await diagnostics(version)
		await ground_identity(version)
		await gestures(version)
		await controls(version, false)
		await controls(version, true)
		if not focused:
			await movement(version)
			await windows(version)
			await score_limits(version)
	print("Live validation finished")
	quit(int(failed))
