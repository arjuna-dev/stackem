extends SceneTree

const AuthServiceScript = preload("res://backend/client/nakama_auth.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var online = preload("res://scripts/online_config.gd")
	_assert(online.default_url(true) == online.PUBLIC_URL, "Editor default must be public")
	var scores = preload("res://backend/client/nakama_leaderboards.gd").new()
	_assert(scores.server_url == online.gameplay_url(), "Leaderboard and gameplay must target the same environment")
	scores.free()
	var google_script := preload("res://frontend/auth/google_web.gd").bootstrap_script("synthetic-client")
	_assert(google_script.contains('const id = "synthetic-client";'), "Insert the Google client ID as a JSON string")
	_assert(google_script.contains("translate(-50%,-50%)"), "Keep CSS percentages literal in the Google bootstrap script")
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
	OS.set_environment("STACKEM_URL", "https://stackem.example.test/")
	OS.set_environment("NAKAMA_SERVER_KEY", "test-public-key")
	root.add_child(auth_service)
	_assert(auth_service.server_url == "https://stackem.example.test", "Sign-in must use the configured game server")
	_assert(auth_service.server_key == "test-public-key", "Sign-in must use the configured server key")
	_assert(not auth_service.session_matches_server({"server_url":"https://other.example"}), "A session from another server must not be restored")
	_assert(auth_service.session_matches_server({"server_url":"https://stackem.example.test/"}), "The issuing server should match despite a trailing slash")
	var saved := {"server_url":auth_service.server_url,"token":"expired","refresh_token":"fixture"}
	_assert(auth_service.can_renew(saved), "Keep refreshable sessions for restoration")
	saved.server_url = "https://other.example"
	_assert(not auth_service.can_renew(saved), "Never send refresh credentials to another server")
	OS.unset_environment("STACKEM_URL")
	OS.unset_environment("NAKAMA_SERVER_KEY")

	if failures == 0:
		print("[auth validate] Google and Steam automatic account creation contract passed")
	auth_service.free()
	await process_frame
	quit(1 if failures else 0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1
