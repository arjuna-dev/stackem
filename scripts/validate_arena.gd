extends SceneTree

# Use only with a separate test server and an isolated user directory.
var clients = []
var scores = []
var failures = 0
var mouse_viewport: SubViewport


class StyledClient extends "res://frontend/multiplayer/arena.gd":
	var cosmic := false

	func _new_game() -> void:
		# Models in this test share one process. Apply each client's local
		# choices only while its board reads its inventory at startup.
		var inventory = get_node("/root/Cosmetics")
		var original: Dictionary = inventory.equipped
		inventory.equipped = original.duplicate()
		inventory.equipped.theme = "cosmic_obsidian" if cosmic else "default"
		inventory.equipped.blocks = "obsidian_spectrum" if cosmic else "default"
		super()
		inventory.equipped = original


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
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if "--clocks" in OS.get_cmdline_user_args() else SubViewport.UPDATE_DISABLED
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
	if "--rooms" in OS.get_cmdline_user_args():
		await check_controlled_impact()
		if "--impact" in OS.get_cmdline_user_args():
			quit()
			return
	for i in (4 if "--rooms" in OS.get_cmdline_user_args() else 2):
		var vp = SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(1920,1080) if i==0 else Vector2i(1440,900)
		root.add_child(vp)
		var app = load("res://app.tscn").instantiate()
		app.arena.free()
		var client := StyledClient.new()
		client.cosmic = i == 1
		app.arena = client
		vp.add_child(app)
		client.transport.device_id = Crypto.new().generate_random_bytes(24).hex_encode()
		app.login.guest_button.pressed.emit()
		client.nickname.text = "Tester" + str(i)
		client.scores_received.connect(func(data): scores.assign(data.records))
		clients.append(client)
	var a = clients[0]
	var b = clients[1]
	assert(a.nickname.get_parent().find_children("*","LineEdit",true,false).all(func(field): return field.placeholder_text != "Nakama address"))
	var health := HTTPRequest.new()
	root.add_child(health)
	health.timeout = 5
	var pending: int = health.request(a._url() + "/healthcheck")
	if pending != OK:
		health.queue_free()
		push_error("Could not start isolated health check")
		quit(1)
		return
	var response: Array = await health.request_completed
	health.queue_free()
	assert(response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200 and response[3].get_string_from_utf8().strip_edges() == "{}")
	print("Server reachable")
	if "--collapse-held" in OS.get_cmdline_user_args():
		await collapse_while_held()
		for player in clients:
			player.app.audio_manager.stop_all()
		await create_timer(0.25).timeout
		quit(int(failures > 0))
		return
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
		assert(button.text == ["High Rise","Stack Forge"][version-1])
		button.pressed.emit()
		await process_frame
		await process_frame
		var solo = a.app.get_node("Main")
		await wait_until(func():return solo.can_process(),"solo countdown")
		assert(solo.run.variant==version)
		var first = solo.current_stackable
		var axis = solo.Faces.preferred_axis(first)
		var aligned := Basis(Quaternion(axis,Vector3.UP))
		place_fixture(first,Transform3D(aligned,Vector3.UP*(0.4-first.bottom_offset(aligned))))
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
		assert(a.config.get_value(preload("res://game_modes.gd").board_scope("high_rise" if version == 1 else "stack_forge"),"last_height_cm")==solo.best_height)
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
		if mode == 0:
			var options := preload("res://scripts/validate_plate_fixture.gd").settings()
			menu.Prefs.values.show_generation = true
			menu.generation = options
			a.start_button.pressed.emit()
			press_menu(menu,"Start")
			menu.Prefs.values.show_generation = false
		else:
			a.start_button.pressed.emit()
		await wait_until(func():return a.phase=="playing" and b.phase=="playing","Start failed")
		var upcoming = a.game.run.upcoming
		if mode == 0:
			assert(upcoming.get("id") == 2, "Missing canonical preview ID")
			assert(upcoming == b.game.run.upcoming)
		if mode in [0,3]:
			if mode == 0:
				a.game.get_node("GameHUD/PhysicsPanel/Controls/Friction").value = 0.65
				var opening = a.game.current_stackable
				place_fixture(opening, Transform3D(Basis.IDENTITY, Vector3.UP * opening.position.y))
			await press_space(a)
			await wait_until(func():return a.revision==1 and b.revision==1, "Turn did not advance", 19.0)
			if not b.game.local_turn or a.game.current_asset != b.game.current_asset:
				push_error("Different shared boards")
				quit(1)
				return
			if mode == 0:
				for client in [a,b]:
					assert(is_equal_approx(client.game.stackable_objects[0].physics_material_override.friction,0.65))
				assert(upcoming == b.game.run.current)
				await capture(b,"coop-opening.png")
				for index in range(1, 13):
					var actor = a if a.game.local_turn else b
					var active = actor.game.current_stackable
					assert(a.game.run.current == upcoming and b.game.run.current == upcoming)
					upcoming = a.game.run.upcoming
					assert(upcoming == b.game.run.upcoming)
					assert(a.game.current_stackable.global_transform.is_equal_approx(b.game.current_stackable.global_transform))
					var axis = actor.game.Faces.preferred_axis(active)
					place_fixture(active,Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3.UP*(actor.game.best_height/100.0+0.5)))
					await press_space(actor)
					await wait_until(func():return a.revision==index+1 and b.revision==index+1, "Coop did not advance", 18.0)
					print("Cooperative turn ", index+1, " settled")
				assert(a.game.anchored_count == 0 and b.game.run.count == 13)
				for client in [a,b]:
					for index in 13:
						assert(not client.game.stackable_objects[index].freeze)
				assert(a.game.stats_label.text == b.game.stats_label.text)
				assert(a.game.stats_label.text == "HEIGHT  %.2f m" % (a.game.best_height/100.0))
				assert(a.coop_reward_piece_mark >= 1 and b.coop_reward_piece_mark >= 1)
				await capture(b,"coop.png")
				print("13 alternating cooperative placements, all 13 dynamic")
				var actor = a if a.game.local_turn else b
				await wait_until(func():return actor.game.lock_button.is_visible_in_tree() and not actor.game.lock_button.disabled, "Co-op lock unavailable")
				actor.game.lock_button.pressed.emit()
				await wait_until(func():return a.game.lock_left == 0 and b.game.lock_left == 0, "Co-op lock not shared")
				for client in [a,b]:
					for index in 13:
						assert(client.game.stackable_objects[index].freeze and client.game.stackable_objects[index].has_meta("power_locked"))
				actor.game.glue_button.pressed.emit()
				await wait_until(func():return a.game.glue_armed and b.game.glue_armed, "Co-op glue not shared")
				var sticky = actor.game.current_stackable
				var axis = actor.game.Faces.preferred_axis(sticky)
				place_fixture(sticky,Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3.UP*(actor.game.best_height/100.0+0.5)))
				await press_space(actor)
				await wait_until(func():return a.revision==14 and b.revision==14, "Co-op glue did not settle", 18.0)
				for client in [a,b]:
					var glued = client.game.stackable_objects[13]
					assert(client.game.glue_left == 0 and not glued.freeze)
					assert(client.game.stackable_objects[12] in glued.get_meta("glue_targets",[]))
				await capture(b,"coop-powers.png")
				print("Cooperative lock, glue and milestones passed")
				var undo_actor = a if a.game.local_turn else b
				await wait_until(func():return undo_actor.game.undo_ready and not undo_actor.game.undo_button.disabled, "Co-op undo unavailable")
				undo_actor.game.undo_button.pressed.emit()
				await wait_until(func():return a.revision==15 and b.revision==15, "Co-op undo was not synchronized")
				for client in [a,b]:
					assert(client.game.undo_left == 2 and client.game.run.count == 13)
					assert(client.game.lock_left == 0 and client.game.glue_left == 0)
					assert(client.game.stackable_objects.size() == 14)
					assert(client.game.stackable_objects[12].freeze)
				await capture(b,"coop-undo.png")
				print("Cooperative undo restored both boards")
			var loser = a if a.game.local_turn else b
			var piece = loser.game.current_stackable
			var tr = piece.global_transform
			if mode == 0:
				tr.basis = Basis(Vector3.RIGHT,deg_to_rad(47))
			tr.origin.x = 10
			place_fixture(piece,tr)
			var final_height = loser.game.best_height
			await press_space(loser)
			if mode == 0:
				await wait_until(func():return a.phase=="finished" and b.phase=="finished", "Cooperative collapse failed", 20.0)
				assert(b.config.get_value(preload("res://game_modes.gd").board_scope("coop_stack_forge"),"last_height_cm") == final_height)
				assert("%.2f m" % (final_height/100.0) in b.heading.text)
		print("Room validated: ",a.mode)
		a.leave()
		b.leave()
		await create_timer(0.2).timeout
	await collapse_while_held()
	for client in clients:
		client.app.audio_manager.stop_all()
	await create_timer(0.25).timeout
	print("Arena integration passed")
	quit()



