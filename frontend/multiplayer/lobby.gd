extends CanvasLayer

signal match_session_started(socket, match_data: Dictionary)

@onready var socket = $NakamaSocket
@onready var panel: PanelContainer = $Panel
@onready var status: Label = $Panel/Content/Status
@onready var rooms: VBoxContainer = $Panel/Content/RoomsScroll/Rooms
@onready var async_games: VBoxContainer = $Panel/Content/AsyncScroll/AsyncGames
@onready var mode: OptionButton = $Panel/Content/Host/Mode
@onready var match_mode: OptionButton = $Panel/Content/Matchmaking/MatchMode
@onready var timing: OptionButton = $Panel/Content/Matchmaking/Timing
@onready var team_preference: OptionButton = $Panel/Content/Matchmaking/TeamPreference

const MODE_IDS = [
	"same_pieces",
	"campaign_turns",
	"same_pieces_teams",
	"choose_pieces",
	"live_height",
	"live_all_pieces",
	"piece_bringer",
]
const TIMING_IDS = ["blitz", "rapid", "classic", "daily", "live"]
const TEAM_PREFERENCE_IDS = ["solo", "teams"]


func _ready() -> void:
	$OpenButton.pressed.connect(_toggle)
	$Panel/Content/Header/Close.pressed.connect(_toggle)
	$Panel/Content/RefreshButton.pressed.connect(refresh)
	$Panel/Content/RefreshAsyncButton.pressed.connect(refresh_async_games)
	$Panel/Content/Host/HostButton.pressed.connect(_host)
	$Panel/Content/Matchmaking/FindMatchButton.pressed.connect(_find_match)
	$Panel/Content/Matchmaking/CancelMatchmakingButton.pressed.connect(
		_cancel_matchmaking
	)
	$Panel/Content/Party/CreatePartyButton.pressed.connect(_create_party)
	$Panel/Content/Party/JoinPartyButton.pressed.connect(_join_party)
	$Panel/Content/Party/LeavePartyButton.pressed.connect(_leave_party)
	$Panel/Content/Party/FindTeamMatchButton.pressed.connect(_find_team_match)
	$Panel/Content/Party/CancelTeamMatchButton.pressed.connect(_cancel_team_match)
	socket.rooms_listed.connect(_render_rooms)
	socket.async_games_listed.connect(_render_async_games)
	socket.async_game_resumed.connect(_on_async_game_resumed)
	socket.room_created.connect(_on_room_created)
	socket.match_joined.connect(_on_match_joined)
	socket.matchmaking_queued.connect(_on_matchmaking_queued)
	socket.matchmaking_cancelled.connect(_on_matchmaking_cancelled)
	socket.matchmaking_matched.connect(_on_matchmaking_matched)
	socket.party_updated.connect(_on_party_updated)
	socket.party_matchmaking_queued.connect(_on_party_matchmaking_queued)
	socket.party_matchmaking_cancelled.connect(_on_party_matchmaking_cancelled)
	socket.request_failed.connect(func(message: String): status.text = message)


func _toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		refresh()


func refresh() -> void:
	status.text = "Looking for open rooms..."
	socket.list_rooms()


func refresh_async_games() -> void:
	status.text = "Loading your saved games..."
	socket.list_async_games()


func _host() -> void:
	status.text = "Creating authoritative room..."
	socket.create_room({
		"room_name": $Panel/Content/Host/RoomName.text,
		"mode": MODE_IDS[mode.selected],
		"max_players": int($Panel/Content/Host/Players.value),
		"team_count": int($Panel/Content/Host/Teams.value),
		"turn_time_sec": int($Panel/Content/Host/TurnTime.value),
		"tick_rate": int($Panel/Content/Host/TickRate.value),
		"level_id": $Panel/Content/Host/LevelId.text.strip_edges(),
		"target_height_cm": int($Panel/Content/Host/TargetHeight.value),
		"max_pieces": int($Panel/Content/Host/MaxPieces.value),
	})


func _find_match() -> void:
	status.text = "Connecting to matchmaking..."
	var error = socket.connect_realtime()
	if error != OK:
		return
	await socket.connected
	var selected_mode = MODE_IDS[match_mode.selected]
	var selected_team = TEAM_PREFERENCE_IDS[team_preference.selected]
	if selected_team == "teams":
		selected_mode = "same_pieces_teams"
	socket.queue_matchmaking(
		selected_mode,
		TIMING_IDS[timing.selected],
		selected_team,
		int($Panel/Content/Matchmaking/Skill.value),
		250,
		4 if selected_team == "teams" else 2,
		10 if selected_team == "teams" else 2
	)


func _cancel_matchmaking() -> void:
	socket.cancel_matchmaking()


