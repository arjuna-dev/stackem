extends SceneTree

const Game = preload("res://main.tscn")
var settled := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	seed(1337)
	var game = Game.instantiate()
	root.add_child(game)
	game.stack_settled.connect(func(count, _height): settled = count)
	game.run.rng.seed = int(OS.get_environment("STACKEM_TEST_SEED")) if OS.has_environment("STACKEM_TEST_SEED") else 1337
	game.run.settings = preload("res://scripts/validate_plate_fixture.gd").settings()
	game.start_local_game("infinite")
	var goal := 25000 if "--cap" in OS.get_cmdline_user_args() else 1338 if "--full" in OS.get_cmdline_user_args() else 100
	var elite_at := 0
	var shapes := {}
	await physics_frame
	for index in goal:
		var piece = game.current_stackable
		if "--trace" in OS.get_cmdline_user_args():
			print(index, " ",piece.piece_name," top ",game.stackable_objects[-2].position if index else Vector3.ZERO)
		shapes[piece.piece_name] = true
		var axis: Vector3 = game.Faces.preferred_axis(piece)
		# Uniform rotations rarely land on a whole number of keyboard steps.
		# Exercise a known tilt and roll before every precision drop.
		piece.global_basis = Basis(Vector3.RIGHT,deg_to_rad(30))*Basis(Vector3.BACK,deg_to_rad(18))*Basis(Quaternion(axis,Vector3.UP))
		piece.sync_manual_transform()
		# Use the same actions as the arrows, aiming as precisely as possible.
		var tilt: Vector3 = (piece.global_basis * Basis(Quaternion(game.Faces.preferred_axis(piece), Vector3.UP)).inverse()).get_euler()
		for component in 2:
			var angle := tilt.x if component == 0 else tilt.z
			if absf(angle) < 0.001:
				continue
			var action := "rotate_object_down" if angle < 0 else "rotate_object_up"
			if component == 1:
				action = "rotate_object_roll_left" if angle < 0 else "rotate_object_roll_right"
			Input.action_press(action)
			for frame in roundi(absf(rad_to_deg(angle)) * Engine.physics_ticks_per_second / 90.0):
				await physics_frame
			Input.action_release(action)
		if (piece.global_basis * axis).angle_to(Vector3.UP) > 0.001:
			push_error("Rotation failed on %d" % index)
			quit(1)
			return
		var tr = piece.global_transform
		tr.origin = Vector3(0, -game.run.origin_y, 0) # Lower to the normal placement limit.
		piece.apply_manual_transform(tr)
		game._request_drop()
		for frame in 17 * Engine.physics_ticks_per_second:
			await physics_frame
			if game.game_over or settled > index:
				break
		if (game.game_over and game.best_height < 999900) or settled != index + 1:
			for body in game.stackable_objects.slice(game.anchored_count):
				print(body.piece_name, body.position,body.rotation_degrees,body.linear_velocity,body.angular_velocity)
			push_error("Placement %d failed, height %d" % [index+1, game.get_tower_height_cm()])
			quit(1)
			return
		if game.best_height == 133700 and not elite_at:
			elite_at = settled
		if game.get_node("GameHUD/Elite").visible != (settled == elite_at) or game.anchored_count != maxi(0, mini(settled,game.run.WINDOW) - game.run.ACTIVE):
			push_error("Bad milestone or anchor count at %d" % settled)
			quit(1)
			return
		if absf(piece.position.y) > 60 or game.camera.position.distance_to(piece.position) > 90:
			push_error("Origin or camera drift at %d" % settled)
			quit(1)
			return
		if game.best_height >= 999900:
			if not game.game_over or not game.get_node("GameHUD/ResultPanel").visible or game.best_height <= 0:
				push_error("Missing completion")
				quit(1)
				return
			print("Completed at ", game.best_height, " cm after ", settled, " pieces")
			break
		if settled % 500 == 0 or settled in [100, 1337, 1338, 9999]:
			print(settled, " stacked, ", game.anchored_count, " anchored. Height ", game.get_tower_height_cm())
	print("Distinct shapes: ", shapes.size())
	quit()
