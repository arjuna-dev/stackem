extends CanvasLayer

signal match_session_started(socket, match_data: Dictionary)
signal ui_sfx_requested(name: String)
signal exit_requested

const GameModes = preload("res://game_modes.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")

@onready var socket = $NakamaSocket
@onready var panel: PanelContainer = $Panel
@onready var status: Label = $Panel/Content/Status
@onready var rooms: VBoxContainer = $Panel/Content/RoomsScroll/Rooms
@onready var async_games: VBoxContainer = $Panel/Content/AsyncScroll/AsyncGames
@onready var mode: OptionButton = $Panel/Content/Host/Mode
@onready var match_mode: OptionButton = $Panel/Content/Matchmaking/MatchMode
@onready var timing: OptionButton = $Panel/Content/Matchmaking/Timing
@onready var team_preference: OptionButton = $Panel/Content/Matchmaking/TeamPreference
@onready var background: Control = $Background

const TIMING_IDS = ["blitz", "rapid", "classic", "daily", "live"]
const TEAM_PREFERENCE_IDS = ["solo", "teams"]
var opened_from_menu = false


func _ready() -> void:
	$Panel.theme = StackTheme.create()
	$OpenButton.theme = $Panel.theme
	_populate_mode_options()
	$OpenButton.pressed.connect(_toggle)
	$Panel/Content/Header/Close.pressed.connect(_close)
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
	socket.request_failed.connect(_on_request_failed)


func _toggle() -> void:
	panel.visible = not panel.visible
	ui_sfx_requested.emit("select" if panel.visible else "back")
	if panel.visible:
		refresh()
		$Panel/Content/Header/Close.grab_focus.call_deferred()


func _close() -> void:
	panel.visible = false
	ui_sfx_requested.emit("back")
	if opened_from_menu:
		opened_from_menu = false
		visible = false
		$OpenButton.visible = true
		exit_requested.emit()


func open_for_mode(mode_index: int) -> void:
	visible = true
	panel.visible = true
	background.visible = true
	opened_from_menu = true
	$OpenButton.visible = false
	mode.select(clampi(mode_index, 0, GameModes.ONLINE_MODES.size() - 1))
	match_mode.select(clampi(mode_index, 0, GameModes.ONLINE_MODES.size() - 1))
	refresh()
	$Panel/Content/Matchmaking/FindMatchButton.grab_focus.call_deferred()


func _populate_mode_options() -> void:
	for option in [mode, match_mode]:
		option.clear()
		for index in GameModes.ONLINE_MODES.size():
			option.add_item(GameModes.online_mode_name(index), index)


func refresh() -> void:
	ui_sfx_requested.emit("lobby_status")
	status.text = "Looking for open rooms..."
	socket.list_rooms()


func refresh_async_games() -> void:
	ui_sfx_requested.emit("lobby_status")
	status.text = "Loading your saved games..."
	socket.list_async_games()


func _host() -> void:
	ui_sfx_requested.emit("select")
	var room_name = $Panel/Content/Host/RoomName.text.strip_edges()
	if room_name.is_empty():
		room_name = "Stack room"
	$Panel/Content/Host/HostButton.disabled = true
	status.text = "Creating authoritative room..."
	socket.create_room({
		"room_name": room_name,
		"mode": GameModes.online_mode_id(mode.selected),
		"max_players": int($Panel/Content/Host/Players.value),
		"team_count": int($Panel/Content/Host/Teams.value),
		"turn_time_sec": int($Panel/Content/Host/TurnTime.value),
		"tick_rate": int($Panel/Content/Host/TickRate.value),
		"level_id": $Panel/Content/Host/LevelId.text.strip_edges(),
		"target_height_cm": int($Panel/Content/Host/TargetHeight.value),
		"max_pieces": int($Panel/Content/Host/MaxPieces.value),
	})


func _find_match() -> void:
	ui_sfx_requested.emit("select")
	status.text = "Connecting to matchmaking..."
	var error = socket.connect_realtime()
	if error != OK:
		return
	await socket.connected
	var selected_mode = GameModes.online_mode_id(match_mode.selected)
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
	ui_sfx_requested.emit("back")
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
	ui_sfx_requested.emit("select")
	if socket.connect_realtime() != OK:
		return
	await socket.connected
	socket.create_party(5, true)


func _join_party() -> void:
	ui_sfx_requested.emit("select")
	if socket.connect_realtime() != OK:
		return
	await socket.connected
	socket.join_party($Panel/Content/Party/PartyId.text.strip_edges())


func _leave_party() -> void:
	ui_sfx_requested.emit("back")
	socket.leave_party()
	$Panel/Content/Party/PartyStatus.text = "No party"


func _find_team_match() -> void:
	ui_sfx_requested.emit("select")
	socket.queue_party_matchmaking(
		TIMING_IDS[timing.selected],
		int($Panel/Content/Matchmaking/Skill.value)
	)


func _cancel_team_match() -> void:
	ui_sfx_requested.emit("back")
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
	$Panel/Content/Host/HostButton.disabled = false
	status.text = "Room created. Connecting..."
	var error = socket.connect_realtime()
	if error == OK:
		await socket.connected
		socket.join_match(str(result.match_id))


func _render_rooms(room_list: Array) -> void:
	_clear_container(rooms)
	status.text = "%d open room(s)" % room_list.size()
	if room_list.is_empty():
		var empty = Label.new()
		empty.text = "No public rooms yet. Host one above or use quick match."
		empty.theme_type_variation = &"MutedLabel"
		rooms.add_child(empty)
		return
	for room in room_list:
		var button = Button.new()
		button.text = "%s\n%s   ·   %d/%d players   ·   %d Hz" % [
			str(room.get("room_name", "Room")),
			str(room.get("mode", "unknown")).replace("_", " "),
			int(room.get("size", 0)),
			int(room.get("max_players", 0)),
			int(room.get("tick_rate", 0)),
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 60.0
		button.theme_type_variation = &"ModeButton"
		button.pressed.connect(_join_room.bind(str(room.get("match_id", ""))))
		rooms.add_child(button)


func _join_room(match_id: String) -> void:
	ui_sfx_requested.emit("select")
	status.text = "Connecting to room..."
	var error = socket.connect_realtime()
	if error == OK:
		await socket.connected
		socket.join_match(match_id)


func _render_async_games(game_list: Array) -> void:
	_clear_container(async_games)
	status.text = "%d saved asynchronous game(s)" % game_list.size()
	if game_list.is_empty():
		var empty = Label.new()
		empty.text = "No saved games. Daily and turn-based matches will appear here."
		empty.theme_type_variation = &"MutedLabel"
		async_games.add_child(empty)
		return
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
	ui_sfx_requested.emit("select")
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
	background.visible = false
	opened_from_menu = false
	$OpenButton.visible = true
	match_session_started.emit(socket, match_data)


func _on_request_failed(message: String) -> void:
	status.text = message
	$Panel/Content/Host/HostButton.disabled = false
	$Panel/Content/Matchmaking/FindMatchButton.disabled = false


func _clear_container(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
