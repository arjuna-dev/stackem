extends SceneTree

const AudioManager = preload("res://audio_manager.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var audio = AudioManager.new()
	root.add_child(audio)
	await process_frame

	_assert(audio.music_player != null, "Music player was not created")
	_assert(audio.sfx_players.size() == 4, "SFX player pool size changed")
	for fallback_name in [
		"ui_select", "ui_back", "drop", "contact", "lobby_status",
	]:
		_assert(
			audio.fallback_sfx.get(fallback_name) is AudioStreamWAV,
			"Missing generated fallback SFX: %s" % fallback_name
		)

	audio.play_ui_select()
	audio.play_ui_back()
	audio.play_lobby_status()
	audio.play_drop()
	audio.play_contact()
	var assigned_streams = 0
	for player in audio.sfx_players:
		if player.stream != null:
			assigned_streams += 1
	_assert(assigned_streams > 0, "Fallback SFX did not play through pool")

	print("[audio manager validate] generated fallback SFX passed")
	audio.stop_all()
	audio.fallback_sfx.clear()
	audio.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
