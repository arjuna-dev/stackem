class_name GoogleAuthAdapter
extends RefCounted

signal token_received(provider: String, token: String)
signal failed(provider: String, message: String)

const GOOGLE_PLUGIN_SINGLETONS = ["GoogleSignIn", "GodotGoogleSignIn"]
const OnlineConfig = preload("res://scripts/online_config.gd")


func begin_sign_in(_owner: Node) -> void:
	for singleton_name in GOOGLE_PLUGIN_SINGLETONS:
		if not Engine.has_singleton(singleton_name):
			continue
		var plugin = Engine.get_singleton(singleton_name)
		if plugin.has_signal("id_token_received"):
			plugin.id_token_received.connect(_on_id_token_received, CONNECT_ONE_SHOT)
		if plugin.has_signal("sign_in_failed"):
			plugin.sign_in_failed.connect(_on_sign_in_failed, CONNECT_ONE_SHOT)
		if plugin.has_method("sign_in"):
			plugin.sign_in()
			return

	if not OS.has_feature("web") and not OS.has_feature("mobile") and not OnlineConfig.desktop_google_client_id().is_empty():
		var flow = preload("res://frontend/auth/google_desktop.gd").new()
		_owner.add_child(flow)
		flow.token_received.connect(func(token): _on_id_token_received(token); flow.queue_free())
		flow.failed.connect(func(message): _on_sign_in_failed(message); flow.queue_free())
		flow.begin(_owner.auth.server_url, _owner.auth.server_key)
		return

	failed.emit(
		"google",
		"Google Sign-In is not configured in this build. Use the development token panel or install a Google Sign-In plugin."
	)


func _on_id_token_received(token: String) -> void:
	token_received.emit("google", token)


func _on_sign_in_failed(message = "Google Sign-In failed") -> void:
	failed.emit("google", str(message))
