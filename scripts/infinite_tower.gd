extends RefCounted

# Only bodies below this window become static.
const ACTIVE := 12
const WINDOW := 40
const CAP_CM := 999_900
const ELITE_CM := 133_700
const SHIFT := 32
const FRICTION := 0.55
const ANGULAR := 1.2
const LINEAR := 1.0
const SOLVER := {
	PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS: 384,
	PhysicsServer3D.SPACE_PARAM_CONTACT_DEFAULT_BIAS: 0.2,
	PhysicsServer3D.SPACE_PARAM_CONTACT_MAX_ALLOWED_PENETRATION: 0.002,
	PhysicsServer3D.SPACE_PARAM_BODY_LINEAR_VELOCITY_SLEEP_THRESHOLD: 0.17,
	PhysicsServer3D.SPACE_PARAM_BODY_ANGULAR_VELOCITY_SLEEP_THRESHOLD: 0.17,
}

# 0 retains the original shared rules and legacy solo saves.
const Draw = preload("res://scripts/piece_draw.gd")
var match_seed := 0
var settings := Draw.OPTIONS.duplicate(true)
var current := {}
var upcoming := {}
var piece_history := []
var history_complete := true
var challenge_pieces := []
var challenge_height := 0
var variant := 0
var legacy_rules := false
var auto_lock := false
var spawn_floor := 0.0
var count := 0
# Zero means unseen. Retain the placement number after the badge disappears.
var elite_at := 0
var origin_y := 0
var archived := []
var rng := RandomNumberGenerator.new()
static var active_boards := 0
static var original_rate := 0
var prior_solver := {}
var configured := false


# A shorter step and more contact iterations prevent a heavy piece driving
# through thin slabs. Each client owns its world, but the clock is shared.
func configure(game) -> void:
	if configured:
		return
	configured = true
	if active_boards == 0:
		original_rate = Engine.physics_ticks_per_second
		Engine.physics_ticks_per_second = maxi(120, original_rate)
	active_boards += 1
	var space: RID = game.get_world_3d().space
	if ProjectSettings.get_setting("physics/3d/physics_engine", "GodotPhysics3D") != "Jolt Physics":
		for key in SOLVER:
			prior_solver[key] = PhysicsServer3D.space_get_param(space, key)
			PhysicsServer3D.space_set_param(space, key, SOLVER[key])
	game.tree_exiting.connect(_restore_solver.bind(space), CONNECT_ONE_SHOT)


func _restore_solver(space: RID) -> void:
	for key in prior_solver:
		PhysicsServer3D.space_set_param(space, key, prior_solver[key])
	prior_solver.clear()
	configured = false
	active_boards -= 1
	if active_boards == 0:
		Engine.physics_ticks_per_second = original_rate


func _init() -> void:
	rng.randomize()


func physics(piece) -> Dictionary:
	return {"mass": piece.mass, "friction": piece.physics_material_override.friction,
		"bounce": piece.physics_material_override.bounce, "rough": piece.physics_material_override.rough,
		"linear": piece.linear_damp, "angular": piece.angular_damp}


func apply_physics(piece, physics_settings: Dictionary) -> void:
	piece.apply_physics_settings(physics_settings.bounce, physics_settings.friction, physics_settings.rough, false, physics_settings.angular, physics_settings.linear)
	piece.mass = physics_settings.mass


func record(piece) -> Dictionary:
	var entry := physics(piece)
	entry.piece = "native:" + piece.piece_name
	if piece.downloaded_model.has_meta("recipe"):
		entry.recipe = piece.downloaded_model.get_meta("recipe")
	entry.transform = piece.global_transform
	entry.origin_y = origin_y
	if piece.solo_experiment:
		entry.linear_velocity = piece.linear_velocity
		entry.angular_velocity = piece.angular_velocity
		entry.sleeping = piece.sleeping
		entry.fixed = piece.freeze
		entry.foundation = piece.foundation
		entry.credited = piece.credited
		entry.power_locked = piece.has_meta("power_locked")
		entry.tower_gray = piece.has_meta("tower_gray")
		entry.glue_pending = piece.has_meta("glue_pending")
	return entry


