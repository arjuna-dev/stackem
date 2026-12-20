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
		for i in count:
			board.current_asset = "native:Cube"
			var piece = board.create_stackable_object(false)
			piece.set_downloaded_model(board._native_model())
			piece.global_transform = Transform3D(Basis(Vector3.UP,i*0.07),Vector3(0,i*2.7+1.35,0))
			piece.sync_manual_transform()
			piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			piece.is_dropped = true
		await create_timer(0.35).timeout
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
		assert(recorder.Movie.write(path,recorder._frames(),recorder.resolution,recorder._rate())==OK)
		var avi = FileAccess.open(path,FileAccess.READ)
		avi.seek(32)
		assert(avi.get_32()==roundi(1000000.0/recorder.film_fps))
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
		recorder._construction()
		assert(recorder.cursor == 0 and recorder._frames()==recorder.frames)
		recorder._stop()
		board.queue_free()
		await process_frame
	quit()