func collapse_while_held() -> void:
	var a = clients[0]
	var b = clients[1]
	a.app._open_online_mode(0)
	b.app._open_online_mode(0)
	await wait_until(func():return not a.host_button.disabled, "collapse room limits")
	a.host_button.pressed.emit()
	await wait_until(func():return a.room != "", "collapse room host")
	b.code.text = a.room
	b.join_button.pressed.emit()
	await wait_until(func():return b.room == a.room, "collapse room join")
	a.ready_button.pressed.emit()
	b.ready_button.pressed.emit()
	await wait_until(func():return not a.start_button.disabled, "collapse room ready")
	var menu = a.app.infinite_menu
	menu.Prefs.values.show_generation = true
	menu.generation = preload("res://scripts/validate_plate_fixture.gd").settings()
	a.start_button.pressed.emit()
	press_menu(menu, "Start")
	menu.Prefs.values.show_generation = false
	await wait_until(func():return a.phase == "playing" and b.phase == "playing", "collapse room start")
	for index in 5:
		var actor = a if a.game.local_turn else b
		var piece = actor.game.current_stackable
		var axis = actor.game.Faces.preferred_axis(piece)
		place_fixture(piece, Transform3D(Basis(Quaternion(axis, Vector3.UP)), Vector3.UP * (actor.game.best_height / 100.0 + 0.5)))
		await press_space(actor)
		await wait_until(func():return a.revision == index + 1 and b.revision == index + 1, "collapse setup did not settle", 18.0)
	var actor = a if a.game.local_turn else b
	assert(not actor.game.current_stackable.is_dropped)
	for index in range(1, 5):
		var falling = actor.game.stackable_objects[index]
		assert(not falling.foundation and not falling.freeze)
		place_fixture(falling, Transform3D(falling.global_basis, Vector3(10, 4, (index - 2) * 4)))
		falling.sleeping = false
	var watcher = b if actor == a else a
	await wait_until(func():return watcher.game.stackable_objects.slice(1, 5).all(func(body):return body.global_position.x > 3.0), "spectator did not see all four pieces fall", 5.0)
	await wait_until(func():return a.phase == "finished" and b.phase == "finished", "held-piece collapse did not finish both clients", 15.0)
	for client in [a,b]:
		assert(client.panel.is_visible_in_tree() and client.play_again.is_visible_in_tree())
		assert("Team best:" in client.heading.text)
		assert(not client.game.get_node("DesktopUI").visible, "Gameplay instructions must not overlap the result")
		assert(not client.game.get_node("GameHUD").visible, "Turn text must not show through the results")
	await capture(watcher, "coop-collapse-held.png")
	print("PASS held-piece tower collapse shown to both players")
	a.leave()
	b.leave()
	await create_timer(0.2).timeout


