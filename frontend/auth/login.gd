class_name LoginScreen
extends Control

signal continue_requested(mode: String)

const GoogleAdapter = preload("res://frontend/auth/google_auth_adapter.gd")
const SteamAdapter = preload("res://frontend/auth/steam_auth_adapter.gd")

@onready var auth = $NakamaAuth
@onready var google_button: Button = $Layout/Card/Content/GoogleButton
@onready var steam_button: Button = $Layout/Card/Content/SteamButton
@onready var guest_button: Button = $Layout/Card/Content/GuestButton
@onready var status_label: Label = $Layout/Card/Content/Status
@onready var developer_panel: VBoxContainer = $Layout/Card/Content/DeveloperPanel
@onready var provider_select: OptionButton = $Layout/Card/Content/DeveloperPanel/Provider
@onready var token_input: LineEdit = $Layout/Card/Content/DeveloperPanel/Token
@onready var username_input: LineEdit = $Layout/Card/Content/DeveloperPanel/Username

var _google_adapter = GoogleAdapter.new()
var _steam_adapter = SteamAdapter.new()


func _ready() -> void:
	google_button.pressed.connect(_google_adapter.begin_sign_in.bind(self))
	steam_button.pressed.connect(_steam_adapter.begin_sign_in.bind(self))
	guest_button.pressed.connect(_continue_as_guest)
	$Layout/Card/Content/DeveloperToggle.toggled.connect(
		func(visible: bool): developer_panel.visible = visible
	)
	$Layout/Card/Content/DeveloperPanel/Submit.pressed.connect(_submit_development_token)
	_google_adapter.token_received.connect(submit_provider_token)
	_steam_adapter.token_received.connect(submit_provider_token)
	_google_adapter.failed.connect(show_provider_error)
	_steam_adapter.failed.connect(show_provider_error)
	auth.authentication_succeeded.connect(_on_authentication_succeeded)
	auth.authentication_failed.connect(_on_authentication_failed)

	if auth.is_authenticated():
		status_label.text = "Welcome back. Restoring your session..."
		continue_requested.emit.call_deferred("authenticated")


func submit_provider_token(provider: String, token: String) -> void:
	_set_busy(true, "Signing in with %s..." % provider.capitalize())
	var username = username_input.text.strip_edges()
	var error = auth.authenticate(provider, token, username)
	if error != OK:
		_set_busy(false, "Could not start sign-in: %s" % error_string(error))


func show_provider_error(provider: String, message: String) -> void:
	_set_busy(false, "%s: %s" % [provider.capitalize(), message])


func _submit_development_token() -> void:
	var provider = "google" if provider_select.selected == 0 else "steam"
	submit_provider_token(provider, token_input.text)


func _continue_as_guest() -> void:
	continue_requested.emit("guest")


func _on_authentication_succeeded(_session: Dictionary) -> void:
	_set_busy(false, "Signed in. Loading the game...")
	continue_requested.emit("authenticated")


func _on_authentication_failed(message: String) -> void:
	_set_busy(false, message)


func _set_busy(busy: bool, message: String) -> void:
	google_button.disabled = busy
	steam_button.disabled = busy
	guest_button.disabled = busy
	status_label.text = message