func settle(game, total: int) -> void:
	count = total
	var bodies = game.stackable_objects
	if game.anchored_count == 0:
		game.anchored_top = -float(origin_y)
	if (variant == 0 or auto_lock) and bodies.size() > WINDOW:
		var old = bodies.pop_front()
		if not game.infinite_together:
			archived.append(record(old))
		old.queue_free()
		game.anchored_count -= 1
	var top: float = game.get_tower_height_cm() / 100.0 - origin_y
	# Moving the entire V2 tower would wake every sleeping contact.
	var shift := SHIFT if (variant == 0 or auto_lock) and top >= SHIFT + 16 else 0
	if shift:
		origin_y += shift
		game.get_node("Ground").position.y = -origin_y
		game.camera.focus_position.y -= shift
		game.anchored_top -= shift
	if variant != 0 and not auto_lock:
		return
	var fixed := maxi(0, bodies.size() - (18 if variant != 0 else ACTIVE))
	for i in bodies.size():
		var piece = bodies[i]
		if shift:
			piece.position.y -= shift
		if i < game.anchored_count:
			if shift:
				piece.sync_manual_transform()
			continue
		# Kinematic freeze reuses the last held target, launching the
		# stack back toward the release pose. Retire in place instead.
		if variant != 0 and i < fixed:
			piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		piece.freeze = i < fixed or piece.has_meta("power_locked")
		if piece.freeze:
			game.anchored_top = maxf(game.anchored_top, piece.get_world_top_y())
		if shift:
			piece.sync_manual_transform()
	game.anchored_count = fixed


# A burst of placements may temporarily leave more than 18 dynamic
# bodies. Only retire old bodies after the active island rests naturally.
func compact_live(game, supported: Dictionary) -> void:
	# Keep glued bodies and their supports in the live physics world.
	if game.stackable_objects.any(func(piece): return piece.has_meta("glue_targets") and not piece.freeze):
		return
	var retirement: int = game.stackable_objects.size() - 1 - 18
	if not auto_lock or variant == 0 or retirement <= 0:
		return
	if retirement <= game.anchored_count and game.current_stackable.position.y < SHIFT + 16:
		return
	if not settled(game):
		return
	for index in range(game.anchored_count, retirement):
		if not supported.has(game.stackable_objects[index]):
			return
	var held = game.stackable_objects.pop_back()
	while game.stackable_objects.size() > WINDOW:
		var old = game.stackable_objects.pop_front()
		archived.append(record(old))
		old.queue_free()
		game.anchored_count = maxi(0, game.anchored_count - 1)
	var previous_origin := origin_y
	settle(game, count)
	if previous_origin != origin_y:
		held.position.y -= origin_y - previous_origin
		held.sync_manual_transform()
	game.stackable_objects.append(held)


# Restoring a snapshot creates new contact pairs, which can wake neighbors.
# Initialize the whole island together after building the fixed base.
func restore_sleep(game) -> void:
	for i in range(game.anchored_count, game.stackable_objects.size()):
		var piece = game.stackable_objects[i]
		piece.load_pose = piece.global_transform
		piece.restore_until = Engine.get_physics_frames() + 2


func restore_body(game, entry: Dictionary) -> void:
	game.current_asset = entry.piece
	var piece = game.create_stackable_object(false)
	piece.set_downloaded_model(Draw.Parts.build(entry.recipe) if entry.has("recipe") else game.PieceFactory.create_infinite(entry.piece.trim_prefix("native:")))
	piece.global_transform = entry.transform
	piece.sync_manual_transform()
	if preload("res://scripts/playtest.gd").restricted():
		preload("res://scripts/playtest.gd").apply_defaults(piece, preload("res://scripts/solo_infinite.gd").FRICTION if variant else FRICTION)
	else:
		apply_physics(piece, entry)
	piece.commit_drop()
	piece.sleeping = true
	if variant:
		if entry.get("fixed", false):
			piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		piece.freeze = entry.get("fixed", false)
		if entry.get("power_locked", false):
			piece.set_meta("power_locked", true)
			piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			piece.freeze = true
		if entry.get("power_locked", false) or entry.get("tower_gray", false):
			game._paint_locked_piece(piece)
		if entry.get("glue_pending", false):
			piece.set_meta("glue_pending", true)
		piece.foundation = entry.get("foundation", game.stackable_objects.size() == 1 and archived.is_empty())
		piece.credited = entry.get("credited", true)
		piece.linear_velocity = entry.get("linear_velocity", Vector3.ZERO)
		piece.angular_velocity = entry.get("angular_velocity", Vector3.ZERO)
		piece.sleeping = entry.get("sleeping", true)


# Let the physics engine resolve contacts and put bodies to sleep naturally.
# A short pause in a slow tip is not a settled placement.
func settled(game) -> bool:
	for i in range(game.anchored_count, game.stackable_objects.size()):
		var piece = game.stackable_objects[i]
		if piece.is_dropped and not piece.freeze and not piece.sleeping:
			return false
	return true