func match_key(player, code: Key):
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		player.app.get_viewport().push_input(event,true)


func rooms():
	var a = clients[0]
	var b = clients[1]
	a.app.menu.main_content.get_node("Multiplayer").pressed.emit()
	await capture(a,"multiplayer.png")
	var specs = [[1,2],[1,3],[1,4],[2,2],[2,3],[2,4],[3,2],[3,3],[3,4],[0,2],[0,3],[0,4],[4,2],[4,3],[4,4]]
	var clocks := "--clocks" in OS.get_cmdline_user_args()
	if clocks:
		var n := int(OS.get_cmdline_user_args()[-1])
		assert(n in [2,3,4])
		specs = [[1,n],[2,n],[3,n]]
		# Record live frames between captures, including the full countdown.
		for player in clients.slice(0,n):
			player.app.get_parent().render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if "--sky" in OS.get_cmdline_user_args():
		specs = [[2,2]]
	if "--standing" in OS.get_cmdline_user_args():
		specs = [[3,2],[3,3],[3,4]]
	if "--shared" in OS.get_cmdline_user_args():
		specs = [[0,2],[0,3],[0,4],[4,2],[4,3],[4,4]]
	for spec in specs:
		var mode = spec[0]
		var wire = preload("res://game_modes.gd").online_mode_id(mode)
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
		for n in [3,2,1]:
			await wait_until(func():return group.all(func(p):return is_instance_valid(p.countdown_label) and p.countdown_label.text==str(n) and not p.game.can_process()),"shared countdown")
		await wait_until(func():return group.all(func(p):return p.phase=="playing"),"start")
		assert(not a.game.cosmic_platform and not a.game.spectrum_blocks)
		assert(b.game.cosmic_platform and b.game.spectrum_blocks)
		var a_piece = a.game.stackable_objects[0]
		var b_piece = b.game.stackable_objects[0]
		assert(a_piece.piece_name == b_piece.piece_name)
		assert(a_piece.mass == b_piece.mass and a_piece.inertia == b_piece.inertia)
		assert(a_piece.physics_material_override.friction == b_piece.physics_material_override.friction)
		if clocks:
			var initial := {1:"3:00",2:"1:00",3:"0:30"}
			assert(group.all(func(p):return p.hud.timer.text == initial[mode]))
		await create_timer(0.4).timeout
		var menu = a.app.infinite_menu
		match_key(a,KEY_ESCAPE)
		assert(menu.visible and not paused and a.phase == "playing")
		match_key(a,KEY_P)
		assert(not menu.visible)
		match_key(a,KEY_ENTER)
		assert(menu.visible and a.app.get_viewport().gui_get_focus_owner().text == "Cancel")
		match_key(a,KEY_ENTER)
		assert(not menu.visible and group.all(func(p):return p.phase == "playing"))
		if mode in [1,2]:
			var race = a.game.terrain
			assert(a.game.piece_queue == b.game.piece_queue)
			assert(race.view.models.size()==(group.size()-1)*a.game.piece_queue.size())
			assert(race.view.models.values()[0].find_children("*","CollisionObject3D",true,false).is_empty())
			await wait_until(func():return race.view.frames.has(b.pid), "remote race frame")
			var prior_frame = race.view.frames[b.pid]
			race.view.receive({"owner":b.pid,"frame":prior_frame-1,"changes":[]})
			assert(prior_frame == race.view.frames[b.pid])
			if mode == 1:
				assert(race.waiting.size()==20)
				for i in 20:
					assert(a.game.stackable_objects[i].position == b.game.stackable_objects[i].position)
				a.hud.overview.pressed.emit()
				await process_frame
				var remote = race.view.models.values()[0]
				await click_at(a,a.game.camera.unproject_position(remote.global_position))
				assert(not a.game.current_stackable)
				a.hud.overview.pressed.emit()
				await process_frame
				await pick_item(a,a.game.stackable_objects[7])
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
			if clocks:
				await steer_off_pad(piece)
			else:
				place_fixture(piece, Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(9,3,0)))
			await press_space(a)
			await wait_until(func():return not race.busy and not race.waiting_ack and race.fallen.size()==1,"miss")
			assert(a.game.current_stackable == null)
			assert("2 lives" in a.hud.detail.text)
			assert(race.waiting.has(piece))
			if mode == 2:
				a.hud.overview.pressed.emit()
				await process_frame
				await click_at(a,a.game.camera.unproject_position(race.view.models.values()[0].global_position))
				assert(race.waiting.has(piece) and not a.game.current_stackable)
				a.hud.overview.pressed.emit()
				await process_frame
			await pick_item(a,piece)
			await wait_until(func():return not race.lifting,"recovery")
			assert(a.game.current_stackable==piece)
			place_fixture(piece, Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,3,0)))
			await press_space(a)
			if mode == 1 and group.size() == 2:
				# Simulate solver jitter with tiny alternating motion on the pad.
				await wait_until(func():return piece.has_contacted,"pad contact")
				for tick in Engine.physics_ticks_per_second * 2:
					await physics_frame
					if not race.busy:
						break
					piece.linear_velocity = Vector3.RIGHT * (0.08 if tick%2 else -0.08)
				assert(not race.busy,"Submillimetre jitter blocked the next pickup")
			await wait_until(func():return "1" in a.hud.detail.text.left(1),"restack",6)
			assert(race.fallen.is_empty())
			if mode == 2:
				assert(a.game.stackable_objects.size()==2 and b.game.stackable_objects.size()==1)
				var pending = a.game.current_stackable
				# A small disturbance must not consume a life or park the next draw.
				piece.sleeping = false
				piece.linear_velocity = Vector3.UP * 0.12
				await create_timer(0.65).timeout
				await wait_until(func():return not race.changing and not race.waiting_ack,"temporary motion")
				assert(race.fallen.is_empty() and pending == a.game.current_stackable)
				assert("2 lives" in a.hud.detail.text)
				# Topple the foundation after the successor is already held.
				piece.sleeping = false
				piece.apply_central_impulse(Vector3.RIGHT*piece.mass*11)
				await wait_until(func():return not race.busy and not race.waiting_ack and race.fallen.has(piece),"delayed collapse",10)
				assert(race.parked == pending and not pending.visible and not a.game.current_stackable)
				await pick_item(a,piece)
				await wait_until(func():return not race.lifting,"second recovery")
				place_fixture(piece, Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,3,0)))
				await press_space(a)
				await wait_until(func():return not race.waiting_ack and a.game.current_stackable==pending,"parked piece",8)
				assert(pending.visible and a.game.stackable_objects.size()==2)
				assert("1 life" in a.hud.detail.text)
			else:
				assert(a.game.stackable_objects.size()==20)
				await wait_until(func():return not race.waiting_ack,"inventory ack")
				# A standing tower can still wobble while choosing the next piece.
				piece.sleeping = false
				piece.linear_velocity = Vector3.UP * 0.35
				await wait_until(func():return race.changing,"tower disturbance")
				assert(not race.busy)
				await pick_item(a,a.game.stackable_objects[12])
				assert(a.game.current_stackable != piece)
			if clocks:
				await wait_until(func():return group.all(func(p):return p.hud.timer.text=="0:01"),"last second",190)
				await wait_until(func():return group.all(func(p):return p.phase=="finished"),"expiry")
				for player in group:
					assert(player.heading.text == "Winner: Tester0")
					assert("Tester0" in player.lobby.text and "1 stacked" in player.lobby.text)
				assert(a.recording.finished and a.recording.watch == null)
				assert(a.recording.movie_button == null and a.recording.victory != null)
		else:
			await capture(a,a.mode+"-hud.png")
			var opening = a.game.current_stackable
			var axis = a.game.Faces.preferred_axis(opening)
			if mode in [0,4]:
				for client in group:
					assert(client.game.shared_mode_id == ("coop_high_rise" if mode == 4 else "coop_stack_forge"))
					assert(client.game.run.current == a.game.run.current)
					assert(client.game.current_stackable.global_transform.is_equal_approx(opening.global_transform))
					if mode == 4:
						assert(client.game.lock_left == 0 and client.game.glue_left == 0)
			if mode == 3:
				place_fixture(opening, Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,6,0)))
			else:
				place_fixture(opening,Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(0,4,0)))
				var remote_start: Vector3 = b.game.current_stackable.global_position
				place_fixture(opening,Transform3D(Basis(Quaternion(axis,Vector3.UP)),Vector3(1,4,0)))
				await wait_until(func():return b.game.current_stackable.global_position.distance_to(remote_start) > 0.1,"shared preview movement")
			var watching_height: float = b.game.current_stackable.global_position.y
			if clocks and mode == 3:
				await wait_until(func():return group.all(func(p):return p.hud.timer.text=="Auto-drop in 0:01"),"turn deadline",35)
			else:
				await press_space(a)
			if mode in [0,4]:
				await wait_until(func():return not b.follow_targets.is_empty(),"shared falling frames")
				assert(b.game.current_stackable.freeze, "Only the active client should simulate the falling piece")
				await wait_until(func():return b.game.current_stackable.global_position.y < watching_height - 0.15,"watching client did not follow the falling piece")
				assert(b.game.current_stackable.global_position.distance_to(a.game.current_stackable.global_position) < 1.8, "watching client fell too far behind the active player")
			await wait_until(func():return a.revision==1 and b.revision==1,"first turn",18)
			assert(b.game.local_turn)
			if mode == 3:
				assert(b.responsible == a.pid and not b.game.stackable_objects[0].sleeping)
				assert(b.game.stackable_objects[0].position.y > 3)
			var miss = b.game.current_stackable
			if clocks and mode == 3:
				await steer_off_pad(miss)
			else:
				place_fixture(miss, Transform3D(Basis.IDENTITY,Vector3(12,5,0)))
			await press_space(b)
			if mode==3:
				await wait_until(func():return group.all(func(p):return p.revision==2),"rapid release")
				var current = group[2%group.size()]
				assert(current.game.local_turn and current.responsible == b.pid)
				if group.size() > 2:
					var held = current.game.current_stackable
					place_fixture(held, Transform3D(held.basis, Vector3(5,10,0)))
					var name_before = held.piece_name
					await wait_until(func():return group.all(func(p):return p.revision==3),"restore",10)
					for player in group:
						assert(player.game.stackable_objects.size()==2)
						assert(player.game.stackable_objects[0].multiplayer_piece_index == 1)
						assert(player.responsible == a.pid)
						assert(player.game.current_stackable.piece_name == name_before)
						assert(player.game.current_stackable.position.is_equal_approx(Vector3(5,10,0)))
					assert(current.game.local_turn)
					for i in range(2,group.size()):
						var player = group[i]
						await wait_until(func():return player.game.local_turn,"next survivor")
						var last = player.game.current_stackable
						place_fixture(last, Transform3D(last.basis, Vector3(-12,5,0)))
						await press_space(player)
						if i+1 < group.size():
							await wait_until(func():return a.revision==5,"second restoration")
				await wait_until(func():return group.all(func(p):return p.phase=="finished"),"last survivor",10)
				for player in group:
					assert("Winner: Tester0" in player.heading.text)
					if DisplayServer.get_name() != "headless":
						assert(player.recording.watch.text == "Watch collapse")
				if clocks:
					await playback(a.recording)
			else:
				await wait_until(func():return a.phase=="finished","coop loss",10)
		print("PASS Godot ",wire," with ",group.size()," clients")
		for player in group:
			player.leave()
		await create_timer(0.3).timeout
	print("PASS mixed client cosmetics preserve physics and synchronization")

