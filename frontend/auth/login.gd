class_name LoginScreen
extends Control

signal continue_requested(mode: String)

const GoogleAdapter = preload("res://frontend/auth/google_auth_adapter.gd")
const SteamAdapter = preload("res://frontend/auth/steam_auth_adapter.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")
const OnlineConfig = preload("res://scripts/online_config.gd")

@onready var auth = $NakamaAuth
@onready var google_button: Button = $Layout/Card/Content/GoogleButton
@onready var steam_button: Button = $Layout/Card/Content/SteamButton
@onready var guest_button: Button = $Layout/Card/Content/GuestButton
@onready var status_label: Label = $Layout/Card/Content/Status
@onready var developer_panel: VBoxContainer = $Layout/Card/Content/DeveloperPanel
@onready var provider_select: OptionButton = $Layout/Card/Content/DeveloperPanel/Provider
@onready var token_input: LineEdit = $Layout/Card/Content/DeveloperPanel/Token
@onready var username_input: LineEdit = $Layout/Card/Content/DeveloperPanel/Username

var google_available := false
var steam_available := false
var _google_adapter = GoogleAdapter.new()
var _steam_adapter = SteamAdapter.new()
var _web_adapter: Node
var _continuing = false


func _enter_tree() -> void:
	$NakamaAuth.set_script(load("res://backend/client/nakama_auth.gd"))


func _ready() -> void:
	theme = StackTheme.create()
	if OS.has_feature("web"):
		$Layout/Card/Content/DeveloperToggle.hide()
		steam_button.hide()
		google_available = not OnlineConfig.GOOGLE_WEB_CLIENT_ID.is_empty()
		google_button.visible = google_available
		if google_available:
			_web_adapter = preload("res://frontend/auth/google_web.gd").new()
			add_child(_web_adapter)
			_web_adapter.token_received.connect(func(token): submit_provider_token("google", token))
			_web_adapter.failed.connect(func(message): show_provider_error("google", message))
			_web_adapter.start(OnlineConfig.GOOGLE_WEB_CLIENT_ID, google_button)
		auth.authentication_succeeded.connect(_on_authentication_succeeded)
		auth.authentication_failed.connect(_on_authentication_failed)
		guest_button.pressed.connect(_continue_as_guest)
		guest_button.grab_focus.call_deferred()
		_set_busy(false, "Sign in to sync your account, or play as a guest." if google_available else "Play as a guest. Progress is stored in this browser when available.")
		if await _restore_account():
			_continue.call_deferred("authenticated")
		return
	for plugin_name in GoogleAdapter.GOOGLE_PLUGIN_SINGLETONS:
		if Engine.has_singleton(plugin_name):
			var plugin = Engine.get_singleton(plugin_name)
			google_available = plugin.has_method("sign_in") and plugin.has_signal("id_token_received")
			if google_available:
				break
	google_available = google_available or (not OS.has_feature("mobile") and not OnlineConfig.desktop_google_client_id().is_empty() and (auth.server_url == OnlineConfig.PUBLIC_URL or not OS.get_environment("STACKEM_GOOGLE_DESKTOP_SECRET").is_empty()))
	steam_available = Engine.has_singleton("Steam") and Engine.get_singleton("Steam").has_method("getAuthSessionTicket")
	if not google_available:
		google_button.text = "Google sign in unavailable"
	if not steam_available:
		steam_button.text = "Steam sign in unavailable"
	if not google_available and not steam_available:
		guest_button.theme_type_variation = &"PrimaryButton"
		google_button.theme_type_variation = &"QuietButton"
		status_label.text = "Guests can play solo or join a room. Infinite shares your best height and player name with the configured server."
	_set_busy(false, status_label.text)
	google_button.pressed.connect(_google_adapter.begin_sign_in.bind(self))
	steam_button.pressed.connect(_steam_adapter.begin_sign_in.bind(self))
	guest_button.pressed.connect(_continue_as_guest)
	$Layout/Card/Content/DeveloperToggle.visible = not preload("res://scripts/playtest.gd").restricted()
	$Layout/Card/Content/DeveloperToggle.toggled.connect(
		func(show_developer: bool): developer_panel.visible = show_developer and not preload("res://scripts/playtest.gd").restricted()
	)
	$Layout/Card/Content/DeveloperPanel/Submit.pressed.connect(_submit_development_token)
	_google_adapter.token_received.connect(submit_provider_token)
	_steam_adapter.token_received.connect(submit_provider_token)
	_google_adapter.failed.connect(show_provider_error)
	_steam_adapter.failed.connect(show_provider_error)
	auth.authentication_succeeded.connect(_on_authentication_succeeded)
	auth.authentication_failed.connect(_on_authentication_failed)

	if await _restore_account():
		status_label.text = "Welcome back. Restoring your session..."
		_continue.call_deferred("authenticated")
	else:
		var first_button = google_button if google_available else (steam_button if steam_available else guest_button)
		first_button.grab_focus.call_deferred()


func _restore_account() -> bool:
	if auth.is_authenticated():
		return true
	if not auth.can_renew(auth.session):
		return false
	_set_busy(true, "Restoring your session...")
	var token: String = await auth.renew_session()
	if token.is_empty():
		_set_busy(false, "Could not restore your session. Sign in again.")
		return false
	return true


func submit_provider_token(provider: String, token: String) -> void:
	var clean_token = token.strip_edges()
	if clean_token.is_empty():
		_set_busy(false, "Paste a provider token before authenticating.")
		return
	_set_busy(true, "Signing in with %s..." % provider.capitalize())
	var username = username_input.text.strip_edges()
	var error = auth.authenticate(provider, clean_token, username)
	if error != OK:
		_set_busy(false, "Could not start sign-in: %s" % error_string(error))


func show_provider_error(provider: String, message: String) -> void:
	_set_busy(false, "%s: %s" % [provider.capitalize(), message])


func _submit_development_token() -> void:
	if preload("res://scripts/playtest.gd").restricted():
		return
	var provider = "google" if provider_select.selected == 0 else "steam"
	submit_provider_token(provider, token_input.text)


func _continue_as_guest() -> void:
	_continue("guest")


func _on_authentication_succeeded(_session: Dictionary) -> void:
	_set_busy(false, "Signed in. Loading the game...")
	_continue("authenticated")


func _on_authentication_failed(message: String) -> void:
	_set_busy(false, message)


func _set_busy(busy: bool, message: String) -> void:
	if is_instance_valid(_web_adapter):
		_web_adapter.set_busy(busy)
	google_button.disabled = busy or not google_available
	steam_button.disabled = busy or not steam_available
	guest_button.disabled = busy
	$Layout/Card/Content/DeveloperToggle.disabled = busy
	$Layout/Card/Content/DeveloperPanel/Submit.disabled = busy
	status_label.text = message


func _continue(mode: String) -> void:
	if _continuing:
		return
	_continuing = true
	_set_busy(true, "Opening the stacking table...")
	continue_requested.emit(mode)


func set_login_visible(show_login: bool) -> void:
	if not show_login:
		_continuing = true
	visible = show_login
	if is_instance_valid(_web_adapter):
		_web_adapter.set_visible(show_login)


func reset_for_sign_in() -> void:
	_continuing = false
	_set_busy(false, "Sign in to sync your account, or play as a guest.")
	set_login_visible(true)
