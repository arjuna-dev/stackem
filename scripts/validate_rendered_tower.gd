extends SceneTree

# Use a disposable gameplay.py profile. Exercise the real input paths for the
# drop and the power, then orbit far enough to inspect every side of the sky.
var output := OS.get_environment("STACKEM_CAPTURE")


func _initialize():
	var profile := OS.get_environment("STACKEM_TEST_PROFILE")
	if profile.is_empty() or OS.get_user_data_dir().get_file() != profile or output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Run the tower renderer with a disposable profile and capture directory.")
		quit(1)
		return
	create_timer(120).timeout.connect(func(): quit(1))
	run.call_deferred()


func capture(label: String):
	for i in 4:
		await process_frame
	RenderingServer.force_draw(false)
	var image = root.get_texture().get_image()
	assert(image and not image.is_empty())
	assert(image.save_png(output.path_join(label + ".png")) == OK)


func drop():
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.physical_keycode = KEY_SPACE
		event.pressed = down
		Input.parse_input_event(event)
		await physics_frame
		await physics_frame


func click(button: Button):
	assert(button.is_visible_in_tree() and not button.disabled)
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	await process_frame
	assert(root.gui_get_hovered_control() == button)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event,true)
		await process_frame


func run():
	var inventory = root.get_node("Cosmetics")
	for tag in ["default", "spectrum", "galaxy", "cosmic"]:
		var cosmic: bool = tag in ["galaxy", "cosmic"]
		var spectrum: bool = tag in ["spectrum", "cosmic"]
		inventory.equipped.theme = "cosmic_obsidian" if cosmic else "default"
		inventory.equipped.blocks = "obsidian_spectrum" if spectrum else "default"
		var board = preload("res://main.tscn").instantiate()
		root.add_child(board)
		board.run.variant = 2
		board.run.rng.seed = 1337
		for shape in ["Cube","Cylinder","Sphere","Bridge"]:
			board.run.challenge_pieces.append({"shape":shape,"scale":Vector3.ONE,"size":1.0,
				"basis":Basis.IDENTITY, "angle":0.0, "band":2})
		board.run.current = board.run.challenge_pieces[0]
		board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
		await create_timer(0.4).timeout
		await capture(tag + "-initial")
		for count in [1, 2]:
			var piece = board.current_stackable
			# Align over the last drop, then release through the same Space key
			# handler a player uses. Let Jolt settle each body before proceeding.
			var pose: Transform3D = piece.global_transform
			pose.origin.x = 0.0
			pose.origin.z = 0.0
			for step in 12:
				if piece.global_position.distance_to(pose.origin) < 0.002:
					break
				piece.apply_manual_transform(pose)
				await physics_frame
			assert(piece.global_position.distance_to(pose.origin) < 0.002)
			await drop()
			for i in 600:
				if board.run.count == count and not board.lock_button.disabled:
					break
				await physics_frame
			assert(board.run.count == count and not board.game_over)
		board.camera.pitch = -12
		board.camera.current_yaw = 24
		board.camera.target_yaw = 24
		board.camera.size = 14
		await capture(tag + "-tower")
		await click(board.lock_button)
		assert(board.stackable_objects[0].has_meta("power_locked"))
		await capture(tag + "-locked")
		if tag == "cosmic":
			board.camera.size = 46
			for yaw in [0,90,180,270]:
				board.camera.current_yaw = yaw
				board.camera.target_yaw = yaw
				await capture("galaxy-" + str(yaw))
		board.queue_free()
		await process_frame
	print("Rendered tower styles and locked both finishes")
	quit()
