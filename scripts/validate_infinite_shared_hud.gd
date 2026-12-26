extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var solo = preload("res://scripts/solo_infinite.gd")
	var draw = preload("res://scripts/piece_draw.gd")
	var tilt := Basis(Vector3.RIGHT, 0.6) * Basis(Vector3.BACK, -0.3)
	var recipe := {"shape":"Triangular antiprism", "scale":Vector3.ONE, "size":1.0,
		"angle":0.0, "basis":tilt, "band":2}
	for shape in solo.EXTRA:
		recipe.shape = shape
		assert(not draw.from_wire(draw.to_wire(recipe, 1, Vector3.ZERO), 1).is_empty())
	var rise = preload("res://main.tscn").instantiate()
	root.add_child(rise)
	rise.network_round = true
	rise.run.variant = 1
	rise.shared_mode_id = "coop_high_rise"
	rise.run.current = recipe
	rise.begin_shared([], "native:" + recipe.shape, true, self, true, 0)
	var first = rise.current_stackable
	var face = rise.Faces.preferred_axis(first)
	assert(first.global_basis.is_equal_approx(tilt * Basis(Quaternion(face, Vector3.UP))), "Orient the native support face")
	assert(not first.downloaded_model.has_meta("recipe"))
	assert(first.foundation, "Shared foundation must be identified before release")
	rise._on_piece_ground_contact(first)
	assert(not rise.game_over)
	var later = rise.create_stackable_object(false)
	rise._on_piece_ground_contact(later)
	assert(rise.game_over, "A non-foundation piece touching the platform ends the round")
	rise.queue_free()
	await process_frame
	var restored = preload("res://main.tscn").instantiate()
	root.add_child(restored)
	restored.network_round = true
	restored.run.variant = 1
	restored.shared_mode_id = "coop_high_rise"
	restored.run.current = {"shape":"Cube", "scale":Vector3.ONE, "size":1.0,
		"angle":0.0, "basis":Basis.IDENTITY, "band":2}
	var pose = restored._transform_to_dictionary(Transform3D(Basis.IDENTITY, Vector3(0, 1.35, 0)))
	restored.begin_shared([{"piece":"native:Cube", "pose":pose}], "native:Cube", true, self, true, 1)
	assert(restored.current_stackable.get_world_bounds(restored.current_stackable.global_transform).position.y > restored.stackable_objects[0].get_world_top_y(), "The next shared piece must spawn above the restored tower")
	var viewer = preload("res://frontend/multiplayer/arena.gd").new()
	viewer.game = restored
	viewer.phase = "playing"
	viewer.mode = "coop"
	viewer.revision = 2
	viewer.retry_at = Time.get_ticks_msec() + 100000
	restored.local_turn = false
	var original_held = restored.current_stackable.global_position
	var preview = restored._transform_to_dictionary(Transform3D(Basis.IDENTITY, original_held + Vector3(1, 0, 0)))
	viewer._receive({"event":"preview", "revision":2, "pose":preview})
	assert(restored.current_stackable.global_position.is_equal_approx(original_held), "Remote held movement should be smoothed over frames")
	viewer._process(0.04)
	assert(restored.current_stackable.global_position.x > original_held.x, "Remote held movement must approach its target")
	viewer._process(0.08)
	assert(restored.current_stackable.global_position.is_equal_approx(original_held + Vector3.RIGHT), "Remote motion must not be clipped by local input limits")
	restored.current_stackable.commit_drop()
	restored._on_piece_ground_contact(restored.current_stackable)
	assert(not restored.game_over, "A spectator contact must wait for the active player's result")
	var frame := [pose, restored._transform_to_dictionary(Transform3D(Basis.IDENTITY, Vector3(0, 4, 0)))]
	viewer._receive({"event":"fall_frame", "revision":2, "poses":frame})
	assert(viewer.follow_targets.size() == 2, "Spectators must follow the active player's physics frames")
	var before: float = restored.current_stackable.global_position.y
	viewer._process(0.04)
	assert(restored.current_stackable.global_position.y < before, "The spectator must move toward the received position")
	viewer.free()
	restored.queue_free()
	await process_frame
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.network_round = true
	game.run.variant = 2
	var goals := VBoxContainer.new()
	var hud = game.get_node("GameHUD")
	hud.add_child(goals)
	game.setup_control_guides(hud, goals, true)
	game.setup_control_guides(hud, goals, true)
	game.run.current = {"shape":"Cube", "scale":Vector3.ONE, "size":1.0, "angle":0.0,
		"basis":Basis.IDENTITY, "band":2, "offset":Vector3(0.65,0,-0.25)}
	game.begin_shared([], "native:Cube", true, self, true, 0)
	assert(game.best_label == null, "Shared games must not create the solo title and personal best HUD")
	var round_display = preload("res://frontend/multiplayer/round_hud.gd").new()
	game.shared_mode_id = "coop_stack_forge"
	var controller = preload("res://frontend/multiplayer/arena.gd").new()
	controller.mode = "coop"
	controller.pid = "a"
	round_display.setup(game,controller)
	var packet = {"turn":"a","settled_count":1,"best":275,"seconds":0,
		"players":[{"id":"a","name":"Alex","lives":1},{"id":"b","name":"Sam","lives":1}]}
	round_display.refresh(packet,packet.players[0])
	assert(round_display.detail.text == "1 piece", "A single settled piece must be singular")
	assert(not hud.get_node("InfiniteCount").visible and game.stats_label.text.contains("2.75"))
	packet.pending = true
	round_display.refresh(packet,packet.players[0])
	assert(round_display.detail.text == "1 piece", "Pending drops are not settled pieces")
	packet.settled_count = 2
	round_display.refresh(packet,packet.players[0])
	assert(round_display.detail.text == "2 pieces")
	round_display.mode = "survival"
	packet.pending = false
	packet.seconds = 3
	packet.turn = "b"
	packet.players[0].lives = 0
	round_display.refresh(packet,packet.players[0])
	assert("Eliminated" in round_display.status.text and "Sam" in round_display.status.text)
	assert(round_display.timer.text == "Auto-drop in 0:03")
	packet.seconds = 90
	packet.players = [
		{"id":"a","name":"Alex","count":1,"height":112,"peak":120,"best_count":2,"lives":1,"fallen":0},
		{"id":"b","name":"Sam","count":1,"height":125,"peak":125,"best_count":2,"lives":2,"fallen":0}]
	round_display.mode = "height"
	game.competitive = true
	round_display.refresh(packet,packet.players[0])
	assert("1 piece" in round_display.detail.text and "1 life" in round_display.detail.text)
	assert("1 piece" in round_display.standings.text and "2 lives" in round_display.standings.text)
	assert("Rank 2 / 2" in round_display.status.text and round_display.timer.text == "1:30")
	round_display.mode = "pieces"
	round_display.refresh(packet,packet.players[0])
	assert("2 pieces" in round_display.standings.text and "1 / 20" in round_display.detail.text)
	game.competitive = false
	controller.free()
	var opening = game.current_stackable
	assert(is_equal_approx(opening.position.x,0.65) and is_equal_approx(opening.position.z,-0.25), "Canonical shared displacement required")
	opening.apply_manual_transform(Transform3D(Basis.IDENTITY, Vector3(0,2,0)))
	opening.commit_drop()
	for tick in 160:
		await physics_frame
		if game.game_over or game.current_stackable != opening:
			push_error("A shared release must wait for the match controller")
			quit(1)
			return
	assert(opening.is_dropped and opening.has_contacted)
	game.queue_free()
	await process_frame
	print("Shared HUD and release passed")
	quit()
