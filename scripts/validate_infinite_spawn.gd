extends SceneTree

const Game = preload("res://main.tscn")
const Tiers = preload("res://infinite_pieces.json")
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func fixture(coop: bool, turn: int, shape: String):
	var game = Game.instantiate()
	root.add_child(game)
	var tower := []
	for i in mini(turn, 13):
		var pose := Transform3D(Basis.IDENTITY, Vector3(0,1.352+i*2.702,0))
		tower.append({"piece":"native:Cube","pose":game._transform_to_dictionary(pose)})
	if coop:
		game.network_round = true
		game.begin_shared(tower, shape, true, self, true, turn)
	else:
		game.local_mode = "infinite"
		game.dropped_count = turn
		for row in tower:
			game.run.restore_body(game, {"piece":row.piece, "transform":game._dictionary_to_transform(row.pose),
				"mass":13600,"friction":game.run.FRICTION,"bounce":0.0,"rough":false,"angular":game.run.ANGULAR,"linear":game.run.LINEAR})
		game.run.settle(game, turn)
		game.run.restore_sleep(game)
		game.start_local_game("infinite",0,0,[shape],"",true)
	return game


func check_opening(coop: bool) -> void:
	# A tilted cylinder on one edge should continue to rotate. Moving its
	# center beyond the supporting edge should make it fall off.
	for x in [0.0, 1.95]:
		var game = fixture(coop,1,"native:Cylinder")
		var piece = game.current_stackable
		var tilt := 24.0 if x == 0 else 0.0
		piece.apply_manual_transform(Transform3D(Basis(Vector3.BACK,deg_to_rad(tilt)),Vector3(x,6,0)))
		piece.commit_drop()
		var speed := 0.0
		var turn := 0.0
		for frame in 600:
			await physics_frame
			if not piece.has_contacted:
				speed = maxf(speed,-piece.linear_velocity.y)
			else:
				turn = maxf(turn,piece.angular_velocity.length())
			if game.game_over or piece.sleeping:
				break
		print("Coop ",coop," x ",x," impact speed ",speed," angular speed ",turn," final tilt ",piece.rotation_degrees.z)
		check(speed > 3.0 and turn > 0.25 and piece.gravity_scale == 1.0, "Missing fall or impact response")
		if x == 0:
			check(piece.sleeping and not game.game_over and absf(piece.rotation_degrees.z)<2,"Cylinder held on edge")
		else:
			check(game.game_over and piece.position.y < 2.0, "Overhang did not fall")
		game.queue_free()
		await process_frame


func check_slide(coop: bool) -> void:
	var distances := []
	for friction in [0.05, 0.9]:
		var game = fixture(coop,1,"native:Octagonal slab")
		var ramp = game.stackable_objects[0]
		# Solo advances after contact. Keep this test rig anchored through
		# the same turn transition that normally wakes the tower.
		game.anchored_count = 1
		ramp.freeze = true
		var slope := Basis(Vector3.BACK,deg_to_rad(16))
		ramp.global_transform = Transform3D(slope,Vector3(0,2,0))
		ramp.sync_manual_transform()
		ramp.physics_material_override.friction = friction
		var piece = game.current_stackable
		piece.physics_material_override.friction = friction
		var start: Vector3 = ramp.position + slope.y * 1.655
		piece.global_transform = Transform3D(slope,start)
		piece.sync_manual_transform()
		piece.commit_drop()
		for frame in 110:
			await physics_frame
		check(ramp.freeze and ramp.global_transform.is_equal_approx(Transform3D(slope,Vector3(0,2,0))), "Incline moved during the friction measurement")
		distances.append(start.x - piece.position.x)
		game.queue_free()
		await process_frame
	print("Coop ",coop," incline travel low/high friction ", distances)
	check(distances[0] > 0.3 and absf(distances[1]) < 0.15, "Friction did not affect sliding")


func check_reaction(coop: bool) -> void:
	var game = fixture(coop,13,"native:Cube")
	await physics_frame
	var held = game.current_stackable
	var poses := []
	for i in 13:
		poses.append(game.stackable_objects[i].global_transform)
	held.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(0.6, held.position.y, 0)))
	held.commit_drop()
	for i in range(1,13):
		var body = game.stackable_objects[i]
		check(not body.freeze and body.gravity_scale == 1.0,"Unexpected static body")
	var moved := {}
	for frame in 240:
		await physics_frame
		if not held.has_contacted:
			continue
		for i in 13:
			if not poses[i].is_equal_approx(game.stackable_objects[i].global_transform):
				moved[i] = true
		if game.run.count > 13:
			break
	print("Coop ",coop," bodies moving after off-center impact ", moved.keys())
	check(not moved.has(0) and moved.has(12) and moved.size() == 12,"Unexpected impact response")
	game.queue_free()
	await process_frame


