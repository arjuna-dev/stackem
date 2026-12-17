extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for settings in [[0.0, 0.05], [0.1, 0.05], [0.1, 0.45]]:
		var game = load("res://main.tscn").instantiate()
		root.add_child(game)
		game.start_local_game("free_stack", 0, 0, ["native:star prism", "native:Cube"])
		var controls = game.get_node("GameHUD/PhysicsPanel/Controls")
		controls.get_node("Bounce").value = settings[0]
		controls.get_node("AngularDamp").value = settings[1]
		var star = game.current_stackable
		await physics_frame
		var parts = 0
		for child in star.get_children():
			if child is CollisionShape3D and not child.disabled:
				parts += 1
		if parts != 6:
			push_error("Expected one core and five tips")
			quit(1)
			return
		game._request_drop()
		for frame in 360:
			await physics_frame
		var angle = absf(star.rotation_degrees.z)
		print("Bounce and angular damping ", settings, " settled angle ", angle)
		if absf(angle - 36.0) > 2.0 or not star.has_contacted:
			push_error("Star did not settle on two tips")
			quit(1)
			return
		game.queue_free()
		await process_frame
	quit()
