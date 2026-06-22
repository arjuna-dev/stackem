class_name NakamaSocket
extends Node

signal connected
signal disconnected(code: int, reason: String)
signal request_failed(message: String)
signal room_created(result: Dictionary)
signal rooms_listed(rooms: Array)
signal async_games_listed(games: Array)
signal async_game_resumed(result: Dictionary)
signal match_joined(match_data: Dictionary)
signal match_presence_changed(event: Dictionary)
signal match_data_received(op_code: int, data: PackedByteArray, sender: Dictionary)
signal matchmaking_queued(ticket: String)
signal matchmaking_cancelled
signal matchmaking_matched(result: Dictionary)
signal party_updated(party: Dictionary)
signal party_presence_changed(event: Dictionary)
signal party_matchmaking_queued(ticket: String)
signal party_matchmaking_cancelled

const SESSION_PATH = "user://nakama_session.json"

@export var server_url = "http://127.0.0.1:7350"
@export var session_token_override := ""

var socket := WebSocketPeer.new()
var _http: HTTPRequest
var _cid := 0
var _pending: Dictionary = {}
var current_match_id := ""
var local_user_id := ""
var matchmaker_ticket := ""
var current_party: Dictionary = {}
var party_matchmaker_ticket := ""
var _last_socket_state := WebSocketPeer.STATE_CLOSED


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)
	set_process(true)


func connect_realtime() -> Error:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		connected.emit.call_deferred()
		return OK
	var token = _session_token()
	if token.is_empty():
		request_failed.emit("Sign in to connect to multiplayer.")
		return ERR_UNAUTHORIZED
	var websocket_url = "%s/ws?token=%s&lang=en&status=true&format=json" % [
		server_url.replace("https://", "wss://").replace("http://", "ws://").trim_suffix("/"),
		token.uri_encode(),
	]
	return socket.connect_to_url(websocket_url)


func disconnect_realtime() -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.close(1000, "Client closed")


func create_room(options: Dictionary) -> Error:
	return _rpc("create_room", options, "create_room")


func list_rooms(mode := "", limit := 30) -> Error:
	return _rpc("list_rooms", {"mode": mode, "limit": limit}, "list_rooms")


func list_async_games(limit := 50) -> Error:
	return _rpc("list_async_games", {"limit": limit}, "list_async_games")


func resume_async_game(storage_id: String) -> Error:
	if storage_id.is_empty():
		return ERR_INVALID_PARAMETER
	return _rpc(
		"resume_async_game",
		{"storage_id": storage_id},
		"resume_async_game"
	)


func join_match(match_id: String) -> Error:
	return _send_envelope("match_join", {"match_id": match_id}, "join")


func leave_match() -> Error:
	if current_match_id.is_empty():
		return ERR_DOES_NOT_EXIST
	var match_id = current_match_id
	current_match_id = ""
	return _send_envelope("match_leave", {"match_id": match_id}, "leave")


func send_match_data(op_code: int, data: PackedByteArray, reliable := true) -> Error:
	if current_match_id.is_empty():
		return ERR_DOES_NOT_EXIST
	return _send_envelope(
		"match_data_send",
		{
			"match_id": current_match_id,
			"op_code": op_code,
			"data": Marshalls.raw_to_base64(data),
			"reliable": reliable,
		},
		"data"
	)

func queue_matchmaking(
	mode: String,
	timing: String,
	team_preference: String,
	skill: int,
	skill_window := 250,
	min_count := 2,
	max_count := 2
) -> Error:
	var minimum_skill = max(0, skill - skill_window)
	var maximum_skill = skill + skill_window
	var query = (
		"+properties.mode:%s +properties.timing:%s "
		+ "+properties.team_preference:%s "
		+ "+properties.skill:>=%d +properties.skill:<=%d"
	) % [mode, timing, team_preference, minimum_skill, maximum_skill]
	return _send_envelope(
		"matchmaker_add",
		{
			"min_count": min_count,
			"max_count": max_count,
			"query": query,
			"string_properties": {
				"mode": mode,
				"timing": timing,
				"team_preference": team_preference,
			},
			"numeric_properties": {"skill": skill},
		},
		"matchmaker_add"
	)


func cancel_matchmaking() -> Error:
	if matchmaker_ticket.is_empty():
		return ERR_DOES_NOT_EXIST
	var ticket = matchmaker_ticket
	matchmaker_ticket = ""
	var error = _send_envelope(
		"matchmaker_remove",
		{"ticket": ticket},
		"matchmaker_remove"
	)
	if error == OK:
		matchmaking_cancelled.emit()
	return error


func create_party(max_size := 5, open := true) -> Error:
	return _send_envelope(
		"party_create",
		{"open": open, "max_size": max_size},
		"party_create"
	)


func join_party(party_id: String) -> Error:
	return _send_envelope("party_join", {"party_id": party_id}, "party_join")


func leave_party() -> Error:
	var party_id = str(current_party.get("party_id", ""))
	if party_id.is_empty():
		return ERR_DOES_NOT_EXIST
	current_party.clear()
	return _send_envelope("party_leave", {"party_id": party_id}, "party_leave")


func queue_party_matchmaking(
	timing: String,
	skill: int,
	skill_window := 250,
	min_count := 4,
	max_count := 10
) -> Error:
	var party_id = str(current_party.get("party_id", ""))
	if party_id.is_empty():
		return ERR_DOES_NOT_EXIST
	var minimum_skill = max(0, skill - skill_window)
	var maximum_skill = skill + skill_window
	var query = (
		"+properties.mode:same_pieces_teams +properties.timing:%s "
		+ "+properties.team_preference:teams "
		+ "+properties.skill:>=%d +properties.skill:<=%d"
	) % [timing, minimum_skill, maximum_skill]
	return _send_envelope(
		"party_matchmaker_add",
		{
			"party_id": party_id,
			"min_count": min_count,
			"max_count": max_count,
			"count_multiple": 2,
			"query": query,
			"string_properties": {
				"mode": "same_pieces_teams",
				"timing": timing,
				"team_preference": "teams",
			},
			"numeric_properties": {"skill": skill},
		},
		"party_matchmaker_add"
	)


