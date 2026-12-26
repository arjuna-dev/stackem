extends CanvasLayer

signal ui_sfx_requested(name: String)
signal challenge_requested(scope: String, owner: String, code: String)

const Style = preload("res://frontend/menu/stackem_theme.gd")
const Modes = preload("res://game_modes.gd")
var SCOPES := [
	{"id":Modes.board_scope("high_rise"), "label":"High Rise"},
	{"id":Modes.board_scope("high_rise") + "_auto", "label":"High Rise · auto-lock"},
	{"id":Modes.board_scope("stack_forge"), "label":"Stack Forge"},
	{"id":Modes.board_scope("stack_forge") + "_auto", "label":"Stack Forge · auto-lock"},
	{"id":Modes.board_scope("coop_high_rise"), "label":"High Rise Together"},
	{"id":Modes.board_scope("coop_stack_forge"), "label":"Stack Forge Together"},
	{"id":Modes.board_scope("stack_sprint"), "label":"Stack Sprint"},
	{"id":Modes.board_scope("sky_race"), "label":"Sky Race"},
	{"id":Modes.board_scope("last_standing"), "label":"Last Standing"},
	{"id":"infinite_rules2_v1", "label":"Infinite V1"},
	{"id":"infinite_rules2_v1_auto", "label":"Infinite V1 · auto-lock"},
	{"id":"infinite_rules2_v2", "label":"Infinite V2"},
	{"id":"infinite_rules2_v2_auto", "label":"Infinite V2 · auto-lock"},
	{"id":"campaign_global_v1", "label":"Campaign"},
	{"id":"arena_coop", "label":"Co-op"},
	{"id":"arena_survival", "label":"Survival"},
	{"id":"arena_pieces", "label":"Pieces race"},
	{"id":"arena_height", "label":"Height race"},
]

@onready var client = $NakamaLeaderboards
@onready var drawer: PanelContainer = $Drawer
@onready var status: Label = $Drawer/Content/Status
@onready var rows: VBoxContainer = $Drawer/Content/Scroll/Rows
@onready var scope_select: OptionButton = $Drawer/Content/Filters/Scope
var view_select := OptionButton.new()
var arena


func _enter_tree() -> void:
	$NakamaLeaderboards.set_script(load("res://backend/client/nakama_leaderboards.gd"))


func _ready() -> void:
	drawer.theme = Style.create()
	$OpenButton.theme = drawer.theme
	$Drawer/Content/Filters.add_child(view_select)
	$Drawer/Content/Filters.move_child(view_select, 1)
	for label in ["Personal", "World", "Friends"]:
		view_select.add_item(label)
	view_select.select(0)
	for scope in SCOPES:
		scope_select.add_item(scope.label)
	$OpenButton.pressed.connect(_toggle)
	$Drawer/Content/Header/Close.pressed.connect(_toggle)
	$Drawer/Content/Filters/Refresh.pressed.connect(refresh)
	view_select.item_selected.connect(func(_index): refresh())
	scope_select.item_selected.connect(func(_index): refresh())
	client.leaderboard_loaded.connect(_render_online)
	client.request_failed.connect(_show_error)


func connect_arena(service) -> void:
	arena = service
	arena.scores_received.connect(_render)


func refresh() -> void:
	var scope := _scope()
	_clear_rows()
	if view_select.selected == 0:
		_render_personal()
	else:
		status.text = "Loading scores..."
		client.list_scores(scope.id, "friends" if view_select.selected == 2 else "world")


func _render_personal() -> void:
	var key := str(_scope().id).trim_prefix("arena_")
	var history: Array = arena.config.get_value(key, "history", []).duplicate() if arena else []
	if history.is_empty() and arena:
		var best: int = arena.config.get_value(key, "best_height_cm", 0)
		var last: int = arena.config.get_value(key, "last_height_cm", 0)
		if best > last:
			history.append({"score":best})
		if last > 0:
			history.append({"score":last, "count":arena.config.get_value(key, "last_count", 0)})
	var records := []
	for entry in history:
		var item: Dictionary = entry.duplicate(true)
		item.username = "You"
		item.metadata = entry
		records.append(item)
	_render({"records":records})


func _render_online(result: Dictionary) -> void:
	if drawer.visible and view_select.selected != 0:
		_render(result)


