extends SceneTree

# Run headless with --fixed-fps 120 --script res://scripts/validate_helix_probe.gd
# Append -- --grid for the full sweep. Match --fixed-fps to --hz=60 for comparison.
const Game = preload("res://main.tscn")
const BASE := Vector3(-0.106319, 2.846249, -0.152892)
var hz := 120
var samples := []
var counts := {}
var credited_losses := 0


func _initialize():
	run.call_deferred()


func recipe(shape: String, size: float) -> Dictionary:
	return {"shape":shape, "size":size, "scale":Vector3.ONE*size, "angle":0.0, "basis":Basis.IDENTITY}


func drop(piece, orientation: Basis, pos: Vector3):
	piece.global_transform = Transform3D(orientation, pos)
	piece.sync_manual_transform()
	piece.commit_drop()


func trial(base_rotation: Basis, rotation: Basis, offset: Vector3, control := ""):
	var board = Game.instantiate()
	root.add_child(board)
	board.placement_checks_enabled = false
	board.run.variant = 2
	board.run.rng.seed = 1337
	board.run.current = recipe("gyrobifastigium", 1.073393)
	board.run.upcoming = recipe("Helix", 2.075261)
	if control == "stable":
		board.run.current = recipe("Cube", 1.0)
		board.run.upcoming = recipe("Cube", 0.5)
	board.start_local_game("infinite", 0, 0, ["native:" + board.run.current.shape], "", true)
	Engine.physics_ticks_per_second = hz
	var base = board.current_stackable
	drop(base, base_rotation, BASE)
	for frame in 3*hz:
		await physics_frame
		if board.run.count == 1 and base.sleeping:
			break
	var piece = board.current_stackable
	if board.run.count != 1:
		print("Trial state count=",board.run.count," over=",board.game_over," base=",base.position)
	assert(board.run.count == 1)
	if control != "stable":
		assert(piece.piece_name == "Helix")
		assert(base.downloaded_model.get_meta("recipe").scale == Vector3.ONE*1.073393)
		assert(piece.downloaded_model.get_meta("recipe").scale == Vector3.ONE*2.075261)
	var pos: Vector3 = base.position + offset
	pos.y = base.get_world_top_y() + 0.25 - piece.bottom_offset(rotation)
	var start := Time.get_ticks_usec()
	drop(piece, rotation, pos)
	var result := "unresolved"
	var touched := false
	for frame in 5*hz:
		await physics_frame
		if board._supported_solids().has(piece):
			touched = true
		if board.game_over:
			result = "loss"
			break
		if board.run.count == 2 and base.sleeping and piece.sleeping and board._supported_solids().has(piece):
			result = "stable"
			break
	var ms := (Time.get_ticks_usec()-start)/1000.0
	if control != "":
		assert(result == control)
		assert(board.run.count == (2 if control == "stable" else 1))
	else:
		if result == "loss" and touched:
			credited_losses += 1
		samples.append(ms)
		counts[result] = counts.get(result,0)+1
		print("Probe ", result, " base=",base_rotation," helix=",rotation," offset=",offset," ms=",ms," credited=",piece.credited)
	board.queue_free()
	await process_frame
	await process_frame


func check_preview():
	var board = Game.instantiate()
	root.add_child(board)
	board.placement_checks_enabled = false
	board.run.variant = 2
	board.run.rng.seed = 1337
	board.run.current = recipe("gyrobifastigium", 1.073393)
	board.run.upcoming = recipe("Helix", 2.075261)
	board.start_local_game("infinite", 0, 0, ["native:gyrobifastigium"], "", true)
	var base = board.current_stackable
	drop(base, Basis.IDENTITY, BASE)
	for i in 360:
		await physics_frame
		if board.run.count >= 1 and board.current_stackable != base:
			break
	await physics_frame
	await physics_frame
	var start := Time.get_ticks_usec()
	for spec in [recipe("Cube", 0.8), recipe("Helix", 2.075261),
			recipe("disphenocingulum", 1.797793),
			recipe("elongated pentagonal gyrobicupola", 0.933934)]:
		var result: Dictionary = board._assess_piece(spec)
		assert(result.has("passed") and result.poses > 0)
		print("Placement fixture ", spec.shape, " ", result)
	print("Four checks us ", Time.get_ticks_usec()-start)
	assert(board.run.count >= 1)
	assert(not board.has_node("GameHUD/Upcoming"))
	board.queue_free()
	await process_frame
	await process_frame


func run():
	await check_preview()
	var args := OS.get_cmdline_user_args()
	if args.has("--hz=60"):
		hz = 60
	await trial(Basis.IDENTITY, Basis.IDENTITY, Vector3.RIGHT*10, "loss")
	await trial(Basis.IDENTITY, Basis.IDENTITY, Vector3.ZERO, "stable")
	var grid := args.has("--grid")
	var start := Time.get_ticks_usec()
	for angle in ([0,45,90] if grid else [0]):
		for tilt in [0,90]:
			for yaw in (range(0,360,45) if grid else [0]):
				for x in ([0.0,-0.5,0.5] if grid else [0.0]):
					await trial(Basis(Vector3.RIGHT,deg_to_rad(angle)), Basis(Vector3.UP,deg_to_rad(yaw))*Basis(Vector3.RIGHT,deg_to_rad(tilt)),Vector3.RIGHT*x)
	if grid:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7201
		for i in 128:
			var offset := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1))
			await trial(preload("res://scripts/piece_draw.gd").orientation(rng), preload("res://scripts/piece_draw.gd").orientation(rng), offset)
	if hz == 120:
		assert(credited_losses > 0, "Expected a Helix to touch the tower before falling")
	samples.sort()
	print("Summary hz=",hz," credited_losses=",credited_losses," outcomes=",counts," median_ms=",samples[samples.size()/2]," p95_ms=",samples[floori(samples.size()*0.95)]," total_ms=",(Time.get_ticks_usec()-start)/1000.0)
	print("Helix probe passed")
	quit()
