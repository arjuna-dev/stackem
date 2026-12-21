extends SceneTree

func _initialize():
	run.call_deferred()


func run():
	var empty = preload("res://scripts/collapse_film.gd").new()
	assert(not empty.mark() and not empty.build(root,Vector2i(640,360)))
	if DisplayServer.get_name() == "headless":
		quit()
		return
	for count in [2,32]:
		var board = preload("res://main.tscn").instantiate()
		root.add_child(board)
		board.run.variant = 1
		board.start_local_game("infinite")
		board.current_stackable.position.x = -20
		board.current_stackable.sync_manual_transform()
		var recorder = board.replay
		var film = recorder.film
		var y := 0.0
		for i in count:
			board.current_asset = "native:Cube" if i%3 != 1 else "native:Hexagonal prism"
			var piece = board.create_stackable_object(false)
			piece.set_downloaded_model(board._native_model())
			var basis := Basis(Vector3.UP, i*0.07)
			piece.global_transform = Transform3D(basis, Vector3.UP * (y - piece.bottom_offset(basis)))
			y = piece.get_world_top_y()
			piece.get_node("RayCast3D").hide()
			piece.sync_manual_transform()
			piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			piece.is_dropped = true
		await create_timer(0.35).timeout
		await compare_view(board, count)
		var top = board.stackable_objects.back()
		var original = top.global_transform
		top.freeze = false
		top.linear_velocity = Vector3(8,1,0)
		top.angular_velocity = Vector3(0.1,0.8,1.0)
		await create_timer(0.6).timeout
		var at_loss = top.global_transform
		board._fail_local_game("Replay test")
		assert(recorder.watch.text=="Watch collapse")
		assert(film.tracks.size()==count)
		var track = film.tracks[count]
		assert(track.poses.front().is_equal_approx(original))
		assert(track.poses.back().is_equal_approx(at_loss))
		assert(not original.is_equal_approx(at_loss))
		recorder.watch.pressed.emit()
		await create_timer(0.1).timeout
		while recorder.rendering:
			await create_timer(0.5).timeout
			assert(recorder.cinema.size() < 700)
		assert(recorder.cinematic)
		assert(film.pose_at(track,film.start).is_equal_approx(original))
		assert(film.pose_at(track,film.trigger).is_equal_approx(at_loss))
		assert(absf(recorder.cinema.size()/recorder.film_fps-film.duration) < 0.05)
		assert(film.rise <= 8.0)
		var folder = OS.get_environment("STACKEM_CAPTURE")
		if folder:
			for t in [0.0,film.rise,film.rise+1.6,film.duration-0.1]:
				var image := Image.new()
				assert(image.load_jpg_from_buffer(recorder.cinema[int(t*recorder.film_fps)]) == OK)
				image.save_png(folder.path_join("collapse-%d-%.1f.png"%[count,t]))
		var path = OS.get_temp_dir().path_join("stack-cinema-%d.avi" % OS.get_process_id())
		assert(recorder.Movie.write(path,recorder._frames(),recorder._video_size(),recorder._rate())==OK)
		var avi = FileAccess.open(path,FileAccess.READ)
		avi.seek(32)
		assert(avi.get_32()==roundi(1000000.0/recorder.film_fps))
		avi.seek(64)
		assert(Vector2i(avi.get_32(), avi.get_32()) == film.render_size)
		var first := Image.new()
		assert(first.load_jpg_from_buffer(recorder.cinema[0]) == OK and first.get_size() == film.render_size)
		# Every AVI image must be the corresponding cinematic frame, in
		# order, at the original timing, without the construction HUD.
		avi.seek(224)
		for jpeg in recorder.cinema:
			assert(avi.get_buffer(4).get_string_from_ascii()=="00dc")
			assert(avi.get_32()==jpeg.size())
			assert(avi.get_buffer(jpeg.size())==jpeg)
			if jpeg.size()%2:
				avi.get_8()
		assert(avi.get_buffer(4).get_string_from_ascii()=="idx1")
		assert(avi.get_32()==recorder.cinema.size()*16)
		avi.close()
		DirAccess.remove_absolute(path)
		print("PASS cinematic ",count," pieces ",recorder.cinema.size()," frames ",film.duration," s")
		assert(recorder.cursor >= 0 and recorder.viewer.is_visible_in_tree())
		recorder._process(film.duration+0.1)
		assert(recorder.cursor == -1)
		await process_frame
		assert(recorder.actions.get_child_count() == 2)
		recorder.watch.pressed.emit()
		assert(recorder.cursor == 0 and recorder._frames()==recorder.cinema)
		assert(recorder._video_size() == film.render_size)
		recorder._stop()
		board.queue_free()
		await process_frame
	print("Replay playback passed")
	quit()


# Freeze only the test camera. Compare the same tower in the real board and
# the isolated replay viewport before introducing any collapse motion.
func compare_view(board, count: int) -> void:
	var film = preload("res://scripts/collapse_film.gd").new()
	film.attach(board)
	film.tick(0.25)
	var size := Vector2i(root.get_texture().get_size())
	var marked = film.mark()
	var built = film.build(root, size)
	assert(marked and built)
	for child in board.get_children():
		if child is CanvasLayer:
			child.hide()
	board.current_stackable.hide()
	if board.camera.focus_tween:
		board.camera.focus_tween.kill()
	board.camera.set_process(false)
	board.camera.set_physics_process(false)
	for view in ["base","reveal"]:
		film.seek(0.0 if view == "base" else film.rise + 1.6)
		# Use a gameplay orbit distance for a close-up with visible shadows.
		assert(film.camera.projection == board.camera.projection and film.camera.fov == board.camera.fov)
		assert(film.camera.get_script() == null)
		assert(film.camera.get_world_3d().environment == board.get_world_3d().environment)
		assert(film.viewport.find_children("*","PhysicsBody3D",true,false).is_empty())
		if view == "base":
			film.camera.position = Vector3(0, 2.4, 0) + Vector3(0.6,0.48,1).normalized()*7.5
			film.camera.look_at(Vector3(0,2.4,0))
			film.camera.size = 10
		else:
			var center = film.full.get_center()
			film.camera.position = center + Vector3(0.84,0.24,1).normalized()*maxf(8.0,film.full.size.length())
			film.camera.look_at(center)
		board.camera.global_transform = film.camera.global_transform
		board.camera.size = film.camera.size
		board.camera.far = film.camera.far
		for i in 4:
			await process_frame
			RenderingServer.force_draw(false)
		var live = root.get_texture().get_image()
		var replay = film.viewport.get_texture().get_image()
		live.convert(Image.FORMAT_RGB8)
		replay.convert(Image.FORMAT_RGB8)
		var folder = OS.get_environment("STACKEM_CAPTURE")
		if folder:
			live.save_png(folder.path_join("game-%d-%s.png"%[count,view]))
			replay.save_png(folder.path_join("film-%d-%s.png"%[count,view]))
		var metrics = live.compute_image_metrics(replay, false)
		print("Fidelity ",count," ",view," ",size," ",metrics)
		assert(metrics.mean < 1.0)
	film.viewport.queue_free()
	board.get_node("GameHUD").show()
	board.get_node("DesktopUI").show()
	board.replay.show()
	board.current_stackable.show()
	board.camera.set_process(true)
	board.camera.set_physics_process(true)
