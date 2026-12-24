extends RefCounted

# The Nakama server key identifies the public client and is included in builds.
const LOCAL_URL := "http://127.0.0.1:7350"
const LOCAL_KEY := "stackem-local-server-key"
const PUBLIC_URL := "https://v2202609416975518577.goodsrv.de"
const GOOGLE_DESKTOP_CLIENT_ID := "211663738823-t7i9ov0ccickhi5qje41tio36btqq13l.apps.googleusercontent.com"
const GOOGLE_WEB_CLIENT_ID := "211663738823-e7huhnlcg7b7av9n3tbafe6e08r267gc.apps.googleusercontent.com"
const PUBLIC_KEY := "29b2686d939e4afd47c82674610d00c15024a759e86fa79b27d4dd5890a68a53"

static func default_url(editor: bool) -> String:
	return LOCAL_URL if editor else PUBLIC_URL

static func migrate_saved_server(config: ConfigFile, editor: bool) -> bool:
	if editor or config.get_value("user", "hosted_server_migrated", false):
		return false
	var url := str(config.get_value("user", "nakama_url", "")).strip_edges()
	var private_url := RegEx.new()
	private_url.compile("^https?://(localhost|127\\.[0-9.]+|10\\.[0-9.]+|192\\.168\\.[0-9.]+|172\\.(1[6-9]|2[0-9]|3[01])\\.[0-9.]+)(:[0-9]+)?/?$")
	if private_url.search(url):
		config.set_value("user", "nakama_url", PUBLIC_URL)
	config.set_value("user", "hosted_server_migrated", true)
	return true

static func key_for(url: String) -> String:
	return PUBLIC_KEY if url.strip_edges().trim_suffix("/") == PUBLIC_URL else LOCAL_KEY

static func desktop_google_client_id() -> String:
	var override := OS.get_environment("STACKEM_GOOGLE_CLIENT_ID").strip_edges()
	return override if not override.is_empty() else GOOGLE_DESKTOP_CLIENT_ID
