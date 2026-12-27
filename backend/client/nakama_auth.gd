class_name NakamaAuth
extends Node

signal authentication_succeeded(session: Dictionary)
signal authentication_failed(message: String)
signal session_cleared

const SESSION_PATH = "user://nakama_session.json"
const SUPPORTED_PROVIDERS = ["google", "steam"]
const OnlineConfig = preload("res://scripts/online_config.gd")

@export var server_url = "http://127.0.0.1:7350"
@export var server_key = "stackem-local-server-key"

var session: Dictionary = {}
var _request: HTTPRequest
var _pending_identity := ""
var _pending_google_name := ""


func _ready() -> void:
	server_url = OnlineConfig.gameplay_url()
	server_key = OnlineConfig.key_for(server_url)
	var configured_key := OS.get_environment("NAKAMA_SERVER_KEY")
	if not configured_key.is_empty():
		server_key = configured_key
	_request = HTTPRequest.new()
	add_child(_request)
	_request.request_completed.connect(_on_request_completed)
	load_session()


func authenticate_google(id_token: String, username: String = "") -> Error:
	return authenticate("google", id_token, username)


func authenticate_steam(session_ticket: String, username: String = "") -> Error:
	return authenticate("steam", session_ticket, username)


func authenticate(provider: String, token: String, username: String = "") -> Error:
	if not provider in SUPPORTED_PROVIDERS:
		authentication_failed.emit("Unsupported authentication provider: %s" % provider)
		return ERR_INVALID_PARAMETER
	if token.strip_edges().is_empty():
		authentication_failed.emit("%s authentication token is empty" % provider.capitalize())
		return ERR_INVALID_PARAMETER
	if _request == null:
		authentication_failed.emit("Authentication service is not ready")
		return ERR_UNCONFIGURED

	_pending_identity = identity_from_google_token(token) if provider == "google" else ""
	_pending_google_name = google_name_from_token(token) if provider == "google" else ""
	var headers = [
		get_authorization_header(),
		"Content-Type: application/json",
		"Accept: application/json",
	]
	var error = _request.request(
		build_auth_url(provider, username),
		headers,
		HTTPClient.METHOD_POST,
		build_auth_body(token)
	)
	if error != OK:
		authentication_failed.emit(
			"Could not start %s authentication: %s" % [provider, error_string(error)]
		)
	return error


func build_auth_url(provider: String, username: String = "") -> String:
	var url = "%s/v2/account/authenticate/%s?create=true" % [
		server_url.trim_suffix("/"),
		provider.uri_encode(),
	]
	if not username.strip_edges().is_empty():
		url += "&username=%s" % username.strip_edges().uri_encode()
	return url


func build_auth_body(token: String) -> String:
	return JSON.stringify({"token": token})


func get_authorization_header() -> String:
	var credentials = Marshalls.raw_to_base64(("%s:" % server_key).to_utf8_buffer())
	return "Authorization: Basic %s" % credentials


func is_authenticated() -> bool:
	if session.is_empty() or not session.has("token"):
		return false
	return session_matches_server(session) and _jwt_expiry(session.token) > Time.get_unix_time_from_system()


func session_matches_server(saved: Dictionary) -> bool:
	var issuer := str(saved.get("server_url", "")).strip_edges().trim_suffix("/")
	return not issuer.is_empty() and issuer == server_url.strip_edges().trim_suffix("/")


func clear_session() -> void:
	session.clear()
	if FileAccess.file_exists(SESSION_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_PATH))
	session_cleared.emit()


func load_session() -> bool:
	if not FileAccess.file_exists(SESSION_PATH):
		return false
	var file = FileAccess.open(SESSION_PATH, FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return false
	session = parsed
	if not is_authenticated() and not can_renew(session):
		session = {}
		return false
	return true


func can_renew(saved: Dictionary) -> bool:
	return session_matches_server(saved) and not str(saved.get("refresh_token", "")).is_empty()


func renew_session() -> String:
	var refresh_token := str(session.get("refresh_token", ""))
	if refresh_token.is_empty() or not session_matches_server(session):
		return ""
	var http := HTTPRequest.new()
	http.max_redirects = 0
	http.timeout = 10
	add_child(http)
	var error := http.request(server_url.trim_suffix("/") + "/v2/account/session/refresh",
		[get_authorization_header(), "Content-Type: application/json"],
		HTTPClient.METHOD_POST, JSON.stringify({"token":refresh_token}))
	if error != OK:
		http.queue_free()
		return ""
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		return ""
	if refresh_token != session.get("refresh_token") or not session_matches_server(session):
		return ""
	var renewed = JSON.parse_string(response[3].get_string_from_utf8())
	if not renewed is Dictionary or _jwt_expiry(str(renewed.get("token",""))) <= Time.get_unix_time_from_system():
		return ""
	session.token = renewed.token
	session.refresh_token = renewed.get("refresh_token", refresh_token)
	_save_session()
	return session.token


func _save_session() -> bool:
	var file = FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if file == null:
		authentication_failed.emit("Could not persist the Nakama session")
		return false
	file.store_string(JSON.stringify(session))
	return true


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var response_text = body.get_string_from_utf8()
	var response = JSON.parse_string(response_text)
	if (
		result != HTTPRequest.RESULT_SUCCESS
		or response_code < 200
		or response_code >= 300
		or not response is Dictionary
		or not response.has("token")
	):
		var message = "Authentication failed (HTTP %d)" % response_code
		if response is Dictionary and response.has("message"):
			message = str(response.message)
		elif not response_text.is_empty():
			message = response_text
		authentication_failed.emit(message)
		return

	session = response
	if not _pending_identity.is_empty():
		session["account_identity"] = _pending_identity
	if not _pending_google_name.is_empty():
		session["google_name"] = _pending_google_name
	_pending_identity = ""
	_pending_google_name = ""
	session["server_url"] = server_url.trim_suffix("/")
	_save_session()
	authentication_succeeded.emit(session)


func _jwt_expiry(token: String) -> int:
	var parts = token.split(".")
	if parts.size() != 3:
		return 0
	var payload_text = Marshalls.base64_to_utf8(_normalize_base64(parts[1]))
	var payload = JSON.parse_string(payload_text)
	if payload is Dictionary:
		return int(payload.get("exp", 0))
	return 0


func _normalize_base64(value: String) -> String:
	var normalized = value.replace("-", "+").replace("_", "/")
	while normalized.length() % 4 != 0:
		normalized += "="
	return normalized


func identity_from_google_token(token: String) -> String:
	var parts := token.split(".")
	if parts.size() != 3:
		return ""
	var data = JSON.parse_string(Marshalls.base64_to_utf8(_normalize_base64(parts[1])))
	if data is Dictionary:
		return str(data.get("email", data.get("name", ""))).strip_edges()
	return ""


func google_name_from_token(token: String) -> String:
	var parts := token.split(".")
	if parts.size() != 3:
		return ""
	var data = JSON.parse_string(Marshalls.base64_to_utf8(_normalize_base64(parts[1])))
	if data is Dictionary:
		return str(data.get("name", "")).strip_edges()
	return ""


func account_identity() -> String:
	var display_name := str(session.get("player_name", session.get("google_name", ""))).strip_edges()
	return display_name if not display_name.is_empty() and not display_name.contains("@") else "Player"


func cache_player_name(player_name: String) -> void:
	if session.is_empty() or player_name.is_empty() or player_name.contains("@"):
		return
	if session.get("player_name", "") != player_name:
		session["player_name"] = player_name
		_save_session()
