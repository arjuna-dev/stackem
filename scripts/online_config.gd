extends RefCounted

# The Nakama server key identifies the public client and is included in builds.
const LOCAL_URL := "http://127.0.0.1:7350"
const LOCAL_KEY := "stackem-local-server-key"
const PUBLIC_URL := "https://v2202609416975518577.goodsrv.de"
const GOOGLE_DESKTOP_CLIENT_ID := "211663738823-t7i9ov0ccickhi5qje41tio36btqq13l.apps.googleusercontent.com"
const GOOGLE_WEB_CLIENT_ID := "211663738823-e7huhnlcg7b7av9n3tbafe6e08r267gc.apps.googleusercontent.com"
const PUBLIC_KEY := "29b2686d939e4afd47c82674610d00c15024a759e86fa79b27d4dd5890a68a53"

static func default_url(_editor: bool) -> String:
	return PUBLIC_URL

static func gameplay_url() -> String:
	var isolated := OS.get_environment("STACKEM_URL").strip_edges().trim_suffix("/")
	return PUBLIC_URL if isolated.is_empty() else isolated

static func key_for(url: String) -> String:
	return PUBLIC_KEY if url.strip_edges().trim_suffix("/") == PUBLIC_URL else LOCAL_KEY

static func desktop_google_client_id() -> String:
	var override := OS.get_environment("STACKEM_GOOGLE_CLIENT_ID").strip_edges()
	return override if not override.is_empty() else GOOGLE_DESKTOP_CLIENT_ID
