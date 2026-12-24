extends Node

const OnlineConfig = preload("res://scripts/online_config.gd")

signal token_received(token: String)
signal failed(message: String)

var server := TCPServer.new()
var peer: StreamPeerTCP
var request := HTTPRequest.new()
var verifier := ""
var state := ""
var redirect := ""
var client_id := ""
var deadline := 0
var exchange_url := ""
var exchange_key := ""
var exchange_code := ""
var phase := ""


func _ready():
	add_child(request)
	request.request_completed.connect(_completed)


func begin(server_url := "", server_key := "") -> void:
	exchange_url = server_url.trim_suffix("/")
	exchange_key = server_key
	client_id = OnlineConfig.desktop_google_client_id()
	if client_id.is_empty():
		_fail("Google sign-in needs a desktop OAuth client ID.")
		return
	if server.listen(0, "127.0.0.1") != OK:
		_fail("Could not open the local sign-in connection.")
		return
	var crypto := Crypto.new()
	verifier = Marshalls.raw_to_base64(crypto.generate_random_bytes(32)).replace("+","-").replace("/","_").replace("=","")
	state = Marshalls.raw_to_base64(crypto.generate_random_bytes(32)).uri_encode()
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(verifier.to_utf8_buffer())
	var challenge := Marshalls.raw_to_base64(hash_ctx.finish()).replace("+","-").replace("/","_").replace("=","")
	redirect = "http://127.0.0.1:%d/" % server.get_local_port()
	var url := "https://accounts.google.com/o/oauth2/v2/auth?response_type=code&client_id=%s&redirect_uri=%s&scope=openid%%20email%%20profile&state=%s&code_challenge=%s&code_challenge_method=S256" % [client_id.uri_encode(), redirect.uri_encode(), state.uri_encode(), challenge]
	deadline = Time.get_ticks_msec() + 180000
	set_process(true)
	if OS.shell_open(url) != OK:
		_fail("Could not open the sign-in page.")


func _process(_delta):
	if Time.get_ticks_msec() > deadline:
		_fail("Google sign-in timed out.")
		return
	if server.is_connection_available():
		peer = server.take_connection()
	if not peer or peer.get_available_bytes() == 0:
		return
	var text := peer.get_utf8_string(peer.get_available_bytes())
	if not text.contains("\r\n"):
		return
	var target := text.get_slice(" ", 1)
	var params := {}
	for pair in target.get_slice("?", 1).split("&"):
		var key := pair.get_slice("=", 0).uri_decode()
		params[key] = pair.substr(pair.find("=")+1).uri_decode()
	peer.put_data("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: close\r\n\r\nYou can return to Stack'em.".to_utf8_buffer())
	peer = null
	server.stop()
	set_process(false)
	if params.get("state","") != state or not params.has("code"):
		_fail("Google sign-in was cancelled or could not be verified.")
		return
	exchange_code = params.code
	if OS.get_environment("STACKEM_GOOGLE_DESKTOP_SECRET").is_empty():
		_start_server_exchange()
		return
	var fields := {"grant_type":"authorization_code","code":params.code,"client_id":client_id,"redirect_uri":redirect,"code_verifier":verifier}
	var secret := OS.get_environment("STACKEM_GOOGLE_DESKTOP_SECRET")
	if not secret.is_empty():
		fields.client_secret = secret
	var form := PackedStringArray()
	for key in fields:
		form.append(str(key).uri_encode() + "=" + str(fields[key]).uri_encode())
	phase = "direct"
	if request.request("https://oauth2.googleapis.com/token", ["Content-Type: application/x-www-form-urlencoded"], HTTPClient.METHOD_POST, "&".join(form)) != OK:
		_fail("Could not exchange the Google authorization code.")


func _completed(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray):
	var data = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or status != 200 or not data is Dictionary:
		_fail("Google could not complete sign-in.")
		return
	if phase == "guest":
		if not data.has("token"):
			_fail("Could not connect to the sign-in server.")
			return
		phase = "exchange"
		var headers := ["Content-Type: application/json", "Authorization: Bearer " + str(data.token)]
		var payload := JSON.stringify(JSON.stringify(build_exchange_payload(exchange_code)))
		if request.request(exchange_url + "/v2/rpc/desktop_google_exchange", headers, HTTPClient.METHOD_POST, payload) != OK:
			_fail("Could not reach the sign-in server.")
		return
	if phase == "exchange":
		data = JSON.parse_string(str(data.get("payload", "")))
	if not data is Dictionary or not data.has("id_token"):
		_fail("Google could not complete sign-in.")
		return
	token_received.emit(data.id_token)


func build_exchange_payload(code: String) -> Dictionary:
	return {"code":code, "verifier":verifier, "redirect":redirect}


func _start_server_exchange() -> void:
	if not exchange_url.begins_with("https://") or exchange_key.is_empty():
		_fail("Google sign-in needs a secure Stack'em server.")
		return
	var config := ConfigFile.new()
	config.load("user://arena.cfg")
	var device := str(config.get_value("user", "token", ""))
	if device.is_empty():
		device = Crypto.new().generate_random_bytes(24).hex_encode()
		config.set_value("user", "token", device)
		config.save("user://arena.cfg")
	var headers := ["Content-Type: application/json", "Authorization: Basic " + Marshalls.utf8_to_base64(exchange_key + ":")]
	phase = "guest"
	var identifier := (exchange_url + ":" + device).sha256_text()
	if request.request(exchange_url + "/v2/account/authenticate/device?create=true", headers, HTTPClient.METHOD_POST, JSON.stringify({"id":identifier})) != OK:
		_fail("Could not connect to the sign-in server.")


func _fail(message: String):
	server.stop()
	set_process(false)
	failed.emit(message)