func cancel_party_matchmaking() -> Error:
	var party_id = str(current_party.get("party_id", ""))
	if party_id.is_empty() or party_matchmaker_ticket.is_empty():
		return ERR_DOES_NOT_EXIST
	var ticket = party_matchmaker_ticket
	party_matchmaker_ticket = ""
	var error = _send_envelope(
		"party_matchmaker_remove",
		{"party_id": party_id, "ticket": ticket},
		"party_matchmaker_remove"
	)
	if error == OK:
		party_matchmaking_cancelled.emit()
	return error


func _process(_delta: float) -> void:
	socket.poll()
	var state = socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and _last_socket_state != WebSocketPeer.STATE_OPEN:
		connected.emit()
	if state == WebSocketPeer.STATE_OPEN:
		while socket.get_available_packet_count() > 0:
			_handle_envelope(socket.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED and _last_socket_state != WebSocketPeer.STATE_CLOSED:
		current_match_id = ""
		disconnected.emit(socket.get_close_code(), socket.get_close_reason())
	_last_socket_state = state


func _send_envelope(key: String, value: Dictionary, operation: String) -> Error:
	if socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		request_failed.emit("Realtime connection is not open.")
		return ERR_CONNECTION_ERROR
	_cid += 1
	var cid = str(_cid)
	_pending[cid] = operation
	var envelope = {"cid": cid}
	envelope[key] = value
	var error = socket.send_text(JSON.stringify(envelope))
	if error != OK:
		_pending.erase(cid)
	return error


func _handle_envelope(text: String) -> void:
	var envelope = JSON.parse_string(text)
	if not envelope is Dictionary:
		return
	if envelope.has("error"):
		request_failed.emit(str(envelope.error.get("message", "Realtime request failed.")))
		return

	var cid = str(envelope.get("cid", ""))
	if not cid.is_empty():
		_pending.erase(cid)
	if envelope.has("match"):
		current_match_id = str(envelope.match.get("match_id", ""))
		local_user_id = str(envelope.match.get("self", {}).get("user_id", ""))
		match_joined.emit(envelope.match)
	elif envelope.has("match_presence_event"):
		match_presence_changed.emit(envelope.match_presence_event)
	elif envelope.has("match_data"):
		var event: Dictionary = envelope.match_data
		match_data_received.emit(
			int(event.get("op_code", 0)),
			Marshalls.base64_to_raw(str(event.get("data", ""))),
			event.get("presence", {})
		)
	elif envelope.has("matchmaker_ticket"):
		matchmaker_ticket = str(envelope.matchmaker_ticket.get("ticket", ""))
		matchmaking_queued.emit(matchmaker_ticket)
	elif envelope.has("matchmaker_matched"):
		matchmaker_ticket = ""
		var result: Dictionary = envelope.matchmaker_matched
		matchmaking_matched.emit(result)
		var match_id = str(result.get("match_id", ""))
		if not match_id.is_empty():
			join_match(match_id)
	elif envelope.has("party"):
		current_party = envelope.party
		party_updated.emit(current_party)
	elif envelope.has("party_presence_event"):
		var event: Dictionary = envelope.party_presence_event
		party_presence_changed.emit(event)
		var presences: Array = current_party.get("presences", [])
		for joined in event.get("joins", []):
			presences.append(joined)
		for left in event.get("leaves", []):
			presences = presences.filter(
				func(presence):
					return presence.get("session_id", "") != left.get("session_id", "")
			)
		current_party["presences"] = presences
		party_updated.emit(current_party)
	elif envelope.has("party_matchmaker_ticket"):
		party_matchmaker_ticket = str(
			envelope.party_matchmaker_ticket.get("ticket", "")
		)
		party_matchmaking_queued.emit(party_matchmaker_ticket)


func _rpc(id: String, payload: Dictionary, operation: String) -> Error:
	var token = _session_token()
	if token.is_empty():
		request_failed.emit("Sign in to use multiplayer.")
		return ERR_UNAUTHORIZED
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return ERR_BUSY
	_pending["http"] = operation
	return _http.request(
		"%s/v2/rpc/%s?unwrap=true" % [server_url.trim_suffix("/"), id],
		[
			"Authorization: Bearer %s" % token,
			"Content-Type: application/json",
		],
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)


func _on_http_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var operation = str(_pending.get("http", ""))
	_pending.erase("http")
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if (
		result != HTTPRequest.RESULT_SUCCESS
		or response_code < 200
		or response_code >= 300
		or not parsed is Dictionary
		or not parsed.get("ok", false)
	):
		var message = "Multiplayer request failed (HTTP %d)." % response_code
		if parsed is Dictionary:
			message = str(parsed.get("error", message))
		request_failed.emit(message)
		return
	if operation == "create_room":
		room_created.emit(parsed)
	elif operation == "list_rooms":
		rooms_listed.emit(parsed.get("rooms", []))
	elif operation == "list_async_games":
		async_games_listed.emit(parsed.get("games", []))
	elif operation == "resume_async_game":
		async_game_resumed.emit(parsed)


func _session_token() -> String:
	if not session_token_override.is_empty():
		return session_token_override
	if not FileAccess.file_exists(SESSION_PATH):
		return ""
	var file = FileAccess.open(SESSION_PATH, FileAccess.READ)
	if file == null:
		return ""
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return str(parsed.get("token", ""))
	return ""
