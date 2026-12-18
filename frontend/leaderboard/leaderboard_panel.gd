extends CanvasLayer

signal ui_sfx_requested(name: String)

const StackTheme = preload("res://frontend/menu/stackem_theme.gd")

@onready var client = $NakamaLeaderboards
@onready var drawer: PanelContainer = $Drawer
@onready var status: Label = $Drawer/Content/Status
@onready var rows: VBoxContainer = $Drawer/Content/Rows
@onready var open_button: Button = $OpenButton
@onready var scope_select: OptionButton = $Drawer/Content/Scope

var arena
const SCOPES = [
	{"id":"infinite", "label":"Global Infinite"},
	{"id": "campaign_global_v1", "label": "Global Campaign"},

]


func _enter_tree() -> void:
	if not OS.has_feature("web"):
		$NakamaLeaderboards.set_script(load("res://backend/client/nakama_leaderboards.gd"))


func _ready() -> void:
	$Drawer.theme = StackTheme.create()
	open_button.theme = $Drawer.theme
	for index in SCOPES.size():
		scope_select.add_item(SCOPES[index].label, index)
	open_button.pressed.connect(_toggle)
	$Drawer/Content/Header/Close.pressed.connect(_toggle)
	$Drawer/Content/Refresh.pressed.connect(refresh)
	scope_select.item_selected.connect(func(_index): refresh())
	if OS.has_feature("web"):
		return
	client.leaderboard_loaded.connect(_render)
	client.request_failed.connect(_show_error)


func connect_arena(service) -> void:
	arena = service
	arena.scores_received.connect(_render)
	arena.unavailable.connect(_show_error)


func refresh() -> void:
	ui_sfx_requested.emit("lobby_status")
	var scope = _selected_scope()
	$Drawer/Content/Header/Title.text = scope.label
	status.text = "Loading %s scores..." % scope.label
	if scope.id == "infinite":
		arena.send({"action":"scores"})
	elif OS.has_feature("web"):
		_show_error("Campaign leaderboard requires a signed-in account.")
	else:
		client.list_leaderboard(scope.id)


func _toggle() -> void:
	drawer.visible = not drawer.visible
	ui_sfx_requested.emit("select" if drawer.visible else "back")
	if drawer.visible:
		refresh()


func _render(result: Dictionary) -> void:
	_clear_rows()
	var records: Array = result.get("records", [])
	if records.is_empty():
		status.text = "No %s scores yet. The first tower gets the crown." % _selected_scope().label
		return
	status.text = ""
	for record in records:
		var row = Label.new()
		row.text = "%02d   %-24s  %s" % [
			int(record.get("rank", 0)),
			str(record.get("username", "Player")).left(24),
			_format_score(int(record.get("score", 0))),
		]
		row.custom_minimum_size.y = 34.0
		row.add_theme_color_override("font_color", StackTheme.INK)
		row.add_theme_font_size_override("font_size", 18)
		rows.add_child(row)


func _show_error(message: String) -> void:
	status.text = message


func _format_score(score: int) -> String:
	return "%.2f m" % (score / 100.0) if _selected_scope().id == "infinite" else "%d pts" % score


func _selected_scope() -> Dictionary:
	return SCOPES[clampi(scope_select.selected, 0, SCOPES.size() - 1)]


func _clear_rows() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
