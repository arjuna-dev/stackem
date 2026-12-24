extends SceneTree

# Run headless with --fixed-fps 120 --script res://scripts/validate_settle_credit.gd
# A released piece must be credited only after it has settled on the tower.
# Crediting a still-bouncing piece lets the game continue and then lose later
# when the piece finally walks off, which players cannot understand.
const Game = preload("res://main.tscn")
const BASE := Vector3(-0.106319, 2.846249, -0.152892)
const FPS := 120
const WINDOW_S := 0.35


func _initialize():
	run.call_deferred()


func recipe(shape: String, size: float) -> Dictionary:
	return {"shape":shape, "size":size, "scale":Vector3.ONE*size, "angle":0.0, "basis":Basis.IDENTITY}


func release(board, piece, rotation: Basis, pos: Vector3):
	piece.global_transform = Transform3D(rotation, pos)
	piece.sync_manual_transform()
	board._request_drop()


func trial(glue := false) -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.placement_checks_enabled = false
	board.run.variant = 1
	board.run.rng.seed = 4242
	board.run.current = recipe("Cube", 1.0)
	board.run.upcoming = recipe("Cube", 0.5)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	var base = board.current_stackable
	release(board, base, Basis.IDENTITY, BASE)
	for tick in 8*FPS:
		await physics_frame
		if board.run.count >= 1:
			break
	assert(board.run.count == 1, "Foundation did not land")
	if glue:
		assert(board._toggle_glue(), "Glue did not arm")
	var piece = board.current_stackable
	assert(piece.piece_name == "Cube")
	var support_tick := -1
	var credit_tick := -1
	var credit_speed := -1.0
	var start_tick := Engine.get_physics_frames()
	release(board, piece, Basis.IDENTITY, Vector3(BASE.x, base.get_world_top_y() + 0.25 - piece.bottom_offset(Basis.IDENTITY), BASE.z))
	for tick in 10*FPS:
		await physics_frame
		if not is_instance_valid(piece) or board.game_over:
			break
		if support_tick < 0 and board._supported_solids().has(piece):
			support_tick = Engine.get_physics_frames() - start_tick
		if credit_tick < 0 and piece.credited:
			credit_tick = Engine.get_physics_frames() - start_tick
			credit_speed = piece.linear_velocity.length()
			break
	assert(credit_tick >= 0, "Piece never received landing credit")
	assert(board.run.count == 2, "Credit did not advance the tower count")
	var support_s: float = support_tick / float(FPS)
	var credit_s: float = credit_tick / float(FPS)
	print("SettleCredit glue=",glue," support_s=",support_s," credit_s=",credit_s,
		" credit_speed=",credit_speed)
	if glue:
		# Frozen pieces settle on contact and may be credited immediately.
		assert(credit_s - support_s < 0.2, "Frozen piece should credit at once")
	else:
		assert(credit_s - support_s >= WINDOW_S - 0.05,
			"Credited a moving piece %.2fs after support (needs %.2fs calm window)" % [credit_s - support_s, WINDOW_S])
		assert(credit_speed < 0.55, "Credited while moving at %.2f m/s" % credit_speed)
	board.queue_free()
	await process_frame
	await process_frame


func run() -> void:
	await trial(false)
	await trial(true)
	print("Settle credit passed")
	quit()
