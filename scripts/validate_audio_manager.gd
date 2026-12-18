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

	audio.play_lobby_music()
	var music = audio.music_player
	var stream = music.stream
	_assert(stream is AudioStreamOggVorbis and stream.loop, "Soundtrack loop")
	await create_timer(0.10).timeout
	music.seek(stream.get_length() - 0.35)
	await create_timer(0.08).timeout
	_assert(music.get_playback_position() > stream.get_length() - 0.4, "Seek near loop boundary")
	var playback = music.get_stream_playback()
	paused = true
	audio.play_gameplay_music()
	await create_timer(0.75).timeout
	_assert(music.playing and not music.stream_paused, "Music paused or stopped")
	_assert(music.get_stream_playback() == playback, "Transition restarted playback")
	_assert(music.get_playback_position() < 2.0, "Music did not wrap at track end")
	paused = false
	audio.play_lobby_music()
	_assert(music.stream == stream and music.get_stream_playback() == playback, "Menu restarted soundtrack")

	print("[audio manager validate] soundtrack loop, pause, transitions and fallback SFX passed")
	audio.stop_all()
	audio.fallback_sfx.clear()
	audio.queue_free()
	await create_timer(0.15).timeout
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
