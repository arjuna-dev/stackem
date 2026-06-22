extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var token = OS.get_environment("NAKAMA_TEST_TOKEN")
	var match_id = OS.get_environment("NAKAMA_TEST_MATCH_ID")
	if token.is_empty() or match_id.is_empty():
		push_error("NAKAMA_TEST_TOKEN and NAKAMA_TEST_MATCH_ID are required")
		quit(2)
		return

	var client = SocketScript.new()
	client.session_token_override = token
	root.add_child(client)
	client.request_failed.connect(_fail)
	var closing = {"expected": false}
	client.disconnected.connect(
		func(code: int, reason: String):
			if not closing.expected:
				_fail("Disconnected %d: %s" % [code, reason])
	)

	var connected_result = {"ok": false}
	client.connected.connect(func(): connected_result.ok = true)
	_assert(client.connect_realtime() == OK, "Could not start realtime connection")
	for _frame in range(300):
		await process_frame
		if connected_result.ok:
			break
	_assert(connected_result.ok, "Realtime socket did not connect")

	var join_result = {"ok": false}
	client.match_joined.connect(func(_match: Dictionary): join_result.ok = true)
	_assert(client.join_match(match_id) == OK, "Could not send match join")
	for _frame in range(300):
		await process_frame
		if join_result.ok:
			break
	_assert(join_result.ok, "Authoritative match was not joined")

	_assert(
		client.send_match_data(4, "true".to_utf8_buffer()) == OK,
		"Could not broadcast ready state"
	)
	await create_timer(0.2).timeout
	print("[socket validate] connected, joined authoritative room, and broadcast data")
	client.leave_match()
	await create_timer(0.1).timeout
	closing.expected = true
	client.disconnect_realtime()
	await create_timer(0.1).timeout
	client.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)
