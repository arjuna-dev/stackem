extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")
const OP_STATE = 1
const OP_READY = 4
const OP_LIVE_DROP = 8
const OP_LIVE_SNAPSHOT = 9

var latest_state: Dictionary = {}
var created_match_id := ""
var accepted_drops: Array[Dictionary] = []
var failure_message := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var token_a = OS.get_environment("NAKAMA_TEST_TOKEN_A")
	var token_b = OS.get_environment("NAKAMA_TEST_TOKEN_B")
	var mode = OS.get_environment("LIVE_TEST_MODE")
	if mode not in ["live_height", "live_all_pieces"]:
		_fail("LIVE_TEST_MODE must be live_height or live_all_pieces")
		return
	if token_a.is_empty() or token_b.is_empty():
		_fail("Two authenticated Nakama tokens are required")
		return

	var client_a = _new_client(token_a)
	var client_b = _new_client(token_b)
	client_a.room_created.connect(
		func(result: Dictionary): created_match_id = str(result.get("match_id", ""))
	)
	client_a.create_room({
		"room_name": "Live race validator",
		"mode": mode,
		"max_players": 2,
		"tick_rate": 20,
		"max_pieces": 2,
		"target_height_cm": 150,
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
	if not _assert(await _wait_for_phase("playing"), "Live race did not start"):
		return

	client_a.send_match_data(OP_LIVE_DROP, _drop_payload(0))
	client_b.send_match_data(OP_LIVE_DROP, _drop_payload(0))
	if not _assert(
		await _wait_until(func(): return accepted_drops.size() == 4),
		"Concurrent drops were not broadcast"
	):
		return
	if not _assert(
		int(latest_state.live_progress[client_a.local_user_id].piece_index) == 1
			and int(latest_state.live_progress[client_b.local_user_id].piece_index) == 1,
		"Independent piece counts were not tracked"
	):
		return

	client_a.send_match_data(OP_LIVE_SNAPSHOT, _snapshot_payload(1, 100))
	client_b.send_match_data(
		OP_LIVE_SNAPSHOT,
		_snapshot_payload(1, 175 if mode == "live_height" else 100)
	)
	if mode == "live_height":
		if not _assert(await _wait_for_phase("finished"), "Height target did not finish race"):
			return
		if not _assert(
			latest_state.winner_user_id == client_b.local_user_id,
			"Height winner was not the target-reaching player"
		):
			return
	else:
		if not _assert(
			await _wait_until(
				func(): return not latest_state.live_progress[
					client_a.local_user_id
				].settling
			),
			"First snapshots were not accepted"
		):
			return
		client_a.send_match_data(OP_LIVE_DROP, _drop_payload(1))
		if not _assert(
			await _wait_until(func(): return accepted_drops.size() == 6),
			"Second player-local drop was not broadcast"
		):
			return
		client_a.send_match_data(OP_LIVE_SNAPSHOT, _snapshot_payload(2, 140))
		if not _assert(await _wait_for_phase("finished"), "Piece budget did not finish race"):
			return
		if not _assert(
			latest_state.winner_user_id == client_a.local_user_id,
			"All-pieces winner was not the first finisher"
		):
			return
	print("[live race validate] %s independent progress and finish rule passed" % mode)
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


func _snapshot_payload(piece_count: int, height_cm: int) -> PackedByteArray:
	var bodies: Array = []
	for piece_index in range(piece_count):
		bodies.append({
			"piece_index": piece_index,
			"transform": {
				"origin": [float(piece_index), 1.0, 0.0],
				"quaternion": [0.0, 0.0, 0.0, 1.0],
			},
		})
	return JSON.stringify({
		"after_piece_index": piece_count,
		"tower_height_cm": height_cm,
		"bodies": bodies,
	}).to_utf8_buffer()


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if not payload is Dictionary:
		return
	if op_code == OP_STATE:
		latest_state = payload
	elif op_code == OP_LIVE_DROP:
		accepted_drops.append(payload)


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
