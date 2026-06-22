extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tokens = [
		OS.get_environment("NAKAMA_TEST_TOKEN_A"),
		OS.get_environment("NAKAMA_TEST_TOKEN_B"),
		OS.get_environment("NAKAMA_TEST_TOKEN_C"),
	]
	if tokens.any(func(token: String): return token.is_empty()):
		_fail("Three authenticated tokens are required")
		return

	var clients = [
		_new_client(tokens[0]),
		_new_client(tokens[1]),
		_new_client(tokens[2]),
	]
	for client in clients:
		if not _assert(await _connect(client), "A matchmaking client did not connect"):
			return

	var tickets = [{}, {}, {}]
	var matches = [{}, {}, {}]
	var joins = [{}, {}, {}]
	for index in range(clients.size()):
		clients[index].matchmaking_queued.connect(
			func(ticket: String): tickets[index].value = ticket
		)
		clients[index].matchmaking_matched.connect(
			func(result: Dictionary): matches[index].value = result
		)
		clients[index].match_joined.connect(
			func(result: Dictionary): joins[index].value = result
		)

	clients[0].queue_matchmaking("same_pieces", "rapid", "solo", 1000, 250, 2, 2)
	clients[1].queue_matchmaking("same_pieces", "rapid", "solo", 1125, 250, 2, 2)
	clients[2].queue_matchmaking("live_height", "live", "solo", 1050, 250, 2, 2)

	if not _assert(await _wait_for_tickets(tickets), "Not all matchmaking tickets were issued"):
		return
	if not _assert(await _wait_for_pair(matches), "Compatible players were not matched"):
		return
	var match_a = str(matches[0].value.get("match_id", ""))
	var match_b = str(matches[1].value.get("match_id", ""))
	if not _assert(not match_a.is_empty() and match_a == match_b, "Players received different match IDs"):
		return
	if not _assert(matches[2].is_empty(), "Incompatible player entered the wrong match"):
		return
	if not _assert(await _wait_for_joins(joins), "Matched players did not auto-join"):
		return
	if not _assert(str(joins[0].value.match_id) == match_a, "Player A joined the wrong match"):
		return
	if not _assert(str(joins[1].value.match_id) == match_a, "Player B joined the wrong match"):
		return

	var cancelled = {"ok": false}
	clients[2].matchmaking_cancelled.connect(func(): cancelled.ok = true)
	if not _assert(clients[2].cancel_matchmaking() == OK, "Could not cancel isolated ticket"):
		return
	await process_frame
	if not _assert(cancelled.ok, "Cancellation signal was not emitted"):
		return

	print("[matchmaking validate] properties, skill window, pairing, isolation, and cancel passed")
	for client in clients:
		if not client.current_match_id.is_empty():
			client.leave_match()
	await create_timer(0.1).timeout
	for client in clients:
		client.disconnect_realtime()
	await create_timer(0.1).timeout
	quit(0)


func _new_client(token: String):
	var client = SocketScript.new()
	client.session_token_override = token
	root.add_child(client)
	client.request_failed.connect(_fail)
	return client


func _connect(client) -> bool:
	var result = {"ok": false}
	client.connected.connect(func(): result.ok = true, CONNECT_ONE_SHOT)
	if client.connect_realtime() != OK:
		return false
	for _frame in range(300):
		await process_frame
		if result.ok:
			return true
	return false


func _wait_for_tickets(tickets: Array) -> bool:
	for _frame in range(300):
		await process_frame
		if tickets.all(func(ticket: Dictionary): return ticket.has("value")):
			return true
	return false


func _wait_for_pair(matches: Array) -> bool:
	var deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
		if matches[0].has("value") and matches[1].has("value"):
			return true
	return false


func _wait_for_joins(joins: Array) -> bool:
	for _frame in range(600):
		await process_frame
		if joins[0].has("value") and joins[1].has("value"):
			return true
	return false


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
