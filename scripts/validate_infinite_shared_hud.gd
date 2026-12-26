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
