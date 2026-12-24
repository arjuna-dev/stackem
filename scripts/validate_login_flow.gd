extends SceneTree

const SteamAdapter = preload("res://frontend/auth/steam_auth_adapter.gd")
const OnlineConfig = preload("res://scripts/online_config.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(OnlineConfig.desktop_google_client_id().ends_with(".apps.googleusercontent.com"), "Desktop builds need the Google client ID")
	var desktop_flow = load("res://frontend/auth/google_desktop.gd").new()
	root.add_child(desktop_flow)
	desktop_flow.verifier = "verifier"
	desktop_flow.redirect = "http://127.0.0.1:1234/"
	_assert(desktop_flow.build_exchange_payload("code") == {"code":"code", "verifier":"verifier", "redirect":"http://127.0.0.1:1234/"}, "Desktop exchange must send the callback details")
	desktop_flow.free()
	var login_scene = load("res://frontend/auth/login.tscn")
	_assert(login_scene != null, "Login scene must load")

	var login = login_scene.instantiate()
	root.add_child(login)
	await process_frame

	_assert(login.has_node("Layout/Card/Content/GoogleButton"), "Google login button is missing")
	_assert(login.has_node("Layout/Card/Content/SteamButton"), "Steam login button is missing")
	_assert(login.has_node("Layout/Card/Content/GuestButton"), "Guest entry is missing")
	_assert(login.has_node("Layout/Card/Content/Status"), "Authentication status is missing")
	_assert(login.has_method("submit_provider_token"), "Provider token handoff is missing")
	_assert(login.has_method("show_provider_error"), "Provider errors cannot reach the UI")

	var google_button: Button = login.get_node("Layout/Card/Content/GoogleButton")
	var steam_button: Button = login.get_node("Layout/Card/Content/SteamButton")
	var guest_button: Button = login.get_node("Layout/Card/Content/GuestButton")
	_assert(not google_button.text.is_empty(), "Google button needs a visible label")
	_assert(not steam_button.text.is_empty(), "Steam button needs a visible label")
	var result = {"mode": ""}
	login.continue_requested.connect(func(mode: String): result.mode = mode)
	login.call("_continue_as_guest")
	_assert(result.mode == "guest", "Guest entry must request the offline game")
	var steam_adapter = SteamAdapter.new()
	_assert(
		steam_adapter.encode_ticket_buffer(PackedByteArray([1, 2, 3])) == "010203",
		"Steam tickets must be hex encoded for Nakama"
	)

	print("[login validate] provider buttons, guest path, and token handoff passed")
	login.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
