class_name NakamaLeaderboards
extends Node

signal leaderboard_loaded(result: Dictionary)
signal request_failed(message: String)

const SESSION_PATH = "user://nakama_session.json"

const OnlineConfig = preload("res://scripts/online_config.gd")
var server_url := OnlineConfig.gameplay_url()
@export var default_scope = "campaign_global_v1"

var _request: HTTPRequest
var _pending_operation := ""


func _ready() -> void:
	_request = HTTPRequest.new()
	add_child(_request)
	_request.request_completed.connect(_on_request_completed)


func list_campaign_leaderboard(limit := 25, cursor := "") -> Error:
	return list_leaderboard(default_scope, limit, cursor)


func list_leaderboard(scope := "campaign_global_v1", limit := 25, cursor := "") -> Error:
	if scope != "campaign_global_v1":
		request_failed.emit(
			"%s leaderboards are not online yet. This scope is ready for future backend wiring." % scope
		)
		return ERR_UNAVAILABLE
	return _rpc(
		"list_campaign_leaderboard",
		{"limit": limit, "cursor": cursor, "scope": scope},
		"list"
	)


func list_scores(scope: String, view: String) -> Error:
	return _rpc("list_scores", {"scope":scope, "view":view}, "list")


func write_score(scope: String, score: int, details: Dictionary = {}) -> Error:
	var payload := details.duplicate(true)
	payload.scope = scope
	payload.score = score
	return _rpc("write_score", payload, "write")


func is_authenticated() -> bool:
	return not _session_token().is_empty()


func build_rpc_url(rpc_name: String) -> String:
	return "%s/v2/rpc/%s?unwrap=true" % [server_url.trim_suffix("/"), rpc_name]


func _rpc(rpc_name: String, payload: Dictionary, operation: String) -> Error:
	var token = _session_token()
	if token.is_empty():
		request_failed.emit("Sign in to use global leaderboards.")
		return ERR_UNAUTHORIZED
	if _pending_operation != "":
		request_failed.emit("A leaderboard request is already running.")
		return ERR_BUSY

	_pending_operation = operation
	var error = _request.request(
		build_rpc_url(rpc_name),
		[
			"Authorization: Bearer %s" % token,
			"Content-Type: application/json",
			"Accept: application/json",
		],
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if error != OK:
		_pending_operation = ""
		request_failed.emit("Could not start leaderboard request: %s" % error_string(error))
	return error


func _session_token() -> String:
	if not FileAccess.file_exists(SESSION_PATH):
		return ""
	var file = FileAccess.open(SESSION_PATH, FileAccess.READ)
	if file == null:
		return ""
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and str(parsed.get("server_url","")).trim_suffix("/") == server_url.trim_suffix("/"):
		return str(parsed.get("token", ""))
	return ""


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_pending_operation = ""
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if (
		result != HTTPRequest.RESULT_SUCCESS
		or response_code < 200
		or response_code >= 300
		or not parsed is Dictionary
	):
		request_failed.emit("Leaderboard request failed (HTTP %d)." % response_code)
		return
	if not parsed.get("ok", false):
		request_failed.emit(str(parsed.get("error", "Leaderboard request was rejected.")))
		return

	if parsed.has("records"):
		leaderboard_loaded.emit(parsed)
