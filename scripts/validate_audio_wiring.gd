extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var app = load("res://app.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await process_frame

	var audio = app.get_node("AudioManager")
	_assert(audio != null, "AudioManager node is missing")
	_assert(audio.music_player != null, "Music player was not created")
	_assert(audio.sfx_players.size() >= 4, "SFX player pool was not created")
	_assert(not audio.lobby_music_path.is_empty(), "Lobby music path is not configurable")
	_assert(not audio.gameplay_music_path.is_empty(), "Gameplay music path is not configurable")
	_assert(
		audio.has_method("play_ui_select")
		and audio.has_method("play_ui_back")
		and audio.has_method("play_drop")
		and audio.has_method("play_contact")
		and audio.has_method("play_lobby_status"),
		"AudioManager is missing expected SFX hooks"
	)
	for fallback_name in [
		"ui_select", "ui_back", "drop", "contact", "lobby_status",
	]:
		_assert(
			audio.fallback_sfx.has(fallback_name),
			"Missing generated fallback SFX: %s" % fallback_name
		)

	var menu = app.get_node("GameMenu")
	var lobby = app.get_node("MultiplayerLobby")
	var leaderboard = app.get_node("LeaderboardPanel")
	_assert(
		menu.ui_sfx_requested.is_connected(Callable(app, "_play_ui_sfx")),
		"Menu SFX signal is not connected to app"
	)
	_assert(
		lobby.ui_sfx_requested.is_connected(Callable(app, "_play_ui_sfx")),
		"Lobby SFX signal is not connected to app"
	)
	_assert(
		leaderboard.ui_sfx_requested.is_connected(Callable(app, "_play_ui_sfx")),
		"Leaderboard SFX signal is not connected to app"
	)

	audio.play_ui_select()
	audio.play_ui_back()
	audio.play_lobby_status()
	audio.play_drop()
	audio.play_contact()
	var has_sfx_stream = false
	for player in audio.sfx_players:
		has_sfx_stream = has_sfx_stream or player.stream != null
	_assert(has_sfx_stream, "SFX hooks did not assign a fallback stream")

	print("[audio validate] music slots, fallback SFX, and UI/lobby wiring passed")
	audio.stop_all()
	audio.fallback_sfx.clear()
	app.queue_free()
	await process_frame
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
