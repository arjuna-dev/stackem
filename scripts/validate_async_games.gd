extends SceneTree

const SocketScript = preload("res://backend/client/nakama_socket.gd")

var failure_message := ""
var created_match_id := ""
var saved_games: Array = []
var resumed_match_id := ""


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
	client_a.async_games_listed.connect(func(games: Array): saved_games = games)
	client_a.async_game_resumed.connect(
		func(result: Dictionary): resumed_match_id = str(result.get("match_id", ""))
	)

	client_a.create_room({
		"room_name": "Async persistence validator",
		"mode": "same_pieces",
		"max_players": 2,
		"turn_time_sec": 86400,
		"tick_rate": 1,
	})
	if not _assert(await _wait_until(func(): return not created_match_id.is_empty()), "Room was not created"):
		return
	if not _assert(await _connect(client_a), "Player A did not connect"):
		return
	if not _assert(await _connect(client_b), "Player B did not connect"):
		return
	if not _assert(await _join(client_a, created_match_id), "Player A did not join"):
		return
	if not _assert(await _join(client_b, created_match_id), "Player B did not join"):
		return

	client_a.leave_match()
	client_b.leave_match()
	await create_timer(0.25).timeout
	client_a.list_async_games()
	if not _assert(await _wait_until(func(): return not saved_games.is_empty()), "Saved game was not listed"):
		return

	var game: Dictionary = {}
	for candidate in saved_games:
		if candidate.get("room", {}).get("room_name", "") == "Async persistence validator":
			game = candidate
			break
	if not _assert(not game.is_empty(), "The newly created saved game was not listed"):
		return
	var storage_id = str(game.get("storage_id", ""))
	if not _assert(not storage_id.is_empty(), "Saved game has no stable storage ID"):
		return
	if not _assert(game.get("participant_ids", []).size() == 2, "Participant membership was not preserved"):
		return

	client_a.resume_async_game(storage_id)
	if not _assert(
		await _wait_until(func(): return not resumed_match_id.is_empty()),
		"Saved game was not resumed"
	):
		return
	print(
		"[async validate] durable membership, listing, and resume passed; storage_id=%s"
		% storage_id
	)
	client_a.disconnect_realtime()
	client_b.disconnect_realtime()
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
	return await _wait_until(func(): return result.ok)


func _join(client, match_id: String) -> bool:
	var result = {"ok": false}
	client.match_joined.connect(func(_match: Dictionary): result.ok = true, CONNECT_ONE_SHOT)
	if client.join_match(match_id) != OK:
		return false
	return await _wait_until(func(): return result.ok)


func _wait_until(predicate: Callable, frames := 600) -> bool:
	for _frame in range(frames):
		await process_frame
		if predicate.call():
			return true
	return false


func _fail(message: String) -> void:
	push_error(message if failure_message.is_empty() else "%s: %s" % [message, failure_message])
	quit(1)


func _assert(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true
