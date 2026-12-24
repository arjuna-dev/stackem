extends SceneTree

class FakeAuth:
	var session := {"token": "test-token"}
	var server_url := "https://example.test"
	var cleared := false
	func account_identity() -> String:
		return "PlayerOne"
	func clear_session() -> void:
		cleared = true
		session.clear()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var auth = load("res://backend/client/nakama_auth.gd").new()
	var payload := Marshalls.utf8_to_base64(JSON.stringify({"email":"player@example.com", "name":"Player"})).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")
	var identity: String = auth.identity_from_google_token("header." + payload + ".signature")
	assert(identity == "player@example.com", "Google account email must be captured")
	assert(auth.identity_from_google_token("bad") == "", "Invalid tokens must not show an account")
	auth.session = {"token":"header." + Marshalls.utf8_to_base64(JSON.stringify({"usn":"random123"})) + ".signature",
		"google_name":"Alex Player", "account_identity":"player@example.com"}
	assert(auth.account_identity() == "Alex Player", "Show the player name before the profile loads")
	auth.session.player_name = "TowerBuilder"
	assert(auth.account_identity() == "TowerBuilder", "Use the saved player name on return")
	var menu = load("res://frontend/menu/game_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.set_account("PlayerOne", true)
	assert(menu.name_button.text == "PlayerOne", "Signed-in player name must be visible")
	assert(not menu.name_button.text.contains("@"), "Email must not be shown as the player name")
	assert(menu.account_button.text == "Sign out", "Sign out must be available")
	var clicked := {"value": false}
	menu.account_action_requested.connect(func(): clicked.value = true)
	menu.account_button.pressed.emit()
	assert(clicked.value, "Account action must be wired")
	menu.set_account("", false)
	assert(menu.account_button.text == "Sign in", "Guests must be able to sign in")
	menu.queue_free()
	auth.free()
	var app = load("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	await process_frame
	var fake = FakeAuth.new()
	app.login.auth = fake
	app._enter_game("authenticated")
	assert(app.arena.lobby_name.text == "PlayerOne", "Show the player name before entering a room")
	assert(app.arena.lobby_name.get_theme_font("font") is FontVariation, "Emphasize the player name in the lobby")
	assert(app.arena.transport.account_token == "test-token", "Signed-in session must reach online play")
	app._account_action()
	assert(fake.cleared, "Sign out must clear the saved session")
	assert(app.arena.transport.account_token.is_empty(), "Sign out must clear the online token")
	assert(app.login.visible and not app.menu.visible, "Sign out must return to login")
	app.queue_free()
	await process_frame
	print("Account menu passed")
	quit()
