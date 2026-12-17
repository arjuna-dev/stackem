class_name SamePiecesController
extends Node

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const OP_STATE = 1
const OP_DROP = 2
const OP_READY = 4
const OP_TOWER_SNAPSHOT = 5
const OP_DRAFT = 6
const OP_LOADOUT = 7

const SETTLE_POLL_SEC = 0.25
const SETTLE_MAX_POLLS = 32

var socket
var game
var hud
var local_user_id := ""
var state: Dictionary = {}
var _snapshot_generation = 0
var selected_asset_index = -1
var loadout_selection: Array[int] = []


func setup(socket_client, game_node, hud_node) -> void:
	socket = socket_client
	game = game_node
	hud = hud_node
	local_user_id = socket.local_user_id
	socket.match_data_received.connect(_on_match_data)
	hud.ready_pressed.connect(_send_ready)
	hud.piece_chosen.connect(_on_piece_chosen)
	game.set_multiplayer_controller(self)
	hud.visible = true
	hud.set_status("Joined room. Ready up when everyone arrives.")


func request_local_drop(
	piece_index: int,
	asset_index: int,
	transform: Transform3D
) -> void:
	if state.get("turn_user_id", "") != local_user_id:
		hud.set_status("Wait for your turn.")
		return
	var quaternion = transform.basis.get_rotation_quaternion()
	socket.send_match_data(
		OP_DROP,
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
	hud.set_status("Drop submitted. Waiting for server...")


func _send_ready() -> void:
	socket.send_match_data(OP_READY, "true".to_utf8_buffer())
	hud.set_ready_enabled(false)
	hud.set_status("Ready. Waiting for the other players...")

func _on_piece_chosen(choice_id: int, asset_index: int) -> void:
	if state.get("phase", "") == "drafting":
		socket.send_match_data(
			OP_DRAFT,
			JSON.stringify({"draft_id": choice_id}).to_utf8_buffer()
		)
		hud.clear_piece_choices()
		hud.set_status("Choice submitted. Waiting for the next draft turn...")
		return
	if state.get("phase", "") == "loadout":
		if loadout_selection.has(asset_index):
			hud.set_status("Choose a different model for each loadout slot.")
			return
		loadout_selection.append(asset_index)
		var required = int(state.get("loadout_size", 0))
		if loadout_selection.size() >= required:
			socket.send_match_data(
				OP_LOADOUT,
				JSON.stringify({"assets": loadout_selection}).to_utf8_buffer()
			)
			hud.clear_piece_choices()
			hud.set_status("Loadout locked. Waiting for the other players...")
		else:
			_show_loadout_builder(required)
		return
	selected_asset_index = asset_index
	game.set_multiplayer_asset(asset_index, int(state.get("piece_index", 0)))
	game.set_multiplayer_turn_enabled(
		state.get("turn_user_id", "") == local_user_id
	)
	hud.set_status("Selected piece %d. Move, rotate, then drop." % (asset_index + 1))

func _piece_choice(item: Dictionary) -> Dictionary:
	var asset_index = int(item.get("asset_index", -1))
	var display_name = "Piece %d" % (asset_index + 1)
	if asset_index >= 0 and asset_index < AVAILABLE_OBJECTS.OBJECTS.size():
		display_name = AVAILABLE_OBJECTS.OBJECTS[asset_index].trim_prefix("native:")
	return {
		"draft_id": int(item.get("draft_id", asset_index)),
		"asset_index": asset_index,
		"display_name": display_name,
	}

func _show_loadout_builder(required: int) -> void:
	var choices: Array = []
	for asset_index in range(AVAILABLE_OBJECTS.OBJECTS.size()):
		if loadout_selection.has(asset_index):
			continue
		choices.append(_piece_choice({
			"draft_id": asset_index,
			"asset_index": asset_index,
		}))
	var selected_names: Array = []
	for asset_index in loadout_selection:
		selected_names.append(
			AVAILABLE_OBJECTS.OBJECTS[asset_index].trim_prefix("native:")
		)
	hud.show_loadout_choices(choices, selected_names, required)


func _on_match_data(op_code: int, data: PackedByteArray, _sender: Dictionary) -> void:
	var payload = JSON.parse_string(data.get_string_from_utf8())
	if not payload is Dictionary:
		return
	if op_code == OP_STATE:
		_apply_state(payload)
	elif op_code == OP_DROP:
		game.apply_authoritative_drop(payload)
		if payload.get("user_id", "") == local_user_id:
			_schedule_snapshot(int(payload.get("piece_index", -1)) + 1)
	elif op_code == OP_TOWER_SNAPSHOT:
		game.apply_tower_snapshot(payload)


func _schedule_snapshot(after_piece_index: int) -> void:
	_snapshot_generation += 1
	var generation = _snapshot_generation
	for _poll in range(SETTLE_MAX_POLLS):
		await get_tree().create_timer(SETTLE_POLL_SEC).timeout
		if generation != _snapshot_generation:
			return
		if game.is_tower_settled():
			break
	if (
		generation != _snapshot_generation
		or state.get("phase", "") != "settling"
		or state.get("snapshot_owner_user_id", "") != local_user_id
	):
		return
	var snapshot = game.capture_tower_snapshot(after_piece_index)
	socket.send_match_data(
		OP_TOWER_SNAPSHOT,
		JSON.stringify(snapshot).to_utf8_buffer()
	)
	hud.set_status("Tower settled. Synchronizing all players...")


func _apply_state(new_state: Dictionary) -> void:
	state = new_state
	var phase = str(state.get("phase", "lobby"))
	var piece_index = int(state.get("piece_index", 0))
	var room: Dictionary = state.get("room", {})
	if room.get("mode", "") == "campaign_turns":
		var progress: Dictionary = state.get("campaign_progress", {})
		hud.set_status(
			"Campaign tower: %d / %d cm" % [
				int(progress.get("tower_height_cm", 0)),
				int(room.get("target_height_cm", 0)),
			]
		)
	if phase == "drafting":
		game.set_multiplayer_turn_enabled(false)
		if state.get("draft_turn_user_id", "") == local_user_id:
			var draft_choices: Array = []
			for item in state.get("draft_pool", []):
				draft_choices.append(_piece_choice(item))
			hud.show_piece_choices(draft_choices, "Choose from the shared pool")
		else:
			hud.clear_piece_choices()
	elif phase == "loadout":
		game.set_multiplayer_turn_enabled(false)
		var submitted: Dictionary = state.get("loadout_submitted", {})
		if submitted.get(local_user_id, false):
			hud.clear_piece_choices()
		else:
			_show_loadout_builder(int(state.get("loadout_size", 0)))
	elif room.get("mode", "") == "choose_pieces" and phase == "playing":
		var inventories: Dictionary = state.get("piece_inventories", {})
		var inventory: Array = inventories.get(local_user_id, [])
		var choices: Array = []
		for index in range(inventory.size()):
			choices.append({
				"draft_id": index,
				"asset_index": int(inventory[index]),
				"display_name": AVAILABLE_OBJECTS.OBJECTS[
					posmod(int(inventory[index]), AVAILABLE_OBJECTS.OBJECTS.size())
				].trim_prefix("native:"),
			})
		var is_local_turn = state.get("turn_user_id", "") == local_user_id
		if is_local_turn:
			hud.show_piece_choices(choices, "Your pieces")
			if not inventory.has(selected_asset_index) and not inventory.is_empty():
				_on_piece_chosen(0, int(inventory[0]))
		else:
			hud.clear_piece_choices()
	elif room.get("mode", "") == "piece_bringer" and phase == "playing":
		hud.clear_piece_choices()
		var queue: Array = state.get("piece_queue", [])
		if piece_index < queue.size():
			var queue_asset_index = int(queue[piece_index])
			if (
				selected_asset_index != queue_asset_index
				or game.multiplayer_sequence_index != piece_index
			):
				selected_asset_index = queue_asset_index
				game.set_multiplayer_asset(queue_asset_index, piece_index)
	else:
		hud.clear_piece_choices()
		game.set_multiplayer_piece_index(piece_index)
	var is_turn = phase == "playing" and state.get("turn_user_id", "") == local_user_id
	game.set_multiplayer_turn_enabled(is_turn)
	hud.update_state(state, local_user_id)