func _on_matchmaking_queued(_ticket: String) -> void:
	status.text = "Searching for compatible players..."
	$Panel/Content/Matchmaking/FindMatchButton.disabled = true
	$Panel/Content/Matchmaking/CancelMatchmakingButton.disabled = false


func _on_matchmaking_cancelled() -> void:
	status.text = "Matchmaking cancelled."
	$Panel/Content/Matchmaking/FindMatchButton.disabled = false
	$Panel/Content/Matchmaking/CancelMatchmakingButton.disabled = true


func _on_matchmaking_matched(result: Dictionary) -> void:
	status.text = "Match found with %d players. Joining..." % result.get("users", []).size()


func _create_party() -> void:
	if socket.connect_realtime() != OK:
		return
	await socket.connected
	socket.create_party(5, true)


func _join_party() -> void:
	if socket.connect_realtime() != OK:
		return
	await socket.connected
	socket.join_party($Panel/Content/Party/PartyId.text.strip_edges())


func _leave_party() -> void:
	socket.leave_party()
	$Panel/Content/Party/PartyStatus.text = "No party"


func _find_team_match() -> void:
	socket.queue_party_matchmaking(
		TIMING_IDS[timing.selected],
		int($Panel/Content/Matchmaking/Skill.value)
	)


func _cancel_team_match() -> void:
	socket.cancel_party_matchmaking()


func _on_party_updated(party: Dictionary) -> void:
	$Panel/Content/Party/PartyStatus.text = "Party | %d member(s)" % party.get(
		"presences",
		[]
	).size()
	$Panel/Content/Party/PartyId.text = str(party.get("party_id", ""))


func _on_party_matchmaking_queued(_ticket: String) -> void:
	status.text = "Your party is searching for another team..."
	$Panel/Content/Party/FindTeamMatchButton.disabled = true
	$Panel/Content/Party/CancelTeamMatchButton.disabled = false


func _on_party_matchmaking_cancelled() -> void:
	status.text = "Team matchmaking cancelled."
	$Panel/Content/Party/FindTeamMatchButton.disabled = false
	$Panel/Content/Party/CancelTeamMatchButton.disabled = true


func _on_room_created(result: Dictionary) -> void:
	status.text = "Room created. Connecting..."
	var error = socket.connect_realtime()
	if error == OK:
		await socket.connected
		socket.join_match(str(result.match_id))


func _render_rooms(room_list: Array) -> void:
	for child in rooms.get_children():
		child.queue_free()
	status.text = "%d open room(s)" % room_list.size()
	for room in room_list:
		var button = Button.new()
		button.text = "%s  |  %s  |  %d/%d  |  %d Hz" % [
			str(room.get("room_name", "Room")),
			str(room.get("mode", "unknown")).replace("_", " "),
			int(room.get("size", 0)),
			int(room.get("max_players", 0)),
			int(room.get("tick_rate", 0)),
		]
		button.pressed.connect(_join_room.bind(str(room.get("match_id", ""))))
		rooms.add_child(button)


func _join_room(match_id: String) -> void:
	status.text = "Connecting to room..."
	var error = socket.connect_realtime()
	if error == OK:
		await socket.connected
		socket.join_match(match_id)


func _render_async_games(game_list: Array) -> void:
	for child in async_games.get_children():
		child.queue_free()
	status.text = "%d saved asynchronous game(s)" % game_list.size()
	for game in game_list:
		var room: Dictionary = game.get("room", {})
		var button = Button.new()
		var turn_label = "waiting"
		if game.get("is_your_turn", false):
			turn_label = "your turn"
		elif str(game.get("phase", "")) == "finished":
			turn_label = "finished"
		button.text = "%s  |  %s  |  piece %d  |  %s" % [
			str(room.get("room_name", "Saved game")),
			str(room.get("mode", "unknown")).replace("_", " "),
			int(game.get("piece_index", 0)) + 1,
			turn_label,
		]
		button.pressed.connect(
			_resume_async_game.bind(str(game.get("storage_id", "")))
		)
		async_games.add_child(button)


func _resume_async_game(storage_id: String) -> void:
	status.text = "Restoring authoritative game..."
	socket.resume_async_game(storage_id)


func _on_async_game_resumed(result: Dictionary) -> void:
	status.text = "Saved game restored. Connecting..."
	var error = socket.connect_realtime()
	if error == OK:
		await socket.connected
		socket.join_match(str(result.get("match_id", "")))


func _on_match_joined(match_data: Dictionary) -> void:
	status.text = "Joined room %s" % str(match_data.get("match_id", ""))
	panel.visible = false
	match_session_started.emit(socket, match_data)
