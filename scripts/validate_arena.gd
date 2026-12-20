extends SceneTree

# Use only with a separate test server and an isolated user directory.
var clients = []
var scores = []
var failures = 0


func _initialize() -> void:
	run.call_deferred()


func wait_until(condition: Callable, message: String, seconds := 6.0) -> void:
	var end = Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			push_error(message)
			failures += 1
			quit(1)
			return
		await process_frame


func capture(client, filename: String) -> void:
	var folder := OS.get_environment("STACKEM_CAPTURE")
	if folder.is_empty():
		return
	var vp = client.app.get_parent()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for frame in 5:
		await process_frame
		RenderingServer.force_draw(false)
	var image = vp.get_texture().get_image()
	image.save_png(folder.path_join(filename))
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await process_frame


func press_menu(menu, caption: String) -> void:
	for button in menu.body.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return
	push_error("Missing button " + caption)
	quit(1)


func run() -> void:
	var profile := OS.get_environment("STACKEM_TEST_PROFILE")
	if profile != "" and OS.get_user_data_dir().get_file() != profile:
		push_error("Expected an isolated test profile")
		quit(1)
		return
	if OS.get_environment("STACKEM_URL").is_empty():
		push_error("Set STACKEM_URL to a test server.")
		quit(1)
		return
	for i in (4 if "--rooms" in OS.get_cmdline_user_args() else 2):
		var vp = SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(1920,1080) if i==0 else Vector2i(1440,900)
		root.add_child(vp)
		var app = load("res://app.tscn").instantiate()
		vp.add_child(app)
		app.login.guest_button.pressed.emit()
		var client = app.arena
		client.nickname.text = "Tester" + str(i)
		client.transport.device_id = Crypto.new().generate_random_bytes(24).hex_encode()
		client.scores_received.connect(func(data): scores.assign(data.records))
		clients.append(client)
	var a = clients[0]
	var b = clients[1]
	a.check_button.pressed.emit()
	await wait_until(func():return a.check_button.text.begins_with("Server reachable"), "Connection test failed")
	print("Server reachable")
	if "--rooms" in OS.get_cmdline_user_args():
		await rooms()
		print("Room scenarios passed")
		for player in clients:
			player.app.audio_manager.stop_all()
		await create_timer(0.25).timeout
		quit(int(failures > 0))
		return
	var save = preload("res://scripts/infinite_save.gd")
	var menu = a.app.infinite_menu
	var buttons = a.app.menu.main_content.get_node("Infinite")
	for version in [1,2]:
		assert(not FileAccess.file_exists(save.slot(version)))
		var button = buttons.get_child(version-1)
		assert(button.text=="Infinite V%d" % version)
		button.pressed.emit()
		await process_frame
		await process_frame
		var solo = a.app.get_node("Main")
		assert(solo.run.variant==version)
		var first = solo.current_stackable
		var axis = solo.Faces.preferred_axis(first)
		first.apply_manual_transform(Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3.ZERO))
		solo._request_drop()
		await wait_until(func():return solo.current_stackable != first, "Missing random successor")
		assert(solo.stats_label.text == "HEIGHT  %.2f m" % (solo.best_height/100.0))
		await capture(a,"solo.png")
		solo.get_node("GameHUD/ExitButton").pressed.emit()
		assert(paused and menu.visible)
		press_menu(menu, "Save & Quit")
		await process_frame
		assert(not paused and FileAccess.file_exists(save.slot(version)))
	for version in [1,2]:
		buttons.get_child(version-1).pressed.emit()
		assert(menu.visible)
		press_menu(menu, "Continue")
		assert(not paused and not FileAccess.file_exists(save.slot(version)))
		var solo = a.app.get_node("Main")
		assert(solo.run.count == 1 and solo.run.variant == version)
		solo._fail_local_game("test")
		assert(a.config.get_value("infinite_v%d" % version,"last_height_cm")==solo.best_height)
		assert(a.config.get_value("user","pending",0)==0)
		a.app._exit_to_menu()
		await process_frame
	print("Both solo buttons, independent saves and local results passed")
	if "--solo-only" in OS.get_cmdline_user_args():
		quit()
		return
	for mode in [0]:
		a.app._open_online_mode(mode)
		b.app._open_online_mode(mode)
		await wait_until(func():return not a.host_button.disabled, "No limits")
		a.host_button.pressed.emit()
		await wait_until(func():return a.room!="","No room")
		b.code.text = a.room
		b.join_button.pressed.emit()
		await wait_until(func():return b.room==a.room,"Join failed")
		a.ready_button.pressed.emit()
		b.ready_button.pressed.emit()
		await wait_until(func():return not a.start_button.disabled,"Not ready")
		a.start_button.pressed.emit()
		await wait_until(func():return a.phase=="playing" and b.phase=="playing","Start failed")
		if mode in [0,3]:
			if mode == 0:
				a.game.get_node("GameHUD/PhysicsPanel/Controls/Friction").value = 0.65
				var opening = a.game.current_stackable
				opening.apply_manual_transform(Transform3D(Basis.IDENTITY, opening.position))
			a.game._request_drop()
			await wait_until(func():return a.revision==1 and b.revision==1, "Turn did not advance", 19.0)
			if not b.game.local_turn or a.game.current_asset != b.game.current_asset:
				push_error("Different shared boards")
				quit(1)
				return
			if mode == 0:
				for client in [a,b]:
					assert(is_equal_approx(client.game.stackable_objects[0].physics_material_override.friction,0.65))
				await capture(b,"coop-opening.png")
				for index in range(1, 13):
					var actor = a if a.game.local_turn else b
					var active = actor.game.current_stackable
					assert(active.piece_name != actor.game.stackable_objects[-2].piece_name)
					assert(a.game.current_stackable.global_transform.is_equal_approx(b.game.current_stackable.global_transform))
					var axis = actor.game.Faces.preferred_axis(active)
					active.apply_manual_transform(Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3.ZERO))
					actor.game._request_drop()
					await wait_until(func():return a.revision==index+1 and b.revision==index+1, "Coop did not advance", 18.0)
					print("Cooperative turn ", index+1, " settled")
				assert(a.game.anchored_count == 1 and b.game.run.count == 13)
				for client in [a,b]:
					for index in 13:
						assert(client.game.stackable_objects[index].freeze == (index == 0))
				assert(a.game.stats_label.text == b.game.stats_label.text)
				assert(a.game.stats_label.text == "HEIGHT  %.2f m" % (a.game.best_height/100.0))
				await capture(b,"coop.png")
				print("13 alternating cooperative placements, 12 active")
			var piece = b.game.current_stackable
			var tr = piece.global_transform
			if mode == 0:
				tr.basis = Basis(Vector3.RIGHT,deg_to_rad(47))
			tr.origin.x = 10
			piece.apply_manual_transform(tr)
			var final_height = b.game.best_height
			b.game._request_drop()
			if mode == 0:
				await wait_until(func():return a.phase=="finished" and b.phase=="finished", "Cooperative collapse failed", 20.0)
				assert(b.config.get_value("coop","last_height_cm") == final_height)
				assert("%.2f m" % (final_height/100.0) in b.heading.text)
		print("Room validated: ",a.mode)
		a.leave()
		b.leave()
		await create_timer(0.2).timeout
	for client in clients:
		client.app.audio_manager.stop_all()
	await create_timer(0.25).timeout
	print("Arena integration passed")
	quit()



