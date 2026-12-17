extends SceneTree

const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")
var board
var score := 0
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok, label):
	if not ok:
		failed = true
		push_error(label)


# Mirror the pose round trip from the arena.
func request_local_drop(_index, _asset, transform):
	var packet = JSON.parse_string(JSON.stringify(board._transform_to_dictionary(transform)))
	board.current_stackable.apply_manual_transform(board._dictionary_to_transform(packet))
	board.current_stackable.commit_drop()


func fresh(coop := false, count := 0, height := 0, elite := 0):
	board = Game.instantiate()
	root.add_child(board)
	if coop:
		board.begin_shared([], "native:Cube", true, self, true, count, 0, height, elite)
	else:
		board.start_local_game("infinite",0,0,["native:Cube"],"",true)
		board.stack_settled.connect(func(_count, cm): score = cm)


func confirm(count, cm):
	board.run.count = count
	board._confirm_solo_height(cm)


func hud(text, elite):
	check(board.stats_label.text == "HEIGHT  " + text + " m", "HUD: " + board.stats_label.text)
	check(board.get_node("GameHUD/Elite").visible == elite, "Wrong badge at " + text)


func run() -> void:
	for coop in [false,true]:
		for degrees in [0, 2, 17, 47, 83]:
			fresh(coop)
			await process_frame
			var piece = board.current_stackable
			var pose = piece.global_transform
			pose.basis = Basis(Vector3.UP,0.41) * Basis(Vector3.RIGHT,deg_to_rad(degrees))
			pose.origin.y = 7.0
			piece.apply_manual_transform(pose)
			board._request_drop()
			check(piece.is_dropped and piece.global_basis.is_equal_approx(pose.basis), "Release changed %d°" % degrees)
			await physics_frame
			hud("0.00", false)
			check(not board.piece_name_label.visible and not board.get_node("GameHUD/PhysicsPanel/Controls/FaceSnap").visible, "Hints still visible")
			check(not board.stats_label.get_rect().intersects(board.controls_label.get_rect()), "Score overlaps controls")
			board.queue_free()
			await process_frame
		print("Coop ",coop," unchanged releases at 0, 2, 17, 47, 83 degrees")
	fresh()
	confirm(900, 133600)
	hud("1336.00",false)
	confirm(901, 133800)
	hud("1338.00",false)
	confirm(1337, 133800)
	hud("1338.00",false)
	confirm(9999, 999899)
	check(not board.game_over,"Piece-count cap still applied")
	hud("9998.99",false)
	confirm(10000, 999900)
	check(board.game_over and score == 999900,"Exact completion")
	hud("9999.00",false)
	board.queue_free()
	await process_frame
	fresh()
	confirm(20,133699)
	hud("1336.99",false)
	confirm(21,133700)
	hud("1337.00",true)
	confirm(22,133699)
	hud("1337.00",false)
	confirm(23,133700)
	hud("1337.00",false)
	confirm(24,1000034)
	hud("10000.34",false)
	check(board.game_over and score == 1000034 and "10000.34 m" in board.get_node("GameHUD/ResultPanel/Content/Message").text, "Crossing clipped final score")
	board.queue_free()
	await process_frame
	for data in [[812,133700,812,true],[813,133700,812,false],[814,133800,0,false]]:
		fresh(true,data[0],data[1],data[2])
		hud("%.2f" % (data[1]/100.0),data[3])
		check(not Save.allowed(board),"Coop save enabled")
		board.queue_free()
		await process_frame
	# Exercise rounding from geometry, and a real placement across the cap.
	fresh()
	board.run.origin_y = 9984
	board.get_node("Ground").position.y = -9984
	board.dropped_count = 6000
	var entry = board.run.record(board.current_stackable)
	board.stackable_objects.pop_back()
	board.current_stackable.queue_free()
	for i in 15:
		entry.transform = Transform3D(Basis.IDENTITY,Vector3(0,1.35+(i-10)*2.702,0))
		board.run.restore_body(board, entry)
	board.run.settle(board,6000)
	board.current_stackable = board.create_stackable_object()
	board._connect_current_stackable()
	board._prepare_current_asset()
	board.current_stackable.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3.ZERO))
	board._request_drop()
	for frame in 2000:
		await physics_frame
		if board.game_over:
			break
	check(board.game_over and score >= 999900 and score == board.get_tower_height_cm(),"Physical cap crossing")
	hud("%.2f" % (score/100.0),false)
	if not failed:
		print("Score, ELITE, skip, repeat, exact cap and physical crossing passed at ",score," cm")
	quit(int(failed))
