extends SceneTree

# Capture outgoing envelopes without contacting a server.
class Client extends "res://frontend/multiplayer/nakama_arena.gd":
	var sent := []
	func _write(envelope: Dictionary) -> void:
		sent.append(envelope)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var client := Client.new()
	root.add_child(client)
	var events := []
	client.received.connect(func(event): events.append(event))
	client.joining = true
	client._dispatch({"action":"join","code":"ABCDEFGH"})
	assert(client.sent[0].rpc.id == "stackem_arena")
	assert(JSON.parse_string(client.sent[0].rpc.payload).code == "ABCDEFGH")
	client._handle({"rpc":{"payload":JSON.stringify({"event":"room","match_id":"A"})}})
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
	client.free()
	print("Arena transport passed")
	quit()