func steer_off_pad(piece):
	var action := "move_right" if piece.position.x >= 0 else "move_left"
	Input.action_press(action)
	await wait_until(func():return absf(piece.position.x) > 8,"move clear of pad")
	Input.action_release(action)


func playback(recording):
	assert(recording.finished and recording.watch.text == "Watch collapse")
	recording.watch.pressed.emit()
	await wait_until(func():return recording.cursor > 0,"playback",90)
	assert(recording.cinematic and recording.screen.texture != null)
	await wait_until(func():return recording.cursor == -1,"replay end",60)
	assert(recording.cinema.size() > 1 and recording.cinema.front() != recording.cinema.back())
	print("Replay completed ",recording.cinema.size()," cinematic frames")


func click_at(player, point: Vector2):
	var vp = player.game.get_viewport()
	if vp != mouse_viewport:
		if is_instance_valid(mouse_viewport):
			mouse_viewport.notify_mouse_exited()
		vp.notify_mouse_entered()
		mouse_viewport = vp
	var motion := InputEventMouseMotion.new()
	motion.position = point
	vp.push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		vp.push_input(event,true)
		await process_frame


func pick_item(player, piece):
	var board = player.game
	var point = board.camera.unproject_position(piece.global_position)
	await click_at(player,point)
	if board.current_stackable != piece:
		var start = board.camera.project_ray_origin(point)
		var hit = board.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,start+board.camera.project_ray_normal(point)*200,3))
		print("Pick failed ",player.mode," ",point," hit ",hit.collider.get_path() if hit else "none")
		quit(1)
		return
	await wait_until(func():return not board.terrain.lifting,"input pickup")
	var before = piece.position
	var basis = piece.basis
	Input.action_press("rotate_object_right")
	Input.action_press("move_right")
	for frame in 5:
		await physics_frame
	Input.action_release("move_right")
	Input.action_release("rotate_object_right")
	assert(piece.position.x > before.x and not piece.basis.is_equal_approx(basis))

