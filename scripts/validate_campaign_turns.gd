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
		"room_name": "Campaign turns validator",
		"mode": "campaign_turns",
		"max_players": 2,
		"turn_time_sec": 30,
		"tick_rate": 5,
		"level_id": "validator_level",
		"target_height_cm": 100,
		"max_pieces": 5,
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
	if not _assert(await _wait_for_phase("playing"), "Campaign did not start"):
		return

	var active = client_a if latest_state.turn_user_id == client_a.local_user_id else client_b
	active.send_match_data(OP_DROP, _drop_payload(0))
	if not _assert(await _wait_for_phase("settling"), "Campaign drop was not accepted"):
		return
	active.send_match_data(OP_TOWER_SNAPSHOT, _snapshot_payload(1, 125))
	if not _assert(await _wait_for_phase("finished"), "Target height did not finish campaign"):
		return
	if not _assert(
		latest_state.get("campaign_result", "") == "completed",
		"Campaign result is not completed"
	):
		return
	if not _assert(
		int(latest_state.get("campaign_score", 0)) > 0,
		"Server did not derive a campaign score"
	):
		return
	if not _assert(
		latest_state.get("campaign_score_recorded", false),
		"Server did not record the campaign score"
	):
		return
	if not _assert(
		latest_state.get("winner_user_id", "") == active.local_user_id,
		"Completing player was not recorded"
	):
		return
	print("[campaign validate] target, completion, winner, and score passed")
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


func _wait_for_phase(phase: String) -> bool:
	return await _wait_until(func(): return latest_state.get("phase", "") == phase)


func _wait_until(predicate: Callable, frames := 600) -> bool:
	for _frame in range(frames):
		await process_frame
		if predicate.call():
			return true
	return false


func _drop_payload(piece_index: int) -> PackedByteArray:
	return JSON.stringify({
		"piece_index": piece_index,
		"transform": {
			"origin": [0.0, 6.0, 0.0],
			"quaternion": [0.0, 0.0, 0.0, 1.0],
		},
	}).to_utf8_buffer()


func _snapshot_payload(after_piece_index: int, height_cm: int) -> PackedByteArray:
	return JSON.stringify({
		"after_piece_index": after_piece_index,
		"tower_height_cm": height_cm,
		"bodies": [{
			"piece_index": 0,
			"transform": {
				"origin": [0.0, 1.0, 0.0],
				"quaternion": [0.0, 0.0, 0.0, 1.0],
			},
		}],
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
