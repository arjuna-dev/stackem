extends Node

signal received(data: Dictionary)
signal guest_authenticated(url: String, device: String, token: String)
signal offline
signal invitations_changed

const LOCAL := "http://127.0.0.1:7350"
const CLIENT_KEY := "stackem-local-server-key"
const OnlineConfig = preload("res://scripts/online_config.gd")
var player_name := "Player"
var account_token := ""
var account_url := ""
var device_id := ""
var peer := WebSocketPeer.new()
var auth := HTTPRequest.new()
var endpoint := ""
var party_id := ""
var match_id := ""
var queue: Array[Dictionary] = []
var joining := false
var avatar := "orange"
var public_capacity := 2
var public_mode := ""
var public_retries := 0
var deadline := 0
var cid := 0
var authenticating := false
var auth_revision := 0


func _ready() -> void:
	add_child(auth)
	auth.timeout = 8
	auth.request_completed.connect(_authenticated)
	set_process(false)


func reset() -> void:
	auth_revision += 1
	auth.cancel_request()
	authenticating = false
	peer.close()
	peer = WebSocketPeer.new()
	party_id = ""
	match_id = ""
	joining = false
	public_mode = ""
	public_retries = 0
	deadline = 0
	queue.clear()
	set_process(false)


func _failed() -> void:
	reset()
	offline.emit()


func send(url: String, data: Dictionary) -> void:
	url = url.strip_edges().trim_suffix("/")
	if endpoint != url:
		reset()
		endpoint = url
	if data.action in ["create", "join", "public"]:
		if joining or not match_id.is_empty():
			return
		joining = true
	if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_dispatch(data)
		return
	queue.append(data)
	if is_processing():
		return
	deadline = Time.get_ticks_msec() + 12000
	set_process(true)
	if not account_token.is_empty() and endpoint == account_url:
		_connect_socket(account_token)
		return
	if not (endpoint.begins_with("http://") or endpoint.begins_with("https://")):
		_failed()
		return
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory:
		authenticating = true
		var revision := auth_revision
		var token: String = await inventory.guest_session(endpoint, device_id)
		if revision != auth_revision:
			return
		if not token.is_empty():
			authenticating = false
			_connect_socket(token)
			return
	var key := OS.get_environment("NAKAMA_SERVER_KEY")
	if key.is_empty():
		key = OnlineConfig.key_for(endpoint)
	var headers := ["Content-Type: application/json", "Authorization: Basic " + Marshalls.raw_to_base64((key + ":").to_utf8_buffer())]
	# Keep guest identities distinct across servers. Never send the saved local secret.
	var identifier := (endpoint + ":" + device_id).sha256_text()
	authenticating = true
	var error := auth.request(endpoint + "/v2/account/authenticate/device?create=true",
		headers, HTTPClient.METHOD_POST, JSON.stringify({"id":identifier}))
	if error != OK:
		_failed()


func _authenticated(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	authenticating = false
	if result != HTTPRequest.RESULT_SUCCESS or status != 200:
		_failed()
		return
	var session = JSON.parse_string(body.get_string_from_utf8())
	if not session is Dictionary or not session.has("token"):
		_failed()
		return
	_connect_socket(session.token)
	guest_authenticated.emit(endpoint,device_id,session.token)


func _connect_socket(token: String) -> void:
	peer.inbound_buffer_size = 1048576
	peer.outbound_buffer_size = 1048576
	var url := "ws" + endpoint.substr(4) + "/ws?format=json&token=" + token.uri_encode()
	if peer.connect_to_url(url) != OK:
		_failed()


func _write(envelope: Dictionary) -> void:
	cid += 1
	envelope.cid = str(cid)
	if peer.send_text(JSON.stringify(envelope)) != OK:
		_failed()


const Contract = preload("res://mode_rules.json")


func _dispatch(data: Dictionary) -> void:
	if data.action in ["create","join","public","limits"]:
		data = data.duplicate()
		data.protocol = Contract.data.protocol
		data.rules_version = Contract.data.rules_version
	avatar = data.get("avatar",avatar)
	if data.action == "public":
		public_capacity = int(data.get("capacity",2))
		public_mode = str(data.mode)
	if data.action in ["create","join","public","score","scores","limits"]:
		_write({"rpc":{"id":"stackem_arena","payload":JSON.stringify(data)}})
	elif data.action == "leave":
		reset()
	elif not match_id.is_empty():
		var encoded := Marshalls.raw_to_base64(JSON.stringify(data,"",true,true).to_utf8_buffer())
		_write({"match_data_send":{"match_id":match_id,"op_code":1,"data":encoded,"reliable":true}})


func _process(_delta: float) -> void:
	if deadline and Time.get_ticks_msec() > deadline:
		_failed()
		return
	if authenticating:
		return
	peer.poll()
	if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_failed()
		return
	if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	deadline = 0
	while not queue.is_empty():
		_dispatch(queue.pop_front())
	while peer.get_available_packet_count():
		var packet = JSON.parse_string(peer.get_packet().get_string_from_utf8())
		if packet is Dictionary:
			_handle(packet)


func _handle(packet: Dictionary) -> void:
	if packet.has("notifications"):
		for notification in packet.notifications.get("notifications", []):
			if notification.get("code") in [100,101]:
				invitations_changed.emit()
				break
		return
	var event
	if packet.has("error"):
		event = {"event":"error","message":packet.error.get("message","Room unavailable.")}
	elif packet.has("rpc"):
		event = JSON.parse_string(packet.rpc.payload)
		if event is Dictionary and event.get("event") in ["room", "limits"]:
			if event.get("protocol", -1) != Contract.data.protocol or event.get("rules_version", -1) != Contract.data.rules_version:
				event = {"event":"error","message":"Multiplayer version mismatch. Update the game and server."}
		if event is Dictionary and event.get("event") == "room":
			match_id = event.match_id
			_write({"match_join":{"match_id":match_id,"metadata":{"name":player_name,"avatar":avatar}}})
			return
	elif packet.has("match_data") and packet.match_data.match_id == match_id:
		event = JSON.parse_string(Marshalls.base64_to_raw(packet.match_data.data).get_string_from_utf8())
	else:
		return
	if event is Dictionary:
		if event.event == "travel":
			joining = true
			party_id = match_id
			match_id = event.match_id
			_write({"match_join":{"match_id":match_id,"metadata":{"name":player_name,"avatar":avatar}}})
			return
		if event.event in ["home_party","error"] and not party_id.is_empty() and (event.event == "home_party" or joining):
			_write({"match_leave":{"match_id":match_id}})
			match_id = party_id
			party_id = ""
			joining = false
			_dispatch({"action":"resume"})
			return
		if event.event == "error" and joining:
			if not match_id.is_empty() and not public_mode.is_empty() and public_retries < 6:
				match_id = ""
				public_retries += 1
				_dispatch({"action":"public","mode":public_mode,"capacity":public_capacity})
				return
			match_id = ""
			joining = false
			public_mode = ""
		if event.event == "joined":
			joining = false
			public_mode = ""
			public_retries = 0
		if event.event == "scores" and not event.get("records") is Array:
			event.records = []
		received.emit(event)
