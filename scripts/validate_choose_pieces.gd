extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")
const OP_STATE = 1
const OP_DROP = 2
const OP_READY = 4
const OP_DRAFT = 6

var latest_state: Dictionary = {}
var created_match_id := ""
var accepted_drop_count := 0
var failure_message := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var token_a = OS.get_environment("NAKAMA_TEST_TOKEN_A")
	var token_b = OS.get_environment("NAKAMA_TEST_TOKEN_B")
	if token_a.is_empty() or token_b.is_empty():
		_fail("Two authenticated Nakama tokens are required")
		return

	var client_a = _new_client(token_a)
	var client_b = _new_client(token_b)
	client_a.room_created.connect(
		func(result: Dictionary): created_match_id = str(result.get("match_id", ""))
	)
	client_a.create_room({
		"room_name": "Choose pieces validator",
		"mode": "choose_pieces",
		"max_players": 2,
		"turn_time_sec": 30,
		"tick_rate": 5,
		"max_pieces": 4,
		"asset_count": 10,
	})
	if not _assert(await _wait_until(func(): return not created_match_id.is_empty()), "Room was not created"):
		return
	if not _assert(await _connect(client_a), "Player A did not connect"):
		return
	if not _assert(await _connect(client_b), "Player B did not connect"):
		return
	if not _assert(await _join(client_a), "Player A did not join"):
		return
	if not _assert(await _join(client_b), "Player B did not join"):
		return

	client_a.send_match_data(OP_READY, "true".to_utf8_buffer())
	client_b.send_match_data(OP_READY, "true".to_utf8_buffer())
	if not _assert(await _wait_for_phase("drafting"), "Match did not enter drafting"):
		return

	for expected_remaining in [3, 2, 1, 0]:
		var active = _client_for_user(client_a, client_b, latest_state.draft_turn_user_id)
		var inactive = client_b if active == client_a else client_a
		var draft_id = int(latest_state.draft_pool[0].draft_id)
		inactive.send_match_data(
			OP_DRAFT,
			JSON.stringify({"draft_id": draft_id}).to_utf8_buffer()
		)
		await create_timer(0.15).timeout
		if not _assert(latest_state.draft_pool.size() == expected_remaining + 1, "Out-of-turn draft was accepted"):
			return
		active.send_match_data(
			OP_DRAFT,
			JSON.stringify({"draft_id": draft_id}).to_utf8_buffer()
		)
		if expected_remaining > 0:
			if not _assert(
				await _wait_until(func(): return latest_state.draft_pool.size() == expected_remaining),
				"Valid draft did not advance"
			):
				return

	if not _assert(await _wait_for_phase("playing"), "Draft did not transition to play"):
		return
	var active = _client_for_user(client_a, client_b, latest_state.turn_user_id)
	var inventory: Array = latest_state.piece_inventories.get(active.local_user_id, [])
	if not _assert(inventory.size() == 2, "Drafted inventory was not preserved"):
		return
	var owned_asset = int(inventory[0])
	var unowned_asset = (owned_asset + 5) % 10
	active.send_match_data(OP_DROP, _drop_payload(0, unowned_asset))
	await create_timer(0.2).timeout
	if not _assert(accepted_drop_count == 0, "Unowned piece was accepted"):
		return
	active.send_match_data(OP_DROP, _drop_payload(0, owned_asset))
	if not _assert(await _wait_for_phase("settling"), "Owned piece was not accepted"):
		return
	if not _assert(accepted_drop_count == 2, "Accepted drop was not broadcast to both players"):
		return
	print("[choose pieces validate] draft turns, inventories, and ownership passed")
	client_a.disconnect_realtime()
	client_b.disconnect_realtime()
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


func _client_for_user(client_a, client_b, user_id: String):
	return client_a if client_a.local_user_id == user_id else client_b


func _wait_for_phase(phase: String) -> bool:
	return await _wait_until(func(): return latest_state.get("phase", "") == phase)


func _wait_until(predicate: Callable, frames := 600) -> bool:
	for _frame in range(frames):
		await process_frame
		if predicate.call():
			return true
	return false


func _drop_payload(piece_index: int, asset_index: int) -> PackedByteArray:
	return JSON.stringify({
		"piece_index": piece_index,
		"asset_index": asset_index,
		"transform": {
			"origin": [0.0, 6.0, 0.0],
			"quaternion": [0.0, 0.0, 0.0, 1.0],
		},
	}).to_utf8_buffer()


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if not payload is Dictionary:
		return
	if op_code == OP_STATE:
		latest_state = payload
	elif op_code == OP_DROP:
		accepted_drop_count += 1


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
