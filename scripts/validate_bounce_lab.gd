extends SceneTree

# Run headless with --fixed-fps 120 --script res://scripts/validate_bounce_lab.gd
# A cube resting on a FROZEN cube micro-bounces forever in Infinite V1.
# This lab tries space parameter variations to find the culprit.
const Game = preload("res://main.tscn")
const BASE := Vector3(-0.106319, 2.846249, -0.152892)
const FPS := 120

const VARIANTS := {
	"baseline": {},
	"penetration_0.02": {PhysicsServer3D.SPACE_PARAM_CONTACT_MAX_ALLOWED_PENETRATION: 0.02},
	"penetration_0.08": {PhysicsServer3D.SPACE_PARAM_CONTACT_MAX_ALLOWED_PENETRATION: 0.08},
	"bias_0.8": {PhysicsServer3D.SPACE_PARAM_CONTACT_DEFAULT_BIAS: 0.8},
	"iterations_16": {PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS: 16},
}


func _initialize():
	run.call_deferred()


func recipe(shape: String, size: float) -> Dictionary:
	return {"shape":shape, "size":size, "scale":Vector3.ONE*size, "angle":0.0, "basis":Basis.IDENTITY}


func release(board, piece, pos: Vector3):
	piece.global_transform = Transform3D(Basis.IDENTITY, pos)
	piece.sync_manual_transform()
	board._request_drop()


func trial(label: String, overrides: Dictionary):
	var board = Game.instantiate()
	root.add_child(board)
	board.placement_checks_enabled = false
	board.run.variant = 1
	board.run.rng.seed = 999
	board.run.current = recipe("Cube", 1.0)
	board.run.upcoming = recipe("Cube", 1.0)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	var space: RID = board.get_world_3d().space
	var saved := {}
	for key in overrides:
		saved[key] = PhysicsServer3D.space_get_param(space, key)
		PhysicsServer3D.space_set_param(space, key, overrides[key])
	var base = board.current_stackable
	release(board, base, BASE)
	for tick in 8*FPS:
		await physics_frame
		if board.run.count >= 1:
			break
	assert(board.run.count == 1, label + " foundation did not land")
	# Simulate the tower lock: freeze the resting foundation into a static body.
	board._freeze_power_piece(base)
	var piece = board.current_stackable
	release(board, piece, Vector3(BASE.x, 6.0, BASE.z))
	var contacts := 0
	var support_flickers := 0
	var was_supported := false
	var slept := -1
	var start_tick := Engine.get_physics_frames()
	for tick in 6*FPS:
		await physics_frame
		if not is_instance_valid(piece) or board.game_over:
			break
		var supported: bool = board._supported_solids().has(piece)
		if supported != was_supported:
			support_flickers += 1
			was_supported = supported
		if supported and piece.get_colliding_bodies().size() > 0:
			contacts += 1
		if piece.sleeping and slept < 0:
			slept = Engine.get_physics_frames() - start_tick
			break
	var seconds: float = (slept if slept >= 0 else 6*FPS) / float(FPS)
	print("BounceLab ", label, " slept_s=", seconds if slept >= 0 else -1.0,
		" support_flickers=", support_flickers, " contact_frames=", contacts,
		" outcome=", "slept" if slept >= 0 else "bouncing")
	for key in saved:
		PhysicsServer3D.space_set_param(space, key, saved[key])
	board.queue_free()
	await process_frame
	await process_frame


func run() -> void:
	for label in VARIANTS:
		await trial(label, VARIANTS[label])
	print("Bounce lab finished")
	quit()