func press_space(player):
	# Input is global in a single engine. Route the key to one client.
	var others := []
	for client in clients:
		if client != player and is_instance_valid(client.game):
			var piece = client.game.current_stackable
			if is_instance_valid(piece) and piece.is_physics_processing():
				others.append(piece)
				piece.set_physics_process(false)
	var held = player.game.current_stackable
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_SPACE
		key.keycode = KEY_SPACE
		key.pressed = pressed
		Input.parse_input_event(key)
		# Several physics ticks can run before the next rendered frame.
		# Deliver each edge before checking the piece or enabling other clients.
		Input.flush_buffered_events()
		await physics_frame
		await physics_frame
	for piece in others:
		if is_instance_valid(piece):
			piece.set_physics_process(true)
	assert(not is_instance_valid(held) or held.is_dropped or not held.input_enabled)

# Teleport test fixtures with the static mode so no stale kinematic target
# overwrites the starting pose before the next real input event.
func place_fixture(piece, pose: Transform3D):
	var mode = piece.freeze_mode
	piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	piece.global_transform = pose
	piece.sync_manual_transform()
	piece.freeze_mode = mode

# Exercise a real swept impact on a repeatable two-block tower. Capture
# outgoing events separately from the protocol tests that replay this case.
class ImpactClient extends "res://frontend/multiplayer/arena.gd":
	var messages := []
	func _ready():
		set_process_unhandled_input(false)
	func send(data: Dictionary):
		messages.append(data)


