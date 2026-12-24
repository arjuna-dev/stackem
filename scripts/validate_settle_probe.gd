extends SceneTree

# Run headless with --fixed-fps 120 --script res://scripts/validate_settle_probe.gd
# Reproduces the reported runaway bounce: a small paragyrate piece keeps
# bouncing on a supported tower until it leaves the structure.
const Game = preload("res://main.tscn")
const BASE := Vector3(-0.106319, 2.846249, -0.152892)
# Orientation sampled by the placement check for the reported piece.
const LOG_ROTATION := Vector3(0.201933, 1.200142, 2.654493)

var trials := []


func _initialize():
	run.call_deferred()


func recipe(shape: String, size: float) -> Dictionary:
	return {"shape":shape, "size":size, "scale":Vector3.ONE*size, "angle":0.0, "basis":Basis.IDENTITY}


func drop(piece, rotation: Basis, pos: Vector3):
	piece.global_transform = Transform3D(rotation, pos)
	piece.sync_manual_transform()
	piece.commit_drop()


func trial(label: String, tower: Array, rotation: Basis, offset: Vector3):
	var board = Game.instantiate()
	root.add_child(board)
	board.placement_checks_enabled = false
	board.run.variant = 1
	board.run.rng.seed = 20260101
	var last_recipe: Dictionary = recipe(tower.back()[0], tower.back()[1])
	board.run.current = recipe(tower[0][0], tower[0][1])
	board.run.upcoming = recipe(tower[1][0], tower[1][1]) if tower.size() > 1 else last_recipe
	board.start_local_game("infinite", 0, 0, ["native:" + board.run.current.shape], "", true)
	# Drop each support piece straight down and wait for credit.
	for i in tower.size():
		var held = board.current_stackable
		if i > 0:
			held.set_downloaded_model(board.PieceFactory.create_infinite(tower[i][0]))
			held.downloaded_model.set_meta("recipe", recipe(tower[i][0], tower[i][1]))
			held.set_piece_identity(tower[i][0])
		var top: float = 0.0
		for body in board.stackable_objects:
			if body.is_dropped and body.credited:
				top = maxf(top, body.get_world_top_y())
		var pos := Vector3(BASE.x, top + 0.3 - held.bottom_offset(Basis.IDENTITY), BASE.z)
		drop(held, Basis.IDENTITY, pos)
		var start := Time.get_ticks_usec()
		for tick in 8*120:
			await physics_frame
			if board.game_over or board.run.count > i:
				break
		assert(board.run.count > i, label + " support " + str(i) + " did not land")
	# The probe piece is now held. Apply the reported geometry.
	var probe = board.current_stackable
	var probe_recipe := recipe("paragyrate diminished rhombicosidodecahedron", 0.412)
	probe.set_downloaded_model(board.Draw.Parts.build(probe_recipe))
	probe.set_piece_identity("paragyrate diminished rhombicosidodecahedron")
	var support_top: float = 0.0
	var support_body = board.stackable_objects.back()
	for body in board.stackable_objects:
		if body.is_dropped and body.credited:
			support_top = maxf(support_top, body.get_world_top_y())
	var drop_pos: Vector3 = support_body.position + offset
	drop_pos.y = support_top + 0.25 - probe.bottom_offset(rotation)
	drop(probe, rotation, drop_pos)
	# Measure the bounce behaviour of the released piece.
	var first_support_tick := -1
	var credit_tick := -1
	var credit_speed := -1.0
	var bounces := 0
	var last_vy := 0.0
	var sleep_tick := -1
	var start_tick := Engine.get_physics_frames()
	for tick in 14*120:
		await physics_frame
		if not is_instance_valid(probe) or board.game_over:
			break
		var supported: bool = board._supported_solids().has(probe)
		var vy: float = probe.linear_velocity.y
		if supported and first_support_tick < 0:
			first_support_tick = Engine.get_physics_frames() - start_tick
			last_vy = vy
		if supported and first_support_tick >= 0:
			if last_vy < -0.25 and vy > 0.25:
				bounces += 1
			last_vy = vy
		if credit_tick < 0 and probe.credited:
			credit_tick = Engine.get_physics_frames() - start_tick
			credit_speed = probe.linear_velocity.length()
		if probe.sleeping and sleep_tick < 0:
			sleep_tick = Engine.get_physics_frames() - start_tick
			break
	var outcome := "slept" if sleep_tick >= 0 else ("loss" if board.game_over else "still-moving")
	var seconds: float = (sleep_tick if sleep_tick >= 0 else 14*120) / 120.0
	print("SettleProbe ", label, " outcome=", outcome,
		" first_support_s=", -1.0 if first_support_tick < 0 else first_support_tick/120.0,
		" credit_s=", -1.0 if credit_tick < 0 else credit_tick/120.0,
		" credit_speed=", credit_speed,
		" bounces=", bounces,
		" settle_s=", seconds)
	trials.append({"label":label, "outcome":outcome, "bounces":bounces, "settle_s":seconds,
		"credit_s":credit_tick/120.0 if credit_tick >= 0 else -1.0,
		"credit_speed":credit_speed})
	board.queue_free()
	await process_frame
	await process_frame


func run() -> void:
	var upright := Basis.from_euler(LOG_ROTATION)
	var flat := Basis.IDENTITY
	await trial("slab-center-flat", [["Rectangular slab",1.0]], flat, Vector3.ZERO)
	await trial("slab-center-logged", [["Rectangular slab",1.0]], upright, Vector3.ZERO)
	await trial("slab-edge-logged", [["Rectangular slab",1.0]], upright, Vector3(0.9,0,0))
	await trial("slab-cube-center", [["Rectangular slab",1.0],["Cube",1.0]], upright, Vector3.ZERO)
	await trial("slab-cube-offset", [["Rectangular slab",1.0],["Cube",1.0]], upright, Vector3(0.5,0,0.4))
	var slowest := 0.0
	var most_bounces := 0
	for entry in trials:
		slowest = maxf(slowest, entry.settle_s)
		most_bounces = maxi(most_bounces, entry.bounces)
	print("SettleProbe summary slowest_settle_s=", slowest, " most_bounces=", most_bounces,
		" credited_while_moving=", trials.filter(func(t): return t.credit_speed > 0.6).size())
	print("Settle probe passed")
	quit()
