extends RefCounted

const LABELS = {"master":"Master Volume", "music":"Music Volume", "effects":"Sound Effects Volume",
	"orbit":"Orbit Sensitivity", "pan":"Pan Sensitivity", "zoom":"Zoom Sensitivity"}
static var values := {}
static var path := "user://player_settings.cfg"


static func minimum(key: String) -> int:
	return 10 if key in ["orbit","pan","zoom"] else 0


static func factor(key: String) -> float:
	return values.get(key, 100) / 100.0


static func update(key: String, value) -> void:
	if not LABELS.has(key):
		return
	if not (value is int or value is float) or not is_finite(value):
		value = 100
	values[key] = roundi(clampf(value, minimum(key), 200 if minimum(key) else 100))


static func restore() -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		config.clear()
	for key in LABELS:
		update(key, config.get_value("player", key, 100))
	var scroll = config.get_value("player", "scroll", 0)
	values.scroll = scroll if scroll is int and scroll in [0,1,2] else 0
	var full = config.get_value("player", "fullscreen", true)
	values.show_generation = config.get_value("player","show_generation",false) == true
	values.auto_lock = config.get_value("player", "auto_lock", false) == true
	values.fullscreen = full if full is bool else true


static func save() -> bool:
	var config := ConfigFile.new()
	for key in values:
		config.set_value("player", key, values[key])
	return config.save(path) == OK


static func apply_audio(manager) -> void:
	AudioServer.set_bus_mute(0, factor("master") == 0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.00001, factor("master"))))
	manager.music_player.volume_db = -14.0 + linear_to_db(maxf(0.00001, factor("music")))
	for player in manager.sfx_players:
		player.volume_db = -7.0 + linear_to_db(maxf(0.00001, factor("effects")))
