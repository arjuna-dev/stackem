extends CanvasLayer

signal ready_pressed
signal piece_chosen(choice_id: int, asset_index: int)

@onready var phase_label: Label = $Panel/Content/Phase
@onready var turn_label: Label = $Panel/Content/Turn
@onready var piece_label: Label = $Panel/Content/Piece
@onready var progress_label: Label = $Panel/Content/Progress
@onready var status_label: Label = $Panel/Content/Status
@onready var ready_button: Button = $Panel/Content/Ready
@onready var choice_title: Label = $Panel/Content/ChoiceTitle
@onready var choices: HFlowContainer = $Panel/Content/Choices


func _ready() -> void:
	ready_button.pressed.connect(func(): ready_pressed.emit())


func set_status(message: String) -> void:
	status_label.text = message


func set_ready_enabled(enabled: bool) -> void:
	ready_button.disabled = not enabled

func show_piece_choices(items: Array, title: String) -> void:
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	choice_title.text = title
	choice_title.visible = not items.is_empty()
	choices.visible = not items.is_empty()
	for item in items:
		var button = Button.new()
		var asset_index = int(item.get("asset_index", -1))
		var choice_id = int(item.get("draft_id", asset_index))
		button.text = str(item.get("display_name", "Piece %d" % (asset_index + 1)))
		button.pressed.connect(
			func(): piece_chosen.emit(choice_id, asset_index)
		)
		choices.add_child(button)

func clear_piece_choices() -> void:
	show_piece_choices([], "")

func show_loadout_choices(items: Array, selected_names: Array, required: int) -> void:
	var title = "Loadout %d/%d" % [selected_names.size(), required]
	if not selected_names.is_empty():
		title += ": " + " > ".join(selected_names)
	show_piece_choices(items, title)

func _team_for_user(players: Array, user_id: String) -> int:
	for player in players:
		if str(player.get("user_id", "")) == user_id:
			return int(player.get("team", 0))
	return 0


func update_state(state: Dictionary, local_user_id: String) -> void:
	var phase = str(state.get("phase", "lobby"))
	phase_label.text = "Phase: %s" % phase.capitalize()
	piece_label.text = "Shared piece: %d" % (int(state.get("piece_index", 0)) + 1)
	var room: Dictionary = state.get("room", {})
	var players: Array = state.get("players", [])
	var local_team_id = _team_for_user(players, local_user_id)
	var is_team_mode = room.get("mode", "") == "same_pieces_teams"
	var is_live_race = room.get("mode", "") in [
		"live_height",
		"live_all_pieces",
	]
	var progress: Dictionary = state.get("campaign_progress", {})
	if room.get("mode", "") == "campaign_turns":
		progress_label.visible = true
		progress_label.text = "Target: %d / %d cm | Score: %d" % [
			int(progress.get("tower_height_cm", 0)),
			int(room.get("target_height_cm", 0)),
			int(state.get("campaign_score", 0)),
		]
	elif is_live_race:
		progress_label.visible = true
		var race_lines: Array[String] = ["Race"]
		var live_progress: Dictionary = state.get("live_progress", {})
		for player in players:
			var user_id = str(player.get("user_id", ""))
			var racer: Dictionary = live_progress.get(user_id, {})
			var name = "You" if user_id == local_user_id else str(
				player.get("username", "Racer")
			)
			race_lines.append("%s: %d pieces | %d cm" % [
				name,
				int(racer.get("piece_index", 0)),
				int(racer.get("tower_height_cm", 0)),
			])
		progress_label.text = "\n".join(race_lines)
	else:
		progress_label.visible = false
	var turn_user_id = str(state.get("turn_user_id", ""))
	if phase == "lobby":
		turn_label.text = "%d player(s) connected" % state.get("players", []).size()
	elif phase == "drafting":
		var is_draft_turn = state.get("draft_turn_user_id", "") == local_user_id
		turn_label.text = "CHOOSE A PIECE" if is_draft_turn else "Opponent is choosing"
		status_label.text = "Claim one piece from the shared pool." if is_draft_turn else "The remaining pool updates after every pick."
	elif phase == "loadout":
		var submitted: Dictionary = state.get("loadout_submitted", {})
		var locked = submitted.get(local_user_id, false)
		turn_label.text = "LOADOUT LOCKED" if locked else "BUILD YOUR LOADOUT"
		status_label.text = (
			"Waiting for every player to lock their pieces."
			if locked
			else "Choose models in the order you want to contribute them."
		)
	elif phase == "playing":
		if is_live_race:
			turn_label.text = "LIVE RACE"
			status_label.text = (
				"First to %d cm wins." % int(room.get("target_height_cm", 0))
				if room.get("mode", "") == "live_height"
				else "Place all %d pieces first." % int(room.get("max_pieces", 0))
			)
		elif is_team_mode:
			var current_team_id = int(state.get("current_team_id", 0))
			turn_label.text = "YOUR TURN" if turn_user_id == local_user_id else (
				"Your teammate's turn" if current_team_id == local_team_id
				else "Team %d's turn" % current_team_id
			)
			status_label.text = (
				"Move, rotate, then drop."
				if turn_user_id == local_user_id
				else "Your team shares one relay tower."
			)
		else:
			turn_label.text = "YOUR TURN" if turn_user_id == local_user_id else "Opponent's turn"
			status_label.text = "Move, rotate, then drop." if turn_user_id == local_user_id else "Watching the shared tower."
	elif phase == "finished":
		turn_label.text = "MATCH COMPLETE"
		var campaign_result = str(state.get("campaign_result", ""))
		if campaign_result == "completed":
			status_label.text = "Level complete. Final Score: %d" % int(
				state.get("campaign_score", 0)
			)
		elif campaign_result == "piece_budget_exhausted":
			status_label.text = "Piece budget exhausted. Try a more stable route."
		elif is_team_mode:
			var winner_team_id = int(state.get("winner_team_id", 0))
			status_label.text = (
				"Your team won."
				if winner_team_id == local_team_id
				else "Team %d won." % winner_team_id
			)
		elif is_live_race:
			status_label.text = (
				"You won the race."
				if state.get("winner_user_id", "") == local_user_id
				else "Another racer finished first."
			)
		else:
			status_label.text = "You won." if state.get("winner_user_id", "") == local_user_id else "Another tower builder won."
	ready_button.visible = phase == "lobby"
