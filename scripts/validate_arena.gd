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
			quit(1)
			return
		await process_frame


func run() -> void:
	if OS.get_environment("STACKEM_URL").is_empty():
		push_error("Set STACKEM_URL to a test server.")
		quit(1)
		return
	for i in 2:
		var vp = SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(1920,1080)
		root.add_child(vp)
		var app = load("res://app.tscn").instantiate()
		vp.add_child(app)
		app.login.guest_button.pressed.emit()
		var client = app.arena
		client.nickname.text = "Tester" + str(i)
		client.scores_received.connect(func(data): scores.assign(data.records))
		clients.append(client)
	var a = clients[0]
	var b = clients[1]
	a.app._start_local_game()
	await process_frame
	await process_frame
	var solo = a.app.get_node("Main")
	var first = solo.current_stackable
	solo._request_drop()
	await wait_until(func():return solo.current_stackable != first, "Missing random successor")
	await wait_until(func():return solo.best_height > 0 and a.config.get_value("user","pending",0) == 0, "No Infinite score", 22.0)
	b.send({"action":"scores"})
	await wait_until(func():return scores.any(func(r):return r.username=="Tester0" and r.score >= solo.best_height), "Missing remote score")
	print("Infinite and shared scoreboard passed")
	a.app._exit_to_menu()
	await process_frame
	for mode in [0,1,2,3]:
		a.app._open_online_mode(mode)
		b.app._open_online_mode(mode)
		a.host_button.pressed.emit()
		await wait_until(func():return a.room!="","No room")
		b.code.text = a.room
		b.join_button.pressed.emit()
		await wait_until(func():return b.room==a.room,"Join failed")
		a.start_button.pressed.emit()
		await wait_until(func():return a.phase=="playing" and b.phase=="playing","Start failed")
		if mode in [0,3]:
			a.game._request_drop()
			await wait_until(func():return a.revision==1 and b.revision==1, "Turn did not advance", 19.0)
			if not b.game.local_turn or a.game.current_asset != b.game.current_asset:
				push_error("Different shared boards")
				quit(1)
				return
			var piece = b.game.current_stackable
			var tr = piece.global_transform
			tr.origin.x = 10
			piece.apply_manual_transform(tr)
			b.game._request_drop()
			if mode == 0:
				await wait_until(func():return a.phase=="finished" and b.phase=="finished", "Cooperative collapse failed")
			else:
				await wait_until(func():return a.revision==2 and b.revision==2 and "2 lives" in a.hud.text, "No life lost")
		else:
			var game = a.game
			if game.piece_queue != b.game.piece_queue or game.terrain.waiting.size()!=20:
				push_error("Race contents differ")
				quit(1)
				return
			for index in 20:
				if game.stackable_objects[index].position != b.game.stackable_objects[index].position:
					push_error("Race positions differ")
					quit(1)
					return
			for life in 3:
				a.game.terrain.select(a.game.terrain.waiting.keys()[0])
				a.game._request_drop()
				await wait_until(func():return a.attempt==life+1,"Lives did not decrease")
			await wait_until(func():return "Out of lives" in a.hud.text,"Missing elimination")
		print("Room validated: ",a.mode)
		a.leave()
		b.leave()
		await create_timer(0.2).timeout
	for client in clients:
		client.app.audio_manager.stop_all()
	await create_timer(0.25).timeout
	print("Arena integration passed")
	quit()