func check_controlled_impact():
	var client = ImpactClient.new()
	root.add_child(client)
	client.mode = "survival"
	client.phase = "playing"
	var board = preload("res://main.tscn").instantiate()
	client.game = board
	root.add_child(board)
	board.network_round = true
	board.tower_lost.connect(client._lost)
	var tower := []
	for i in 2:
		tower.append({"id":i+1,"piece":"native:Cube","pose":{
			"origin":[0,1.35+i*2.7,0],"quaternion":[0,0,0,1],
			"basis":[1,0,0,0,1,0,0,0,1],"sleeping":true,
			"linear":[0,0,0],"angular":[0,0,0]}})
	board.begin_shared(tower,"native:Cube",true,client)
	var controlled = board.current_stackable
	controlled.controlled_impulse.connect(client._impact)
	place_fixture(controlled,Transform3D(Basis.IDENTITY,Vector3(-3.2,4.45,0)))
	await create_timer(0.15).timeout
	assert(client.impacted.is_empty())
	Input.action_press("move_right")
	for i in 100:
		await physics_frame
		if board.game_over:
			break
	Input.action_release("move_right")
	await wait_until(func():return board.game_over,"controlled collision did not topple the tower",4)
	assert(not controlled.is_dropped)
	assert(client.messages.any(func(m):return m.action=="impact" and m.id==2))
	assert(client.messages.back().action=="lost" and client.messages.back().affected==2)
	print("Controlled collision passed")
	client.queue_free()
	board.queue_free()
	await process_frame
