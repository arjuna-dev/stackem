class_name SteamAuthAdapter
extends RefCounted

signal token_received(provider: String, token: String)
signal failed(provider: String, message: String)

var _steam
var _encoded_ticket := ""


func begin_sign_in(_owner: Node) -> void:
	if not Engine.has_singleton("Steam"):
		failed.emit(
			"steam",
			"Steamworks is not available in this build. Use the development token panel or install GodotSteam."
		)
		return

	_steam = Engine.get_singleton("Steam")
	if _steam.has_signal("get_auth_session_ticket_response"):
		_steam.get_auth_session_ticket_response.connect(
			_on_auth_session_ticket_response,
			CONNECT_ONE_SHOT
		)
	if not _steam.has_method("getAuthSessionTicket"):
		failed.emit("steam", "The installed Steamworks bridge cannot create an auth ticket.")
		return
	var ticket_result = _steam.getAuthSessionTicket()
	if not ticket_result is Dictionary or not ticket_result.has("buffer"):
		failed.emit("steam", "Steamworks returned an invalid authentication ticket.")
		return
	_encoded_ticket = encode_ticket_buffer(ticket_result.buffer)
	if not _steam.has_signal("get_auth_session_ticket_response"):
		token_received.emit("steam", _encoded_ticket)


func _on_auth_session_ticket_response(
	auth_ticket: int,
	result: int,
	_ticket_handle: int = 0
) -> void:
	if result != 1:
		failed.emit("steam", "Steam rejected the authentication ticket request (%d)." % result)
		return
	if _encoded_ticket.is_empty():
		failed.emit("steam", "Steam returned an empty authentication ticket.")
		return
	token_received.emit("steam", _encoded_ticket)


func encode_ticket_buffer(buffer: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(buffer)
