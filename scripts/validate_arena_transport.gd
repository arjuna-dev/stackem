extends SceneTree

# Capture outgoing envelopes without contacting a server.
class Client extends "res://frontend/multiplayer/nakama_arena.gd":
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
	client.free()
	print("Arena transport passed")
	quit()
