extends SceneTree

const AuthServiceScript = preload("res://backend/client/nakama_auth.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var online = preload("res://scripts/online_config.gd")
	var saved := ConfigFile.new()
	saved.set_value("user", "nakama_url", "http://192.168.4.71:7350")
	_assert(online.migrate_saved_server(saved, false), "Exported builds should migrate an old private server address")
	_assert(saved.get_value("user", "nakama_url") == online.PUBLIC_URL, "Migrated games should use the hosted server")
	saved.set_value("user", "nakama_url", "http://192.168.4.72:7350")
	_assert(not online.migrate_saved_server(saved, false), "A player may choose a private server after migration")
	var editor_saved := ConfigFile.new()
	editor_saved.set_value("user", "nakama_url", "http://127.0.0.1:7350")
	_assert(not online.migrate_saved_server(editor_saved, true), "Editor settings must remain untouched")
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
