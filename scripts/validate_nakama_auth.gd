extends SceneTree

const AuthServiceScript = preload("res://backend/client/nakama_auth.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var auth_service = AuthServiceScript.new()

	_assert(
		auth_service.build_auth_url("google", "Player One")
		== "http://127.0.0.1:7350/v2/account/authenticate/google?create=true&username=Player%20One",
		"Google authentication URL must request automatic account creation"
	)
	_assert(
		auth_service.build_auth_url("steam", "")
		== "http://127.0.0.1:7350/v2/account/authenticate/steam?create=true",
		"Steam authentication URL must request automatic account creation"
	)

	var google_body = auth_service.build_auth_body("google-token")
	_assert(
		google_body == JSON.stringify({"token": "google-token"}),
		"Provider tokens must be encoded in the Nakama request body"
	)
	_assert(
		auth_service.get_authorization_header()
		== "Authorization: Basic " + Marshalls.utf8_to_base64("stackem-local-server-key:"),
		"Nakama requests must authenticate with the configured server key"
	)

	print("[auth validate] Google and Steam automatic account creation contract passed")
	auth_service.free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
