extends SceneTree

const GameModes = preload("res://game_modes.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(GameModes.is_25d_mode(GameModes.FREE_STACK_25D), "2.5D mode id is not recognized")
	_assert(not GameModes.is_25d_mode(GameModes.FREE_STACK), "Free stack must not be treated as 2.5D")
	var mode_25d = GameModes.local_mode(GameModes.FREE_STACK_25D)
	_assert(mode_25d.id == GameModes.FREE_STACK_25D, "2.5D local mode metadata is missing")
	_assert(
		str(mode_25d.leaderboard_scope) == "local_25d_stack",
		"2.5D leaderboard scope metadata is missing"
	)
	_assert(GameModes.online_mode_ids().size() == 7, "Online mode count changed unexpectedly")
	_assert("same_pieces" in GameModes.online_mode_ids(), "Nakama same_pieces id missing")
	_assert("campaign_turns" in GameModes.online_mode_ids(), "Nakama campaign_turns id missing")

	var lobby = load("res://frontend/multiplayer/lobby.tscn").instantiate()
	root.add_child(lobby)
	await process_frame
	_assert(
		lobby.mode.item_count == GameModes.ONLINE_MODES.size(),
		"Host mode dropdown is not populated from shared modes"
	)
	_assert(
		lobby.match_mode.item_count == GameModes.ONLINE_MODES.size(),
		"Matchmaking mode dropdown is not populated from shared modes"
	)
	_assert(
		lobby.mode.get_item_text(0) == GameModes.online_mode_name(0),
		"Host mode label does not match shared descriptor"
	)

	print("[game modes validate] shared local, 2.5D, and online mode metadata passed")
	lobby.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
