class_name LiveRaceController
extends Node

const OP_STATE = 1
const OP_READY = 4
const OP_LIVE_DROP = 8
const OP_LIVE_SNAPSHOT = 9

const SETTLE_POLL_SEC = 0.25
const SETTLE_MAX_POLLS = 32

var socket
var game
var hud
var local_user_id := ""
var state: Dictionary = {}
var _snapshot_generation := 0


func setup(socket_client, game_node, hud_node) -> void:
	socket = socket_client
	game = game_node
	hud = hud_node
	local_user_id = socket.local_user_id
	socket.match_data_received.connect(_on_match_data)
	hud.ready_pressed.connect(_send_ready)
	game.set_multiplayer_controller(self)
	hud.visible = true
	hud.set_status("Live race joined. Ready up when everyone arrives.")


func request_local_drop(
	piece_index: int,
	asset_index: int,
	transform: Transform3D
) -> void:
	var progress: Dictionary = state.get("live_progress", {}).get(
		local_user_id,
		{}
	)
	if state.get("phase", "") != "playing" or progress.get("settling", false):
		hud.set_status("Wait for your previous piece to settle.")
		return
	if int(progress.get("piece_index", -1)) != piece_index:
		hud.set_status("Synchronizing your race position...")
		return
	var quaternion = transform.basis.get_rotation_quaternion()
	socket.send_match_data(
		OP_LIVE_DROP,
		JSON.stringify({
			"piece_index": piece_index,
			"asset_index": asset_index,
			"transform": {
				"origin": [transform.origin.x, transform.origin.y, transform.origin.z],
				"quaternion": [quaternion.x, quaternion.y, quaternion.z, quaternion.w],
			},
		}).to_utf8_buffer()
	)
	game.set_multiplayer_turn_enabled(false)
	hud.set_status("Drop submitted. Settling your tower...")


func _send_ready() -> void:
	socket.send_match_data(OP_READY, "true".to_utf8_buffer())
	hud.set_ready_enabled(false)
	hud.set_status("Ready. Waiting for the other racers...")


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if not payload is Dictionary:
		return
	if op_code == OP_STATE:
		_apply_state(payload)
	elif (
		op_code == OP_LIVE_DROP
		and payload.get("user_id", "") == local_user_id
	):
		game.apply_authoritative_drop(payload)
		_schedule_snapshot(int(payload.get("piece_index", -1)) + 1)


func _schedule_snapshot(after_piece_index: int) -> void:
	_snapshot_generation += 1
	var generation = _snapshot_generation
	for _poll in range(SETTLE_MAX_POLLS):
		await get_tree().create_timer(SETTLE_POLL_SEC).timeout
		if generation != _snapshot_generation:
			return
		if game.is_tower_settled():
			break
	if generation != _snapshot_generation:
		return
	var snapshot = game.capture_tower_snapshot(after_piece_index)
	socket.send_match_data(
		OP_LIVE_SNAPSHOT,
		JSON.stringify(snapshot).to_utf8_buffer()
	)
	hud.set_status("Snapshot accepted soon. Keep an eye on the race.")


func _apply_state(new_state: Dictionary) -> void:
	state = new_state
	var phase = str(state.get("phase", "lobby"))
	var progress: Dictionary = state.get("live_progress", {}).get(
		local_user_id,
		{}
	)
	if phase == "playing":
		var piece_index = int(progress.get("piece_index", 0))
		var asset_index = posmod(piece_index, game.piece_queue.size())
		if (
			game.multiplayer_sequence_index != piece_index
			or game.asset_index != asset_index
		):
			game.set_multiplayer_asset(asset_index, piece_index)
		game.set_multiplayer_turn_enabled(not progress.get("settling", false))
	else:
		game.set_multiplayer_turn_enabled(false)
	hud.update_state(state, local_user_id)
