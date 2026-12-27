extends Node

signal changed
signal guest_session_available(url: String, device: String, token: String)
const STARTERS := ["orange","blue","green","purple","gold","default"]
const CATEGORY_ITEMS := {
	"avatar": ["orange", "blue", "green", "purple", "gold", "crimson_dodecahedron", "cyber_black_icosahedron"],
	"theme": ["default", "cosmic_obsidian"],
	"blocks": ["default", "obsidian_spectrum"],
}
const DEFAULTS := {"avatar":"orange","theme":"default","blocks":"default"}
var owned := STARTERS.duplicate()
var equipped := DEFAULTS.duplicate()
var user_id := ""
var _url := ""
var _token := ""
var _revision := 0
var _busy := false
var _device := ""
var _renew := Callable()


func guest(url: String, device: String, avatar: String):
	_reset_account(url, "", device)
	if avatar in CATEGORY_ITEMS.avatar and avatar in STARTERS:
		equipped.avatar = avatar
	changed.emit()


func restore_guest(url: String, device: String, token: String) -> void:
	if url != _url or device != _device or _busy or _device.is_empty():
		return
	_token = token
	await refresh()


# Multiplayer can open while the menu is still authenticating. Share only
# the exact guest identity, and stop waiting as soon as accounts change.
func guest_session(url: String, device: String) -> String:
	if device.is_empty() or device != _device or url != _url:
		return ""
	var revision := _revision
	if not _busy:
		ensure_connected()
	while _busy and revision == _revision:
		await get_tree().process_frame
	return _token if revision == _revision else ""


func ensure_connected() -> Dictionary:
	# The first menu visit can overlap the initial linked or guest snapshot.
	if _busy and user_id.is_empty():
		var visit := _revision
		while _busy and visit == _revision:
			await get_tree().process_frame
		if visit != _revision:
			return {"ok":false,"error":"Account changed."}
		if user_id.is_empty():
			return {"ok":false,"error":"Inventory unavailable. Try again."}
		return {"ok":true}
	if not _token.is_empty():
		var parts := _token.split(".")
		if parts.size() == 3:
			var json := parts[1].replace("-","+").replace("_","/")
			while json.length() % 4:
				json += "="
			var claims = JSON.parse_string(Marshalls.base64_to_utf8(json))
			if claims is Dictionary and int(claims.get("exp",0)) <= Time.get_unix_time_from_system() + 15:
				if _renew.is_valid():
					if _busy:
						return {"ok":false,"error":"Wait for the current request to finish."}
					var revision := _revision
					_busy = true
					var renewed: String = await _renew.call()
					if revision != _revision:
						return {"ok":false,"error":"Account changed."}
					_busy = false
					if renewed.is_empty():
						return {"ok":false,"error":"Session expired. Reconnect or sign in again."}
					_token = renewed
				else:
					_token = ""
		if not _token.is_empty():
			return {"ok":true} if not user_id.is_empty() else await refresh()
	if _device.is_empty() or _busy:
		return {"ok":false,"error":"Account unavailable."}
	var config = preload("res://scripts/online_config.gd")
	var key := OS.get_environment("NAKAMA_SERVER_KEY")
	if key.is_empty():
		key = config.key_for(_url)
	var identifier := (_url + ":" + _device).sha256_text()
	var revision := _revision
	var http := HTTPRequest.new()
	http.timeout = 10
	http.max_redirects = 0
	add_child(http)
	_busy = true
	var error := http.request(_url + "/v2/account/authenticate/device?create=true",
		["Authorization: Basic " + Marshalls.raw_to_base64((key + ":").to_utf8_buffer()), "Content-Type: application/json"],
		HTTPClient.METHOD_POST, JSON.stringify({"id":identifier}))
	if error == OK:
		var response: Array = await http.request_completed
		if revision == _revision and response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200:
			var session = JSON.parse_string(response[3].get_string_from_utf8())
			if session is Dictionary:
				_token = str(session.get("token",""))
	http.queue_free()
	if revision != _revision:
		return {"ok":false,"error":"Account changed."}
	_busy = false
	if _token.is_empty():
		return {"ok":false,"error":"Unable to connect to your guest account."}
	guest_session_available.emit(_url, _device, _token)
	return await refresh()


func get_equipped(category: String) -> String:
	return equipped.get(category,"default")


func configure(url: String, token: String, renew := Callable()):
	_reset_account(url, token)
	_renew = renew
	changed.emit()
	if not token.is_empty():
		await refresh()


func _reset_account(url: String, token: String, device := "") -> void:
	_revision += 1
	_renew = Callable()
	_device = device
	_url = url
	_token = token
	_busy = false
	user_id = ""
	owned = STARTERS.duplicate()
	equipped = DEFAULTS.duplicate()


func refresh() -> Dictionary:
	# A device guest carries its locally equipped starter into its first
	# inventory request so a fresh account can adopt it. Signing in with an
	# existing account resets the local selection, so nothing is transferred.
	var payload := {}
	if equipped.avatar in STARTERS and equipped.avatar != DEFAULTS.avatar:
		payload.initial_avatar = equipped.avatar
	return await _request("get", payload)


func equip(category: String, id: String) -> Dictionary:
	if _renew.is_valid():
		var connection := await ensure_connected()
		if not connection.ok:
			return connection
	return await _request("equip", {"category":category,"id":id})


func redeem(code: String) -> Dictionary:
	if _renew.is_valid():
		var connection := await ensure_connected()
		if not connection.ok:
			return connection
	return await _request("redeem", {"code":code.strip_edges()})


func _request(action: String, data: Dictionary) -> Dictionary:
	if _token.is_empty():
		return {"ok":false,"error":"Connect your account to customize."}
	if _busy:
		return {"ok":false,"error":"Wait for the current request to finish."}
	_busy = true
	var revision := _revision
	var http := HTTPRequest.new()
	http.timeout = 12
	http.max_redirects = 0
	add_child(http)
	var error := http.request(_url + "/v2/rpc/cosmetics_" + action + "?unwrap=true",
		["Authorization: Bearer " + _token, "Content-Type: application/json"],
		HTTPClient.METHOD_POST, JSON.stringify(data))
	var result := {"ok":false,"error":"Inventory unavailable. Try again."}
	if error == OK:
		var response: Array = await http.request_completed
		if response[1] == 404:
			result.error = "Inventory service unavailable on this server."
		elif response[1] == 401:
			result.error = "Session expired. Sign in again."
		elif response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200:
			var parsed = JSON.parse_string(response[3].get_string_from_utf8())
			if parsed is Dictionary:
				result = parsed
	http.queue_free()
	if revision != _revision:
		return {"ok":false,"error":"Account changed."}
	_busy = false
	if result.get("ok",false):
		return apply_snapshot(result)
	return result


func apply_snapshot(snapshot: Dictionary) -> Dictionary:
	var items = snapshot.get("owned")
	var selection = snapshot.get("equipped")
	if not items is Array or not selection is Dictionary:
		return {"ok":false,"error":"Incomplete inventory."}
	for category in DEFAULTS:
		if selection.get(category) not in CATEGORY_ITEMS[category] or selection[category] not in items:
			return {"ok":false,"error":"Invalid inventory selection."}
	user_id = str(snapshot.get("user_id",""))
	owned.assign(items)
	equipped = selection.duplicate()
	changed.emit()
	return {"ok":true}
