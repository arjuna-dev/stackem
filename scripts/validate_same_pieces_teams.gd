extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")
const OP_STATE = 1
const OP_DROP = 2
const OP_READY = 4
const OP_TOWER_SNAPSHOT = 5

var latest_state: Dictionary = {}
var created_match_id := ""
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
		_fail("Four authenticated Nakama tokens are required")
		return

	var clients = []
	for token in tokens:
		clients.append(_new_client(token))
	clients[0].room_created.connect(
		func(result: Dictionary): created_match_id = str(result.get("match_id", ""))
	)
	clients[0].create_room({
		"room_name": "Team relay validator",
		"mode": "same_pieces_teams",
		"max_players": 4,
		"team_count": 2,
		"turn_time_sec": 30,
		"tick_rate": 5,
		"max_pieces": 2,
	})
	if not _assert(await _wait_until(func(): return not created_match_id.is_empty()), "Room was not created"):
		return
	for client in clients:
		if not _assert(await _connect(client), "A client did not connect"):
			return
		if not _assert(await _join(client), "A client did not join"):
			return
	if not _assert(await _wait_until(func(): return latest_state.get("players", []).size() == 4), "Four players were not present"):
		return

	var teams = {}
	for player in latest_state.players:
		teams[str(player.user_id)] = int(player.team)
	if not _assert(teams.values().count(1) == 2 and teams.values().count(2) == 2, "Manual teams were not balanced"):
		return
	for client in clients:
		client.send_match_data(OP_READY, "true".to_utf8_buffer())
	if not _assert(await _wait_for_phase("playing"), "Team relay did not start"):
		return
	var order: Array = latest_state.team_turn_order
	if not _assert(order.size() == 4, "Team turn order was not built"):
		return
	for index in range(1, order.size()):
		if not _assert(teams[str(order[index])] != teams[str(order[index - 1])], "Teams did not alternate"):
			return

	for piece_index in range(2):
		var active = _client_for_user(clients, str(latest_state.turn_user_id))
		active.send_match_data(OP_DROP, _drop_payload(piece_index))
		if not _assert(await _wait_for_phase("settling"), "Team drop was not accepted"):
			return
		active.send_match_data(
			OP_TOWER_SNAPSHOT,
			_snapshot_payload(piece_index + 1)
		)
		if piece_index == 0:
			if not _assert(await _wait_for_phase("playing"), "Team turn did not advance"):
				return
		else:
			if not _assert(await _wait_for_phase("finished"), "Team relay did not finish"):
				return

	var winning_user_id = str(latest_state.winner_user_id)
	if not _assert(not winning_user_id.is_empty(), "Winning player was not recorded"):
		return
	if not _assert(
		int(latest_state.winner_team_id) == teams[winning_user_id],
		"Winning team does not match the final dropper"
	):
		return
	print("[team relay validate] balancing, alternating turns, and team victory passed")
	for client in clients:
		client.disconnect_realtime()
	await create_timer(0.1).timeout
	quit(0)


func _new_client(token: String):
	var client = SocketScript.new()
	client.session_token_override = token
	root.add_child(client)
	client.request_failed.connect(func(message: String): failure_message = message)
	client.match_data_received.connect(_on_match_data)
	return client


func _connect(client) -> bool:
	var result = {"ok": false}
	client.connected.connect(func(): result.ok = true, CONNECT_ONE_SHOT)
	if client.connect_realtime() != OK:
		return false
	return await _wait_until(func(): return result.ok)


func _join(client) -> bool:
	var result = {"ok": false}
	client.match_joined.connect(func(_match: Dictionary): result.ok = true, CONNECT_ONE_SHOT)
	if client.join_match(created_match_id) != OK:
		return false
	return await _wait_until(func(): return result.ok)


func _client_for_user(clients: Array, user_id: String):
	for client in clients:
		if client.local_user_id == user_id:
			return client
	return null


func _wait_for_phase(phase: String) -> bool:
	return await _wait_until(func(): return latest_state.get("phase", "") == phase)


func _wait_until(predicate: Callable, frames := 900) -> bool:
	for _frame in range(frames):
		await process_frame
		if predicate.call():
			return true
	return false


func _drop_payload(piece_index: int) -> PackedByteArray:
	return JSON.stringify({
		"piece_index": piece_index,
		"asset_index": piece_index,
		"transform": {
			"origin": [float(piece_index), 6.0, 0.0],
			"quaternion": [0.0, 0.0, 0.0, 1.0],
		},
	}).to_utf8_buffer()


func _snapshot_payload(after_piece_index: int) -> PackedByteArray:
	var bodies: Array = []
	for piece_index in range(after_piece_index):
		bodies.append({
			"piece_index": piece_index,
			"transform": {
				"origin": [float(piece_index), 1.0, 0.0],
				"quaternion": [0.0, 0.0, 0.0, 1.0],
			},
		})
	return JSON.stringify({
		"after_piece_index": after_piece_index,
		"tower_height_cm": after_piece_index * 100,
		"bodies": bodies,
	}).to_utf8_buffer()


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	if op_code != OP_STATE:
		return
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if payload is Dictionary:
		latest_state = payload


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
