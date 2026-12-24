extends Node

const DEFAULT_GAMEPLAY_MUSIC = "res://art/House In a Forest Loop.ogg"
const DEFAULT_LOBBY_MUSIC = "res://art/House In a Forest Loop.ogg"
const FALLBACK_SAMPLE_RATE = 22050

@export_file("*.ogg", "*.wav", "*.mp3") var lobby_music_path = DEFAULT_LOBBY_MUSIC
@export_file("*.ogg", "*.wav", "*.mp3") var gameplay_music_path = DEFAULT_GAMEPLAY_MUSIC
@export_file("*.ogg", "*.wav", "*.mp3") var ui_select_sfx_path = ""
@export_file("*.ogg", "*.wav", "*.mp3") var ui_back_sfx_path = ""
@export_file("*.ogg", "*.wav", "*.mp3") var drop_sfx_path = ""
@export_file("*.ogg", "*.wav", "*.mp3") var contact_sfx_path = ""
@export_file("*.ogg", "*.wav", "*.mp3") var lobby_status_sfx_path = ""

var music_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var current_music_path = ""
var fallback_sfx: Dictionary = {}


func _ready() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.name = "Music"
	music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	music_player.volume_db = -14.0
	add_child(music_player)

	for index in 4:
		var sfx_player = AudioStreamPlayer.new()
		sfx_player.name = "Sfx%d" % index
		sfx_player.volume_db = -7.0
		add_child(sfx_player)
		sfx_players.append(sfx_player)
	_build_fallback_sfx()


func play_lobby_music() -> void:
	_play_music(lobby_music_path)


func play_gameplay_music() -> void:
	_play_music(gameplay_music_path)


func stop_music() -> void:
	current_music_path = ""
	music_player.stop()
	music_player.stream = null


func stop_all() -> void:
	stop_music()
	for player in sfx_players:
		player.stop()
		player.stream = null


func play_ui_select() -> void:
	_play_sfx(ui_select_sfx_path, "", "ui_select")


func play_ui_back() -> void:
	_play_sfx(ui_back_sfx_path, ui_select_sfx_path, "ui_back")


func play_drop() -> void:
	_play_sfx(drop_sfx_path, "", "drop")


func play_contact() -> void:
	_play_sfx(contact_sfx_path, "", "contact")


func play_lobby_status() -> void:
	_play_sfx(lobby_status_sfx_path, ui_select_sfx_path, "lobby_status")


func play_power() -> void:
	_play_sfx("", "", "power")


func play_milestone() -> void:
	_play_sfx("", "", "milestone")


func _play_music(path: String) -> void:
	if path.is_empty():
		return
	if current_music_path == path and music_player.playing:
		return
	var stream = load(path)
	if stream == null:
		push_warning("Music track not found: %s" % path)
		return
	current_music_path = path
	if stream is AudioStreamOggVorbis:
		stream = stream.duplicate()
		stream.loop = true
	music_player.stream = stream
	music_player.play()


func _play_sfx(primary_path: String, fallback_path := "", fallback_key := "") -> void:
	var path = primary_path if not primary_path.is_empty() else fallback_path
	var stream = null
	if not path.is_empty():
		stream = load(path)
		if stream == null:
			push_warning("SFX track not found: %s" % path)
	if stream == null and fallback_sfx.has(fallback_key):
		stream = fallback_sfx[fallback_key]
	if stream == null:
		return
	var player = _available_sfx_player()
	player.stream = stream
	player.play()


func _available_sfx_player() -> AudioStreamPlayer:
	for player in sfx_players:
		if not player.playing:
			return player
	return sfx_players[0]


func _build_fallback_sfx() -> void:
	fallback_sfx = {
		"ui_select": _tone_stream([740.0, 990.0], 0.07, 0.18),
		"ui_back": _tone_stream([520.0, 390.0], 0.08, 0.16),
		"lobby_status": _tone_stream([620.0, 780.0, 930.0], 0.12, 0.12),
		"drop": _tone_stream([150.0, 92.0], 0.18, 0.36),
		"contact": _tone_stream([260.0], 0.055, 0.28),
		"power": _tone_stream([440.0, 660.0, 880.0], 0.22, 0.20),
		"milestone": _tone_stream([523.25, 659.25, 783.99, 1046.5], 0.48, 0.22),
	}


func _tone_stream(frequencies: Array[float], duration: float, volume := 0.2) -> AudioStreamWAV:
	var frame_count = int(FALLBACK_SAMPLE_RATE * duration)
	var data = PackedByteArray()
	data.resize(frame_count * 2)
	for frame in frame_count:
		var t = float(frame) / FALLBACK_SAMPLE_RATE
		var segment = mini(
			int(float(frame) / frame_count * frequencies.size()),
			frequencies.size() - 1
		)
		var envelope = sin(PI * float(frame) / maxf(1.0, frame_count - 1.0))
		var sample = sin(TAU * frequencies[segment] * t) * envelope * volume
		var value = int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[frame * 2] = value & 0xff
		data[frame * 2 + 1] = (value >> 8) & 0xff
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = FALLBACK_SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
