extends Node

const GAME_SCENE = preload("res://main.tscn")
const SamePiecesController = preload("res://frontend/multiplayer/same_pieces_controller.gd")
const LiveRaceController = preload("res://frontend/multiplayer/live_race_controller.gd")

@onready var login = $Login


func _ready() -> void:
	login.continue_requested.connect(_enter_game)
	$MultiplayerLobby.match_session_started.connect(_start_multiplayer_match)


func _enter_game(_mode: String) -> void:
	if not is_instance_valid(login):
		return
	login.queue_free()
	var game = GAME_SCENE.instantiate()
	add_child(game)
	$LeaderboardPanel.visible = true
	$MultiplayerLobby.visible = true


func _start_multiplayer_match(socket, match_data: Dictionary) -> void:
	var game = get_node_or_null("Main")
	if game == null:
		return
	var existing = get_node_or_null("MultiplayerController")
	if existing:
		existing.queue_free()
	var label: Dictionary = {}
	var label_wrapper = match_data.get("label", {})
	if label_wrapper is Dictionary:
		var parsed = JSON.parse_string(str(label_wrapper.get("value", "")))
		if parsed is Dictionary:
			label = parsed
	var mode = str(label.get("mode", "same_pieces"))
	var controller = (
		LiveRaceController.new()
		if mode in ["live_height", "live_all_pieces"]
		else SamePiecesController.new()
	)
	controller.name = "MultiplayerController"
	add_child(controller)
	controller.setup(socket, game, $MatchHUD)
