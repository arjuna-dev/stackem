extends SceneTree

const Prefs = preload("res://scripts/player_settings.gd")
const Restricted = preload("res://scripts/playtest.gd")
const Levels = preload("res://game_levels.gd")
const Memory = preload("res://scripts/validate_infinite_live.gd").MemoryArena
var failed := false


func _initialize():
	run.call_deferred()


func check(ok, reason):
	if not ok:
		failed = true
		push_error(reason)


func key(code):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func press(container, caption):
	for button in container.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree():
			button.grab_focus()
			key(KEY_ENTER)
			return
	check(false, "Missing " + caption)


func run():
	Prefs.path = OS.get_temp_dir().path_join("stackem-prefs-%d.cfg" % OS.get_process_id())
	Prefs.restore()
	check(Prefs.factor("orbit") == 1 and Prefs.factor("music") == 1, "Defaults")
	Prefs.update("orbit", 999)
	Prefs.update("master", -2)
	Prefs.update("music", "corrupt")
	Prefs.update("physics", 200)
	check(Prefs.factor("orbit") == 2 and Prefs.factor("master") == 0 and Prefs.factor("music") == 1 and not Prefs.values.has("physics"), "Preference validation")
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = Memory.new()
	app.campaign_save_path = Prefs.path + ".campaign"
	root.add_child(app)
	var restricted := Restricted.restricted()
	check(restricted == ("--playtesting" in OS.get_cmdline_user_args()), "Build mode")
	check(app.login.get_node("Layout/Card/Content/DeveloperToggle").visible != restricted, "Developer sign-in")
	app._enter_game("")
	await process_frame
	var menu = app.infinite_menu
	var body = menu.body
	press(app.menu.main_content, "Settings")
	await process_frame
	await process_frame
	check(body.size.y < 1030 and body.get_global_rect().position.y >= 0, "Settings fit " + str(body.size))
	check(app.menu.gizmo.is_visible_in_tree(), "Mouse controls")
	check(root.gui_get_focus_owner() is HSlider, "First slider focus")
	var toggle = body.find_child("ShowPhysics", true, false)
	check(toggle != null and not toggle.button_pressed, "Physics controls default to hidden")
	if toggle:
		toggle.button_pressed = true
	key(KEY_LEFT)
	check(Prefs.values.master == 99, "Keyboard slider")
	root.gui_get_focus_owner().value = 0
	check(AudioServer.is_bus_mute(0), "Master mute")
	root.gui_get_focus_owner().value = 99
	key(KEY_DOWN)
	check(root.gui_get_focus_owner().name == "music", "Down to music")
	body.find_child("music",true,false).value = 0
	var audio = app.audio_manager
	check(audio.music_player.volume_db < -80 and audio.sfx_players[0].volume_db == -7, "Independent music")
	body.find_child("effects",true,false).value = 50
	body.find_child("orbit",true,false).value = 150
	body.find_child("pan",true,false).value = 25
	body.find_child("zoom",true,false).value = 50
	Prefs.values.clear()
	Prefs.restore()
	check(Prefs.values.get("show_physics", false), "Physics preference persisted")
	check(Prefs.values.orbit == 150 and Prefs.values.music == 0 and Prefs.values.effects == 50 and audio.sfx_players[0].volume_db < -12, "Persistence")
	check(menu.screen_toggle.button_pressed == app.is_fullscreen(), "Fullscreen sync")
	key(KEY_ESCAPE)
	check(not paused and app.menu.visible, "Settings back")
	for version in [1,2]:
		app.infinite_menu.variant = version
		app.arena.config.set_value("infinite_v%d" % version, "best_height_cm", 2200)
		app.menu.gizmo.set_pressed_no_signal(version == 1)
		app._start_local_game()
		await process_frame
		await process_frame
		var board = app.get_node("Main")
		check(is_instance_valid(board.current_stackable.transform_gizmo) == (version == 1), "Mouse handles follow preference")
		var hud = board.get_node("GameHUD")
		var controls = hud.get_node("PhysicsPanel/Controls")
		check(hud.get_node("PhysicsPanel").visible == (version == 1), "Physics visibility follows preference")
		check(is_equal_approx(board.current_stackable.physics_material_override.friction, 0.45), "Solo default")
		controls.get_node("Friction").value = 0.1
		board._apply_active_piece_physics()
		check(is_equal_approx(board.current_stackable.physics_material_override.friction, 0.1), "Physics adjustment")
		board.run.restore_body(board, board.run.record(board.current_stackable))
		var restored = board.stackable_objects.pop_back()
		check(is_equal_approx(restored.physics_material_override.friction, 0.1), "Saved friction")
		restored.queue_free()
		check("22.00" in board.best_label.text and board.current_caption.visible, "HUD data")
		check(not board.stats_label.get_rect().intersects(hud.get_node("InfiniteCount").get_rect()), "Score layout")
		var camera = board.camera
		camera._orbit(Vector2(10,0))
		check(is_equal_approx(camera.current_yaw, -10 * camera.mouse_orbit_sensitivity * Prefs.factor("orbit")), "Orbit")
		camera._pan(Vector2(10,0))
		check(is_equal_approx(camera.focus_offset.length(), 10 * camera.mouse_pan_sensitivity * camera.size * Prefs.factor("pan")), "Pan")
		var wheel := InputEventMouseButton.new()
		wheel.pressed = true
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		var before = camera.size
		camera._unhandled_input(wheel)
		check(is_equal_approx(camera.size - before, camera.zoom_step * Prefs.factor("zoom")), "Zoom")
		key(KEY_P)
		press(body, "Settings")
		press(body, "Show active piece physics controls")
		check(hud.get_node("PhysicsPanel").visible == (version == 2), "Pause toggle")
		press(body, "Restore Default Settings")
		check(not hud.get_node("PhysicsPanel").visible, "Reset hides physics")
		check(Prefs.factor("pan") == 1 and audio.music_player.volume_db == -14 and audio.sfx_players[0].volume_db == -7, "Reset")
		press(body, "Back")
		check(paused and menu.pause_page, "Return to pause")
		press(body, "Main Menu")
		check(root.gui_get_focus_owner().text == "Cancel", "Safe confirmation")
		key(KEY_ESCAPE)
		press(body, "Main Menu")
		press(body, "Main Menu")
		await process_frame
		check(not paused and app.menu.visible and not app.has_node("Main"), "Solo exit")
	for index in [0, 6]:
		app._start_campaign_level(index, Levels.level(index).pieces)
		await process_frame
		await process_frame
		var board = app.get_node("Main")
		board.terrain.select(board.stackable_objects[0])
		check(is_equal_approx(board.current_stackable.physics_material_override.friction, 0.75 if index == 6 else 0.45), "Campaign default")
		key(KEY_P)
		press(body, "Settings")
		press(body, "Show active piece physics controls")
		check(board.get_node("GameHUD/PhysicsPanel").visible, "Campaign physics")
		press(body, "Show active piece physics controls")
		key(KEY_ESCAPE)
		check(paused and menu.pause_page, "Level pause")
		press(body, "Resume")
		board.terrain.finish(index == 0, "Test")
		press(board.get_node("GameHUD/ResultPanel"), "Main Menu")
		await process_frame
		check(app.menu.main_content.visible and not paused and app.completed_campaign_levels.has(Levels.level(0).id), "Campaign result and progress")
	audio.stop_all()
	app.queue_free()
	# Give the mixer thread real time to release Ogg playback at fixed FPS.
	OS.delay_msec(150)
	await process_frame
	DirAccess.remove_absolute(Prefs.path)
	DirAccess.remove_absolute(Prefs.path + ".campaign")
	print("Settings, restrictions and navigation checked. Restricted = ", restricted)
	quit(int(failed))
