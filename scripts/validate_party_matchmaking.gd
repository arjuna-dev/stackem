extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")
const OP_STATE = 1

var latest_state: Dictionary = {}
var failure_message := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tokens = [
		OS.get_environment("NAKAMA_TEST_TOKEN_A"),
		OS.get_environment("NAKAMA_TEST_TOKEN_B"),
		OS.get_environment("NAKAMA_TEST_TOKEN_C"),
		OS.get_environment("NAKAMA_TEST_TOKEN_D"),
	]
	if tokens.any(func(token: String): return token.is_empty()):
		_fail("Four authenticated tokens are required")
		return

	var clients = []
	for token in tokens:
		clients.append(_new_client(token))
	for client in clients:
		if not _assert(await _connect(client), "A party client did not connect"):
			return

	clients[0].create_party(2, true)
	clients[2].create_party(2, true)
	if not _assert(await _wait_for_party(clients[0]), "Party A was not created"):
		return
	if not _assert(await _wait_for_party(clients[2]), "Party B was not created"):
		return
	var party_a = str(clients[0].current_party.party_id)
	var party_b = str(clients[2].current_party.party_id)
	if not _assert(party_a != party_b, "Parties received the same ID"):
		return

	clients[1].join_party(party_a)
	clients[3].join_party(party_b)
	if not _assert(await _wait_for_party_size(clients[0], 2), "Party A did not reach two members"):
		return
	if not _assert(await _wait_for_party_size(clients[2], 2), "Party B did not reach two members"):
		return

	var matched = [{}, {}, {}, {}]
	var joined = [{}, {}, {}, {}]
	for index in range(clients.size()):
		clients[index].matchmaking_matched.connect(
			func(result: Dictionary): matched[index].value = result
		)
		clients[index].match_joined.connect(
			func(result: Dictionary): joined[index].value = result
		)
		clients[index].match_data_received.connect(_on_match_data)

	clients[0].queue_party_matchmaking("rapid", 1000, 250, 4, 4)
	clients[2].queue_party_matchmaking("rapid", 1100, 250, 4, 4)
	if not _assert(await _wait_for_all(matched, 15000), "Parties were not matched"):
		return
	var match_id = str(matched[0].value.match_id)
	for result in matched:
		if not _assert(str(result.value.match_id) == match_id, "Party members got different matches"):
			return
	if not _assert(await _wait_for_all(joined, 10000), "Party members did not auto-join"):
		return
	if not _assert(await _wait_for_players(4), "Authoritative room did not report four players"):
		return

	var teams = {}
	for player in latest_state.players:
		teams[str(player.user_id)] = int(player.team)
	_assert(
		teams[clients[0].local_user_id] == teams[clients[1].local_user_id],
		"Party A was split across teams"
	)
	_assert(
		teams[clients[2].local_user_id] == teams[clients[3].local_user_id],
		"Party B was split across teams"
	)
	_assert(
		teams[clients[0].local_user_id] != teams[clients[2].local_user_id],
		"Opposing parties received the same team"
	)

	print("[party validate] create, join, party matchmaking, and team assignment passed")
	for client in clients:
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
	client.request_failed.connect(func(message: String): failure_message = message)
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


func _wait_for_party(client) -> bool:
	for _frame in range(300):
		await process_frame
		if not client.current_party.is_empty():
			return true
	return false


func _wait_for_party_size(client, size: int) -> bool:
	for _frame in range(600):
		await process_frame
		if client.current_party.get("presences", []).size() >= size:
			return true
	return false


func _wait_for_all(results: Array, frames: int) -> bool:
	var deadline = Time.get_ticks_msec() + frames
	while Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
		if results.all(func(result: Dictionary): return result.has("value")):
			return true
	return false


func _wait_for_players(count: int) -> bool:
	for _frame in range(900):
		await process_frame
		if latest_state.get("players", []).size() == count:
			return true
	return false


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	if op_code != OP_STATE:
		return
	var parsed = JSON.parse_string(data.get_string_from_utf8())
	if parsed is Dictionary:
		latest_state = parsed


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
