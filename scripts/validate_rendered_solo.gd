extends SceneTree

# Native rendering sweep. A private profile protects players' saves and settings.
var app
var window_size := Vector2i.ZERO
var output := OS.get_environment("STACKEM_CAPTURE")
var failed := false


func _initialize():
	var size := OS.get_cmdline_user_args()
	if size.size() == 2:
		window_size = Vector2i(size[0].to_int(), size[1].to_int())
	if window_size.x < 640 or window_size.y < 480:
		push_error("Pass the rendered viewport size after --, for example -- 1280 720.")
		quit(1)
		return
	var profile := OS.get_environment("STACKEM_TEST_PROFILE")
	if profile.is_empty() or OS.get_user_data_dir().get_file() != profile or output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Run this rendered validator with a disposable profile and a capture directory.")
		quit(1)
		return
	create_timer(180.0).timeout.connect(func(): quit(1))
	run.call_deferred()


func idle(n := 4):
	for i in n:
		await process_frame


func tap(control: Control):
	await idle()
	assert(control and control.is_visible_in_tree() and not control.disabled)
	var point := control.get_global_rect().get_center()
	assert(root.get_visible_rect().has_point(point), "Offscreen click: " + control.text)
	var move = InputEventMouseMotion.new()
	move.position = point
	# Send the entire click before the native pointer can interrupt it.
	root.push_input(move,true)
	var hit := root.gui_get_hovered_control()
	assert(hit == control, "Blocked: " + control.text)
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event,true)
	await idle()


func key(code: Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)
		await process_frame
	await idle()


func menu_action(caption: String):
	for item in app.infinite_menu.body.get_children():
		if item is Button and item.text == caption and item.is_visible_in_tree():
			await tap(item)
			return
	assert(false, "Action missing: " + caption)


# Corner captions span 700 logical pixels. Reserve the actual text width
# when a line is aligned away from the centre power controls.
func painted_bounds(control: Control) -> Rect2:
	var rect = control.get_global_rect()
	if not control is Label or control.autowrap_mode != TextServer.AUTOWRAP_OFF or control.get_line_count() > 1:
		return rect
	var font := control.get_theme_font("font")
	var width := font.get_string_size(control.text,HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x
	var padding: float = maxf(rect.size.x - width,0.0)
	if control.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		rect.position.x += padding
	elif control.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		rect.position.x += padding / 2
	rect.size.x = width
	return rect


func inspect_game(tag: String):
	assert(app.has_node("Main"), "No game after clicking " + tag)
	var game = app.get_node("Main")
	for frame in 300:
		if game.can_process() and (game.local_mode == "campaign" or is_instance_valid(game.current_stackable)):
			break
		await process_frame
	await idle(8)
	assert(game.can_process() and not game.game_over, "Round did not start")
	var hud = game.get_node("GameHUD")
	var bounds = root.get_visible_rect()
	var drawn := []
	var messages := PackedStringArray()
	var controls = hud.find_children("*", "Control", true, false)
	controls.append_array(game.get_node("DesktopUI").find_children("*", "Label", true, false))
	for control in controls:
		if not control.is_visible_in_tree() or not (control is Label or control is Button) or control.text.strip_edges().is_empty():
			continue
		var rect = painted_bounds(control)
		var description = control.text.replace(String.chr(10)," / ")
		messages.append(description)
		if not bounds.grow(1).encloses(rect):
			print("OUTSIDE ",tag," ",description," ",rect," ",bounds)
			failed = true
		for other in drawn:
			if rect.grow(-1.0).intersects(painted_bounds(other).grow(-1.0)):
				print("COLLISION ",tag," ",description," ",rect," with ",other.text," ",painted_bounds(other))
				failed = true
		drawn.append(control)
	print("HUD ",tag," ",bounds.size," ", " | ".join(messages))
	assert(hud.get_node("ExitButton").is_visible_in_tree())
	if game.local_mode == "campaign":
		assert(game.campaign_level_name in " ".join(messages) and game.terrain.status.text.contains("released"))
		assert(not game.stats_label.is_visible_in_tree() and not game.best_label)
	else:
		assert(game.best_label.is_visible_in_tree() and game.best_label.text.contains("Personal best"))
		assert(hud.get_node("InfiniteCount").text == "0 pieces")
	RenderingServer.force_draw(false)
	var image = root.get_texture().get_image()
	assert(image and not image.is_empty())
	var name := "solo-%dx%d-%s.png" % [window_size.x,window_size.y,tag]
	var error := image.save_png(output.path_join(name))
	assert(error == OK, "Saving failed: " + name)
	if game.local_mode == "infinite" and game.run.variant == 2:
		await tap(game.glue_button)
		assert(game.glue_armed)
		await tap(game.glue_button)
		assert(not game.glue_armed)
	await key(KEY_P)
	assert(paused and app.infinite_menu.visible, "Keyboard pause failed")
	var command := "Level Select" if game.local_mode == "campaign" else "Main Menu"
	await menu_action(command)
	assert(app.infinite_menu.body.get_child(0).text == "Leave attempt?")
	await menu_action(command)
	await idle(8)
	assert(not paused and not app.has_node("Main"), "Exit did not return to the menu")


func run():
	app = preload("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	root.mode = Window.MODE_WINDOWED
	root.size = window_size
	await idle()
	assert(root.size == window_size)
	print("Rendered window ",root.size," HUD ",root.get_visible_rect().size)
	await tap(app.login.guest_button)
	var menu = app.menu
	await tap(menu.main_content.get_node("Campaign"))
	for i in app.Levels.LEVELS.size():
		assert(menu.level_list.is_visible_in_tree())
		for step in i:
			await key(KEY_DOWN)
		var button = menu.level_list.get_child(i)
		assert(button.has_focus(), "Keyboard selection did not reach " + button.text)
		await tap(button)
		assert(app.campaign_level == i)
		await inspect_game("level%02d" % (i+1))
	await tap(menu.level_content.get_node("Back"))
	for i in 2:
		await tap(menu.main_content.get_node("Infinite").get_child(i))
		await inspect_game("solo%d" % (i+1))
	app.audio_manager.stop_all()
	app.queue_free()
	await create_timer(0.3).timeout
	if not failed:
		print("Rendered all 12 campaign boards and both solo modes")
	quit(int(failed))
