extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")
const OP_STATE = 1
const OP_DROP = 2
const OP_READY = 4
const OP_TOWER_SNAPSHOT = 5

var latest_state: Dictionary = {}
var accepted_drops: Array[Dictionary] = []
var accepted_snapshots: Array[Dictionary] = []
var failure_message := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var token_a = OS.get_environment("NAKAMA_TEST_TOKEN_A")
	var token_b = OS.get_environment("NAKAMA_TEST_TOKEN_B")
	var match_id = OS.get_environment("NAKAMA_TEST_MATCH_ID")
	if token_a.is_empty() or token_b.is_empty() or match_id.is_empty():
		_fail("Two tokens and a match ID are required")
		return

	var client_a = _new_client(token_a)
	var client_b = _new_client(token_b)
	_assert(await _connect(client_a), "Player A did not connect")
	_assert(await _connect(client_b), "Player B did not connect")
	_assert(await _join(client_a, match_id), "Player A did not join")
	_assert(await _join(client_b, match_id), "Player B did not join")

	client_a.send_match_data(OP_READY, "true".to_utf8_buffer())
	client_b.send_match_data(OP_READY, "true".to_utf8_buffer())
	_assert(await _wait_for_phase("playing"), "Match did not start after both players readied")

	var active = client_a if latest_state.turn_user_id == client_a.local_user_id else client_b
	var inactive = client_b if active == client_a else client_a
	var initial_piece = int(latest_state.piece_index)

	inactive.send_match_data(OP_DROP, _drop_payload(initial_piece, 99.0))
	await create_timer(0.25).timeout
	_assert(int(latest_state.piece_index) == initial_piece, "Inactive player advanced the turn")
	_assert(accepted_drops.is_empty(), "Inactive player drop was broadcast")

	active.send_match_data(OP_DROP, _drop_payload(initial_piece, 1.5))
	_assert(await _wait_for_phase("settling"), "Valid drop did not enter settling phase")
	_assert(accepted_drops.size() == 2, "Valid drop was not delivered once per client")
	_assert(
		float(accepted_drops[0].transform.origin[0]) == 1.5,
		"Server did not preserve the accepted piece transform"
	)
	_assert(
		accepted_drops[0] == accepted_drops[1],
		"Players received different authoritative drop payloads"
	)
	inactive.send_match_data(
		OP_TOWER_SNAPSHOT,
		_snapshot_payload(initial_piece + 1, 99.0)
	)
	await create_timer(0.25).timeout
	_assert(accepted_snapshots.is_empty(), "Non-owner snapshot was accepted")
	_assert(latest_state.get("phase", "") == "settling", "Non-owner snapshot opened the turn")

	active.send_match_data(
		OP_TOWER_SNAPSHOT,
		_snapshot_payload(initial_piece + 1, 1.75)
	)
	_assert(await _wait_for_phase("playing"), "Canonical snapshot did not reopen play")
	_assert(
		await _wait_for_snapshot_count(2),
		"Canonical snapshot was not delivered to both clients"
	)
	_assert(accepted_snapshots.size() == 2, "Canonical snapshot was not delivered to both clients")
	_assert(
		float(accepted_snapshots[0].bodies[0].transform.origin[0]) == 1.75,
		"Canonical snapshot transform was not preserved"
	)
	_assert(
		accepted_snapshots[0] == accepted_snapshots[1],
		"Players received different canonical tower snapshots"
	)
	_assert(
		await _wait_for_piece(initial_piece + 2),
		"Turn deadline did not advance the shared piece"
	)
	_assert(accepted_drops.size() == 4, "Timeout was not delivered once per client")
	_assert(
		accepted_drops[2].get("timed_out", false)
			and accepted_drops[3].get("timed_out", false),
		"Deadline advance was not identified as a timeout"
	)

	print("[same pieces validate] turns, canonical snapshot, convergence, and timeout passed")
	client_a.leave_match()
	client_b.leave_match()
	await create_timer(0.1).timeout
	client_a.disconnect_realtime()
	client_b.disconnect_realtime()
	await create_timer(0.1).timeout
	client_a.queue_free()
	client_b.queue_free()
	await process_frame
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
	for _frame in range(300):
		await process_frame
		if result.ok:
			return true
	return false


func _join(client, match_id: String) -> bool:
	var result = {"ok": false}
	client.match_joined.connect(func(_match: Dictionary): result.ok = true, CONNECT_ONE_SHOT)
	if client.join_match(match_id) != OK:
		return false
	for _frame in range(300):
		await process_frame
		if result.ok:
			return true
	return false


func _wait_for_phase(phase: String) -> bool:
	for _frame in range(600):
		await process_frame
		if latest_state.get("phase", "") == phase:
			return true
	return false


func _wait_for_piece(piece_index: int) -> bool:
	for _frame in range(600):
		await process_frame
		if int(latest_state.get("piece_index", -1)) == piece_index:
			return true
	return false


func _wait_for_snapshot_count(count: int) -> bool:
	for _frame in range(600):
		await process_frame
		if accepted_snapshots.size() >= count:
			return true
	return false


func _drop_payload(piece_index: int, x: float) -> PackedByteArray:
	return JSON.stringify({
		"piece_index": piece_index,
		"transform": {
			"origin": [x, 6.0, 0.0],
			"quaternion": [0.0, 0.0, 0.0, 1.0],
		},
	}).to_utf8_buffer()


func _snapshot_payload(after_piece_index: int, x: float) -> PackedByteArray:
	return JSON.stringify({
		"after_piece_index": after_piece_index,
		"tower_height_cm": 175,
		"bodies": [{
			"piece_index": after_piece_index - 1,
			"transform": {
				"origin": [x, 1.0, 0.0],
				"quaternion": [0.0, 0.0, 0.0, 1.0],
			},
		}],
	}).to_utf8_buffer()


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if not payload is Dictionary:
		return
	if op_code == OP_STATE:
		latest_state = payload
	elif op_code == OP_DROP:
		accepted_drops.append(payload)
	elif op_code == OP_TOWER_SNAPSHOT:
		accepted_snapshots.append(payload)


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)