func _toggle() -> void:
	drawer.visible = not drawer.visible
	ui_sfx_requested.emit("select" if drawer.visible else "back")
	if drawer.visible:
		refresh()
		$Drawer/Content/Header/Close.grab_focus()
	else:
		$OpenButton.grab_focus()


func _input(event: InputEvent) -> void:
	if visible and drawer.visible and event.is_action_pressed("ui_cancel"):
		_toggle()
		get_viewport().set_input_as_handled()


func _column(parent: HBoxContainer, caption: String, weight: float, muted := false) -> void:
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = weight
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if muted:
		label.add_theme_color_override("font_color", Style.PAPER_MUTED)
	parent.add_child(label)


func _render(result: Dictionary) -> void:
	_clear_rows()
	var records_value = result.get("records", [])
	var records: Array = records_value if records_value is Array else []
	if records.is_empty():
		status.text = "No scores in this view yet."
		return
	status.text = "Select a score to see its details."
	var columns := HBoxContainer.new()
	rows.add_child(columns)
	_column(columns, "Player", 2, true)
	_column(columns, "Score", 1, true)
	_column(columns, "Pieces", 1, true)
	_column(columns, "Time", 1, true)
	_column(columns, "Date", 1.5, true)
	for record in records:
		var meta: Dictionary = record.get("metadata", {}) if record.get("metadata", {}) is Dictionary else {}
		var row := Button.new()
		row.custom_minimum_size.y = 58
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.accessibility_name = "Details for " + str(record.get("username", "Player"))
		rows.add_child(row)
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 16
		line.offset_right = -16
		_column(line, str(record.get("username", "Player")), 2)
		_column(line, _format_score(int(record.get("score", 0))), 1)
		_column(line, str(meta.get("pieces", meta.get("count", "·"))), 1)
		_column(line, _duration(int(meta.get("elapsed_ms", 0))), 1)
		_column(line, _date(meta.get("played_at", meta.get("date", ""))), 1.5)
		var detail := VBoxContainer.new()
		detail.visible = false
		detail.add_theme_constant_override("separation", 8)
		rows.add_child(detail)
		var powers = meta.get("powers", {})
		if powers is Dictionary and not powers.is_empty():
			var info := Label.new()
			info.text = "Powers used: Swap %d  ·  Undo %d  ·  Lock %d  ·  Glue %d" % [
				int(powers.get("swap", 0)), int(powers.get("undo", 0)),
				int(powers.get("lock", 0)), int(powers.get("glue", 0))]
			info.theme_type_variation = &"MutedLabel"
			detail.add_child(info)
		else:
			var info := Label.new()
			info.text = "Power details were not recorded for this score."
			info.theme_type_variation = &"MutedLabel"
			detail.add_child(info)
		var code := str(meta.get("code", ""))
		var can_challenge: bool = not code.is_empty() or bool(meta.get("challenge", false))
		if can_challenge:
			var challenge := Button.new()
			challenge.text = "Challenge a friend with these pieces"
			challenge.theme_type_variation = &"PrimaryButton"
			challenge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			detail.add_child(challenge)
			challenge.pressed.connect(func():
				challenge_requested.emit(str(_scope().id), str(record.get("owner_id", "")), code)
			)
		row.pressed.connect(func(): detail.visible = not detail.visible)


func _duration(ms: int) -> String:
	if ms <= 0:
		return "·"
	var seconds := floori(ms / 1000.0)
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _date(value) -> String:
	if value is float or value is int:
		return Time.get_date_string_from_unix_time(int(value / 1000.0)) if value > 0 else "·"
	var text := str(value)
	return text.left(10) if not text.is_empty() else "·"


func _show_error(message: String) -> void:
	if not drawer.visible or view_select.selected == 0:
		return
	view_select.select(0)
	_render_personal()
	status.text = message + " Showing saved scores on this device."


func _format_score(score: int) -> String:
	if _scope().id in ["arena_pieces", Modes.board_scope("stack_sprint")]:
		return "%d pieces" % score
	return "%d pts" % score if _scope().id == "campaign_global_v1" else "%.2f m" % (score / 100.0)


func _scope() -> Dictionary:
	return SCOPES[clampi(scope_select.selected, 0, SCOPES.size() - 1)]


func _clear_rows() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
