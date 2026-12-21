extends SceneTree

var viewport: SubViewport


func _initialize():
	create_timer(180.0).timeout.connect(func(): quit(1))
	run.call_deferred()


func press(button):
	assert(button.is_visible_in_tree() and button.can_process() and not button.disabled)
	button.pressed.emit()
	await process_frame
	await process_frame


func result(board, won):
	for tick in 600:
		if board.game_over:
			break
		await physics_frame
	var panel = board.get_node("GameHUD/ResultPanel")
	assert(paused and panel.is_visible_in_tree() and board.campaign_completed == won)
	assert(not board.terrain.status.is_visible_in_tree())
	# A covered window can stop drawing while the results pause physics.
	for frame in 3:
		await process_frame
		RenderingServer.force_draw(false)
	var image = viewport.get_texture().get_image()
	assert(image and not image.is_empty())
	var filename = "victory.png" if won else "loss%d.png" % board.campaign_level_number
	assert(image.save_png(OS.get_environment("STACKEM_CAPTURE").path_join(filename)) == OK)
	var content = panel.get_node("Content")
	assert(content.get_node("Title").text == ("Level Complete" if won else "Level Failed"))
	if won:
		assert(board.replay.watch == null and board.replay.movie_button == null)
		assert(board.replay.actions.get_child(0).text == "Save screenshot")
	else:
		assert(board.replay.watch.is_visible_in_tree() and board.replay.watch.text == "Watch collapse")
	for child in content.get_children():
		if child is Button and child.visible:
			assert(viewport.get_visible_rect().encloses(child.get_global_rect()))
	return content


# Run in the temporary project created by gameplay.py. Winning writes progress.
func run():
	if OS.get_user_data_dir().get_file() != OS.get_environment("STACKEM_TEST_PROFILE"):
		push_error("Expected an isolated test profile")
		quit(1)
		return
	var app = preload("res://app.tscn").instantiate()
	viewport = SubViewport.new()
	viewport.size = Vector2i(1440, 900)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(app)
	await process_frame
	await press(app.login.guest_button)
	await press(app.menu.main_content.get_node("Campaign"))
	await press(app.menu.level_list.get_child(9))
	var board = app.get_node("Main")
	while not board.can_process():
		await process_frame
	assert(app.campaign_level == 9)
	Input.action_press("move_right")
	for i in 100:
		await physics_frame
	Input.action_release("move_right")
	RenderingServer.force_draw(false)
	board._request_drop()
	var loss = await result(board, false)
	assert(app.completed_campaign_levels.is_empty())
	await press(loss.get_node("Restart"))
	board = app.get_node("Main")
	while not board.can_process():
		await process_frame
	assert(not paused and not board.game_over and board.dropped_count == 0 and app.campaign_level == 9)
	for action in ["move_left", "move_back"]:
		Input.action_press(action)
		for i in (40 if action == "move_left" else 20):
			await physics_frame
		Input.action_release(action)
	RenderingServer.force_draw(false)
	board._request_drop()
	var win = await result(board, true)
	assert(app.completed_campaign_levels.has(app.Levels.level(9).id))
	for child in win.get_children():
		if child is Button and child.text == "Next Level":
			await press(child)
			break
	assert(not paused and app.campaign_level == 10)
	board = app.get_node("Main")
	while not board.can_process():
		await process_frame
	RenderingServer.force_draw(false)
	board._request_drop()
	var again = await result(board, false)
	await press(again.get_node("Menu"))
	assert(not paused and app.menu.level_list.is_visible_in_tree() and not app.has_node("Main"))
	app.audio_manager.stop_all()
	await create_timer(0.25).timeout
	print("Campaign navigation passed")
	quit()
