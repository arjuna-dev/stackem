extends SceneTree

const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")


func _initialize():
	run.call_deferred()


func drop(game, x := 0.0):
	var piece = game.current_stackable
	var axis = game.Faces.preferred_axis(piece)
	var count = game.run.count
	piece.apply_manual_transform(Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(x,0,0)))
	game._request_drop()
	assert(not Save.allowed(game))
	for frame in 17 * Engine.physics_ticks_per_second:
		await physics_frame
		if game.run.count > count or game.game_over:
			return
	push_error("Drop timed out")
	quit(1)


func run():
	var slot := OS.get_temp_dir().path_join("stackem-%d.run" % OS.get_process_id())
	var game = Game.instantiate()
	root.add_child(game)
	game.run.rng.seed = 1337
	game.run.settings = preload("res://scripts/validate_plate_fixture.gd").settings()
	game.start_local_game("infinite")
	for index in 64:
		await drop(game,0.035 * (index%2))
		if game.game_over:
			push_error("Failed before restoration on placement %d" % (index+1))
			quit(1)
			return
	var next = game.current_stackable.global_transform
	next.origin.x += 0.15
	game.current_stackable.apply_manual_transform(next)
	# Simulate a previous personal peak while keeping this physics fixture small.
	game._confirm_solo_height(133700)
	assert(game.get_node("GameHUD/Elite").visible)
	var score = game.best_height
	var expected = game.current_asset
	var rng = game.run.rng.state
	if not Save.write(game, slot):
		push_error("Unable to save")
		quit(1)
		return
	var data := Save.read(slot)
	game.queue_free()
	await process_frame
	game = Game.instantiate()
	root.add_child(game)
	if not Save.consume(game,slot) or Save.consume(game,slot):
		push_error("Single use load failed")
		quit(1)
		return
	for frame in 600:
		await physics_frame
	assert(game.get_node("GameHUD/Elite").visible and game.stats_label.text == "HEIGHT  1337.00 m")
	var drift := 0.0
	for i in data.bodies.size():
		var piece = game.stackable_objects[i]
		drift = maxf(drift,piece.position.distance_to(data.bodies[i].transform.origin))
		assert(piece.global_basis.is_equal_approx(data.bodies[i].transform.basis))
		assert(piece.freeze == (i < data.bodies.size() - game.run.ACTIVE))
	assert(game.run.ACTIVE == 12)
	assert(game.run.archived == data.archived and game.run.archived.size() == 24)
	assert(game.current_asset == expected and game.run.rng.state == rng)
	assert(game.best_height == score and game.current_stackable.global_transform.is_equal_approx(next))
	print("64 saved, 24 archived, 12 active, drift ",drift," after 600 frames")
	if drift > 0.001 or game.game_over:
		quit(1)
		return
	await drop(game)
	assert(game.run.count == 65 and not game.game_over)
	assert(not game.get_node("GameHUD/Elite").visible and game.run.elite_at == 64)
	assert(Save.write(game,slot))
	game.queue_free()
	await process_frame
	game = Game.instantiate()
	root.add_child(game)
	assert(Save.consume(game,slot))
	assert(not game.get_node("GameHUD/Elite").visible and game.run.elite_at == 64)
	await drop(game)
	assert(not game.get_node("GameHUD/Elite").visible)
	await drop(game,9.0)
	assert("1337.00 m" in game.get_node("GameHUD/ResultPanel/Content/Message").text)
	if not game.game_over or Save.allowed(game) or Save.consume(game,slot):
		push_error("Loss left a reusable save")
		quit(1)
		return
	print("Continued, saved again, resumed, lost, no checkpoint")
	quit()