func check_between_turns(coop: bool) -> void:
	var game = fixture(coop,2,"native:cross prism")
	var cross = game.current_stackable
	check(absf(cross.solid_volume - 1.813) < 0.01, "Cross corners counted as solid")
	var hulls := 0
	for child in cross.get_children():
		if child is CollisionShape3D and not child.disabled and child.shape is ConvexPolygonShape3D:
			hulls += 1
	check(hulls == 3, "Cross collision should have three separate bars")
	for frame in 90:
		await physics_frame
	var top = game.stackable_objects[1]
	check(top.sleeping and not top.freeze, "Expected a sleeping upper body")
	# Disturb a resting tower without releasing the next piece.
	var start: Vector3 = top.position
	top.apply_central_impulse(Vector3.RIGHT * top.mass * 3.0)
	for frame in 15:
		await physics_frame
	check(top.position.x > start.x + 0.1 and not top.sleeping and not cross.is_dropped, "Upper piece pinned between turns")
	check(not preload("res://scripts/infinite_save.gd").allowed(game), "Saving during motion")
	game.queue_free()
	await process_frame
	game = fixture(coop,0,"native:truncated hexagonal pyramid")
	check(game.current_stackable.center_of_mass.y < -0.15, "Taper did not lower center of mass")
	game.queue_free()
	await process_frame


func run() -> void:
	var rate := Engine.physics_ticks_per_second
	var iterations := PhysicsServer3D.space_get_param(root.world_3d.space, PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS)
	var shapes := []
	for tier in Tiers.data:
		shapes.append_array(tier.pieces)
	var picker = Game.instantiate()
	root.add_child(picker)
	var expected := RandomNumberGenerator.new()
	expected.seed = 42
	picker.run.rng.seed = 42
	var expected_current: Dictionary = picker.Draw.draw(expected,picker.run.settings,true)
	var expected_upcoming: Dictionary = picker.Draw.draw(expected,picker.run.settings,false,picker.Draw.band_of(expected_current,picker.run.settings))
	for turn in 1000:
		picker.run.count = turn
		picker.best_height = turn*500
		picker._random_shape()
		check(picker.run.current == expected_current and picker.run.upcoming == expected_upcoming,"Tower changed draw")
		expected_current = expected_upcoming
		expected_upcoming = picker.Draw.draw(expected,picker.run.settings,false,picker.Draw.band_of(expected_current,picker.run.settings))
	picker.free()
	# An overly large piece must not immediately follow an overly small one.
	var rule = Game.instantiate()
	root.add_child(rule)
	rule.run.variant = 1
	rule.run.rng.seed = 9001
	var previous := {}
	for turn in 2000:
		rule.run.count = turn
		rule._random_shape()
		var current: Dictionary = rule.run.current
		if not previous.is_empty() and float(previous.size) < 0.8:
			check(float(current.size) < 2.0, "Very large after overly small")
		previous = current
	rule.queue_free()
	var poses := []
	for coop in [false,true]:
		var offsets := 0
		var quadrants := {}
		var max_offset := 0.0
		var early := []
		var late := []
		var compound := [0,0]
		for turn in 128:
			var game = fixture(coop,turn,"native:"+shapes[turn%shapes.size()])
			await process_frame
			await process_frame
			var piece = game.current_stackable
			var tr: Transform3D = piece.global_transform
			var bounds: AABB = piece.get_world_bounds(tr)
			var gap: float = bounds.position.y - game.get_tower_height_cm()/100.0
			check(gap >= 1.39 and gap < 1.77, "Vertical gap %f" % gap)
			var distance := Vector2(tr.origin.x,tr.origin.z).length()
			var axis = game.Faces.preferred_axis(piece)
			var angles = (piece.global_basis * Basis(Quaternion(axis, Vector3.UP)).inverse()).get_euler()
			if absf(angles.x)>0.01 and absf(angles.z)>0.01:
				compound[turn/64] += 1
			if distance > 0.01:
				if turn <= 20:
					early.append(distance)
				if turn >= 100:
					late.append(distance)
				offsets += 1
				quadrants[Vector2(signf(tr.origin.x),signf(tr.origin.z))] = true
				max_offset = maxf(max_offset,distance)
			check(turn > 0 or distance < 0.01, "Offset on opening")
			for corner in 8:
				check(game.camera.is_position_in_frustum(bounds.get_endpoint(corner)), "Piece outside camera")
			if coop:
				check(poses[turn].is_equal_approx(tr),"Spawn differs between modes")
			else:
				poses.append(tr)
			game.queue_free()
			await process_frame
		print("Coop ", coop, " offsets ", offsets,"/128, quadrants ",quadrants.size(),", max ",max_offset)
		check(offsets >= 50 and offsets <= 100 and quadrants.size()==4 and max_offset<=3.25,"Offset distribution")
		print("Early/late offset range ",early.min(),"–",early.max()," / ",late.min(),"–",late.max(),", two-axis count ",compound)
		check(late.max() > early.max() and compound.min() >= 58, "Offset or rotation distribution")
		await check_opening(coop)
		await check_slide(coop)
		await check_reaction(coop)
		await check_between_turns(coop)
		check(Engine.physics_ticks_per_second == rate, "Infinite tick rate leaked into other modes")
		check(PhysicsServer3D.space_get_param(root.world_3d.space, PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS) == iterations, "Solver change leaked into other modes")
	quit(int(failed))
