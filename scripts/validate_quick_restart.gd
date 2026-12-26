extends "res://scripts/validate_arena.gd"

# Two Godot clients talk to the isolated Nakama stack. Use the standard
# controls for invites and votes, and send legal falls to keep rounds short.
func run() -> void:
	var profile := OS.get_environment("STACKEM_TEST_PROFILE")
	var url := OS.get_environment("STACKEM_URL")
	if profile.is_empty() or OS.get_user_data_dir().get_file() != profile or not url.begins_with("http://127.0.0.1:"):
		push_error("Use an isolated test profile and loopback server.")
		quit(1)
		return
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(1440,900) if i else Vector2i(1920,1080)
		vp.own_world_3d = true
		root.add_child(vp)
		var app = load("res://app.tscn").instantiate()
		vp.add_child(app)
		var client = app.arena
		client.transport.device_id = Crypto.new().generate_random_bytes(24).hex_encode()
		app.login.guest_button.pressed.emit()
		app._open_online_mode(0)
		await wait_until(func(): return not client.host_button.disabled and not app.contacts.token.is_empty(), "Guest lobby")
		clients.append(client)
	await invitations()
	for index in [0,4,1,2,3]:
		await rematches(index)
	for client in clients:
		client.leave()
		client.app.audio_manager.stop_all()
	await create_timer(0.5).timeout
	print("Party invitations and repeated Quick Restart passed")
	quit(int(failures > 0))


func click_control(control: Control) -> void:
	for frame in 4:
		await process_frame
	assert(control.is_visible_in_tree())
	var vp := control.get_viewport()
	var point := control.get_global_rect().get_center()
	assert(vp.get_visible_rect().has_point(point))
	var motion := InputEventMouseMotion.new()
	motion.position = point
	vp.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		vp.push_input(event,true)
	await process_frame


func inbox_action(client, caption: String) -> void:
	var buttons = func():
		return client.app.contacts.body.find_children("*","Button",true,false).filter(func(button): return button.text == caption)
	await wait_until(func(): return not buttons.call().is_empty(), caption + " missing in Friends")
	await click_control(buttons.call()[0])


func invitations():
	var a = clients[0]
	var b = clients[1]
	var name_a := "Host" + Crypto.new().generate_random_bytes(4).hex_encode()
	var name_b := "Friend" + Crypto.new().generate_random_bytes(4).hex_encode()
	var first = await a.app.contacts.call_social("rename", {"name":name_a})
	var second = await b.app.contacts.call_social("rename", {"name":name_b})
	assert(first.ok and second.ok)
	var added = await a.app.contacts.call_social("add", {"username":name_b})
	assert(added.ok)
	var envelope = b.navigation.get_node("Invitations")
	var badge = envelope.get_node("Count")
	assert(envelope.visible and not badge.visible)
	await click_control(a.capacity.buttons[0])
	await click_control(a.stage.seats.get_child(1).caption)
	await inbox_action(a,"Invite")
	await wait_until(func(): return badge.visible, "Invitation not delivered")
	assert(badge.text == "1" and b.app.contacts.notice.is_visible_in_tree())
	await capture(b,"invitation-toast.png")
	await click_control(envelope)
	await wait_until(func(): return b.app.contacts.body.get_child_count() > 0,"Inbox loading")
	await capture(b,"invitation-inbox.png")
	await inbox_action(b,"Decline")
	await wait_until(func(): return not badge.visible,"Declined invitation remained")
	await click_control(b.app.contacts.back)
	await click_control(a.stage.seats.get_child(1).caption)
	await inbox_action(a,"Invite")
	await wait_until(func(): return badge.visible,"Second invitation not delivered")
	await click_control(envelope)
	await inbox_action(b,"Accept")
	await wait_until(func(): return not a.room.is_empty() and b.room == a.room and not badge.visible,"Direct join")
	await wait_until(func(): return a.party_state.players.size() == 2,"Party members")
	print("Invitation click path passed")


func rematches(index: int):
	var a = clients[0]
	var b = clients[1]
	var mode: String = preload("res://game_modes.gd").online_mode_id(index)
	var code = a.room
	var roster := [a.pid,b.pid]
	if a.party_state.mode_id != mode:
		a.selector.select(index)
		a._configure_party(index)
	await wait_until(func(): return clients.all(func(p): return p.party_state.mode_id == mode), "Configure " + mode)
	for client in clients:
		await click_control(client.ready_button)
	await wait_until(func(): return not a.start_button.disabled,"Ready " + mode)
	await click_control(a.start_button)
	var previous := -1
	for round_index in 3:
		for n in [3,2,1]:
			await wait_until(func(): return clients.all(func(p): return p.phase == "loading" and is_instance_valid(p.countdown_label) and p.countdown_label.text == str(n) and not p.game.can_process()), "Synchronized countdown " + mode + " " + str(n),12)
		await wait_until(func(): return clients.all(func(p): return p.phase == "playing"),"Playing " + mode)
		assert(a.round_epoch == b.round_epoch and a.round_epoch > previous)
		previous = a.round_epoch
		assert([a.pid,b.pid] == roster)
		for player in clients:
			assert(player.room == code and player.game.can_process())
			assert(not player.play_again.is_visible_in_tree())
			assert(player.hud.detail.text.begins_with("0"))
			if player.game.competitive:
				assert("3 lives" in player.hud.detail.text and player.game.terrain.fallen.is_empty())
			elif mode == "coop":
				assert(player.game.undo_left == 3 and not player.game.undo_ready)
		if round_index == 0:
			await create_timer(0.8).timeout
			await capture(b,mode + "-playing.png")
		await finish_round(mode)
		await wait_until(func(): return clients.all(func(p): return p.phase == "finished" and p.play_again.is_visible_in_tree()),"Results " + mode)
		if round_index == 2:
			break
		await click_control(a.play_again)
		await wait_until(func(): return a.rematch_ready and "1 / 2" in b.lobby.text,"First vote " + mode)
		if round_index == 0:
			await capture(b,mode + "-results.png")
			await click_control(a.play_again)
			await wait_until(func(): return not a.rematch_ready and "0 / 2" in b.lobby.text,"Cancel " + mode)
			await click_control(a.play_again)
			await wait_until(func(): return a.rematch_ready,"Ready again " + mode)
		await click_control(b.play_again)
	await click_control(b.result_home)
	await wait_until(func(): return clients.all(func(p): return p.phase == "lobby" and p.room == code and p.ready_button.text == "Ready"), "Return to party " + mode)
	print("Two consecutive rematches passed in " + mode)


func finish_round(mode: String):
	if mode in ["height","pieces"]:
		for client in clients:
			var board = client.game.terrain
			var piece = client.game.stackable_objects[0]
			for life in 3:
				if mode == "pieces" or life > 0:
					board._event("pick",piece)
				board._event("release",piece)
				board._event("fall",piece)
				board._event("rest",null,{"count":0,"height":0})
		return
	var active = clients.filter(func(p): return p.game.local_turn)[0]
	if mode == "survival":
		active._standing_frame("drop")
		await wait_until(func(): return clients.all(func(p): return p.revision > 0 and p.game.stackable_objects.size() == 2), "Pass turn")
		active = clients.filter(func(p): return p.game.local_turn)[0]
	active._lost("Validation fall")
