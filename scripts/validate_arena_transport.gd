extends SceneTree

# Capture outgoing envelopes without contacting a server.
class Client extends "res://frontend/multiplayer/nakama_arena.gd":
	var connected := ""
	func _connect_socket(token: String):
		connected = token
	var sent := []
	func _write(envelope: Dictionary) -> void:
		sent.append(envelope)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var online_config = load("res://scripts/online_config.gd")
	assert(online_config != null, "Online builds need a default server configuration")
	assert(online_config.default_url(false).begins_with("https://"), "Exported builds need a secure public server")
	assert(online_config.default_url(true) == online_config.PUBLIC_URL, "Editor gameplay must also use the public server")
	assert(online_config.key_for(online_config.default_url(false)) != online_config.LOCAL_KEY, "Public and local servers use their own client keys")
	var client := Client.new()
	root.add_child(client)
	var events := []
	client.received.connect(func(event): events.append(event))
	client.joining = true
	client._dispatch({"action":"join","code":"ABCDEFGH"})
	assert(client.sent[0].rpc.id == "stackem_arena")
	assert(JSON.parse_string(client.sent[0].rpc.payload).code == "ABCDEFGH")
	for incompatible in [{"event":"room","match_id":"blocked"},{"event":"room","protocol":2,"rules_version":99,"match_id":"blocked"}]:
		client._handle({"rpc":{"payload":JSON.stringify(incompatible)}})
		assert(events.back().event == "error" and client.sent.size() == 1, "Reject incompatible room before joining")
		events.clear()
		client.joining = true
	client._handle({"rpc":{"payload":JSON.stringify({"event":"room","protocol":2,"rules_version":1,"match_id":"A"})}})
	assert(client.sent[1].match_join.match_id == "A")
	var packet := {"match_id":"B","data":Marshalls.utf8_to_base64(JSON.stringify({"event":"joined"}))}
	client._handle({"match_data":packet})
	assert(events.is_empty() and client.joining)
	packet.match_id = "A"
	client._handle({"match_data":packet})
	assert(events.size() == 1 and events[0].event == "joined" and not client.joining)
	client._dispatch({"action":"drop"})
	assert(client.sent[2].match_data_send.match_id == "A")
	client._dispatch({"action":"leave"})
	client._handle({"match_data":packet})
	assert(client.match_id.is_empty() and events.size() == 1)
	client.joining = true
	client._handle({"error":{"message":"Room unavailable."}})
	assert(not client.joining and events.back().event == "error")
	client.joining = true
	client._dispatch({"action":"public","mode":"coop"})
	client._handle({"rpc":{"payload":JSON.stringify({"event":"room","protocol":2,"rules_version":1,"match_id":"B"})}})
	var sent_before := client.sent.size()
	client._handle({"error":{"message":"Room unavailable."}})
	assert(client.joining and client.sent.size() == sent_before + 1, "Public joins retry when a room fills")
	assert(JSON.parse_string(client.sent.back().rpc.payload).action == "public")
	assert(client.has_signal("invitations_changed"), "Socket notifications must wake the inbox")
	var wakes := []
	client.invitations_changed.connect(func(): wakes.append(true))
	client._handle({"notifications":{"notifications":[{"code":101}]}})
	assert(wakes.size() == 1)
	var inventory = root.get_node("Cosmetics")
	assert(inventory.has_method("guest_session"), "Lobby must reuse a pending guest login")
	var url := "http://127.0.0.1:1"
	inventory.guest(url,"fixture","orange")
	inventory._busy = true
	client.device_id = "fixture"
	client.reset()
	client.send(url,{"action":"limits"})
	assert(client.connected.is_empty() and client.authenticating)
	inventory._token = "guest"
	inventory._busy = false
	await process_frame
	await process_frame
	assert(client.connected == "guest")
	assert(await inventory.guest_session(url,"other") == "")
	assert(await inventory.guest_session("http://127.0.0.1:2","fixture") == "")
	client.reset()
	client.connected = ""
	inventory._busy = true
	client.send(url,{"action":"limits"})
	client.reset()
	inventory.configure("","")
	await process_frame
	await process_frame
	assert(client.connected.is_empty() and not client.is_processing())
	client.free()
	print("Arena transport passed")
	quit()