func rooms():
	var a = clients[0]
	var b = clients[1]
	a.app.menu.main_content.get_node("Multiplayer").pressed.emit()
	await capture(a,"multiplayer.png")
	var specs = [[1,2],[1,3],[1,4],[2,3],[3,3],[0,2]]
	for spec in specs:
		var mode = spec[0]
		var group = clients.slice(0,spec[1])
		for player in group:
			player.app._open_online_mode(mode)
		await wait_until(func():return not a.host_button.disabled,"limits")
		a.capacity.select(a.capacity.get_item_index(group.size()))
		a.host_button.pressed.emit()
		await wait_until(func():return a.room!="","host")
		for player in group.slice(1):
			player.code.text = a.room
			player.join_button.pressed.emit()
			await wait_until(func():return player.room==a.room,"join")
		for player in group:
			player.ready_button.pressed.emit()
		await wait_until(func():return not a.start_button.disabled,"readiness")
		a.start_button.pressed.emit()
		await wait_until(func():return group.all(func(p):return p.phase=="playing"),"start")
		await create_timer(0.4).timeout
		if mode in [1,2]:
			var race = a.game.terrain
			assert(a.game.piece_queue == b.game.piece_queue)
			assert(race.view.models.size()==(group.size()-1)*a.game.piece_queue.size())
			assert(race.view.models.values()[0].find_children("*","CollisionObject3D",true,false).is_empty())
			assert(race.view.frames.has(b.pid))
			var prior_frame = race.view.frames[b.pid]
			race.view.receive({"owner":b.pid,"frame":prior_frame-1,"changes":[]})
			assert(prior_frame == race.view.frames[b.pid])
			if mode == 1:
				assert(race.waiting.size()==20)
				for i in 20:
					assert(a.game.stackable_objects[i].position == b.game.stackable_objects[i].position)
				race.select(a.game.stackable_objects[7])
				await wait_until(func():return not race.lifting,"lift")
			else:
				assert(a.game.current_stackable.global_transform.is_equal_approx(b.game.current_stackable.global_transform))
			assert(a.game.current_stackable and a.game.current_stackable.input_enabled)
			await capture(a,a.mode+"-hud.png")
			a.hud.overview.pressed.emit()
			await capture(a,a.mode+"-arena-"+str(group.size())+".png")
			a.hud.overview.pressed.emit()
			var piece = a.game.current_stackable
			var axis = a.game.Faces.preferred_axis(piece)
			piece.global_transform = Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(9,3,0))
			piece.sync_manual_transform()
			a.game._request_drop()
			await wait_until(func():return not race.busy and not race.waiting_ack and race.fallen.size()==1,"miss")
			assert(a.game.current_stackable == null)
			assert("2 lives" in a.hud.detail.text)
			assert(race.waiting.has(piece))
			race.select(piece)
			await wait_until(func():return not race.lifting,"recovery")
			assert(a.game.current_stackable==piece)
			piece.global_transform = Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,3,0))
			piece.sync_manual_transform()
			a.game._request_drop()
			await wait_until(func():return "1" in a.hud.detail.text.left(1),"restack",6)
			assert(race.fallen.is_empty())
			if mode == 2:
				assert(a.game.stackable_objects.size()==2 and b.game.stackable_objects.size()==1)
				var pending = a.game.current_stackable
				# Topple the foundation after the successor is already held.
				piece.sleeping = false
				piece.apply_central_impulse(Vector3.RIGHT*piece.mass*11)
				await wait_until(func():return not race.busy and not race.waiting_ack and race.fallen.has(piece),"delayed collapse",10)
				assert(race.parked == pending and not pending.visible and not a.game.current_stackable)
				race.select(piece)
				await wait_until(func():return not race.lifting,"second recovery")
				piece.global_transform = Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,3,0))
				piece.sync_manual_transform()
				a.game._request_drop()
				await wait_until(func():return not race.waiting_ack and a.game.current_stackable==pending,"parked piece",8)
				assert(pending.visible and a.game.stackable_objects.size()==2)
				assert("1 life" in a.hud.detail.text)
			else:
				assert(a.game.stackable_objects.size()==20)
		else:
			await capture(a,a.mode+"-hud.png")
			var opening = a.game.current_stackable
			var axis = a.game.Faces.preferred_axis(opening)
			opening.apply_manual_transform(Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,4,0)))
			a.game._request_drop()
			await wait_until(func():return a.revision==1 and b.revision==1,"first turn",18)
			assert(b.game.local_turn)
			var before = b.game.stackable_objects[0].global_transform
			b.game.current_stackable.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(12,5,0)))
			b.game._request_drop()
			if mode==3:
				await wait_until(func():return group.all(func(p):return p.revision==2),"restore",10)
				await create_timer(0.15).timeout
				for player in group:
					assert(player.game.stackable_objects.size()==2)
					assert(player.game.stackable_objects[0].global_transform.is_equal_approx(before))
				assert(group[2].game.local_turn)
				var last = group[2].game
				last.current_stackable.apply_manual_transform(Transform3D(Basis.IDENTITY,Vector3(-12,5,0)))
				last._request_drop()
				await wait_until(func():return group.all(func(p):return p.phase=="finished"),"last survivor",10)
				for player in group:
					assert("Winner: Tester0" in player.heading.text)
					if DisplayServer.get_name() != "headless":
						assert(player.recording.watch.text == "Watch collapse")
			else:
				await wait_until(func():return a.phase=="finished","coop loss",10)
		print("PASS Godot ",a.mode," with ",group.size()," clients")
		for player in group:
			player.leave()
		await create_timer(0.3).timeout
