extends CanvasLayer

@onready var client = $NakamaLeaderboards
@onready var drawer: PanelContainer = $Drawer
@onready var status: Label = $Drawer/Content/Status
@onready var rows: VBoxContainer = $Drawer/Content/Rows
@onready var open_button: Button = $OpenButton


func _ready() -> void:
	open_button.pressed.connect(_toggle)
	$Drawer/Content/Header/Close.pressed.connect(_toggle)
	$Drawer/Content/Refresh.pressed.connect(refresh)
	client.leaderboard_loaded.connect(_render)
	client.request_failed.connect(_show_error)


func refresh() -> void:
	status.text = "Loading global scores..."
	client.list_campaign_leaderboard()


func _toggle() -> void:
	drawer.visible = not drawer.visible
	if drawer.visible:
		refresh()


func _render(result: Dictionary) -> void:
	for child in rows.get_children():
		child.queue_free()
	var records: Array = result.get("records", [])
	if records.is_empty():
		status.text = "No scores yet. The first tower gets the crown."
		return
	status.text = ""
	for record in records:
		var row = Label.new()
		row.text = "#%s   %s   %s" % [
			str(record.get("rank", "-")),
			str(record.get("username", "Player")),
			_format_score(int(record.get("score", 0))),
		]
		row.add_theme_font_size_override("font_size", 18)
		rows.add_child(row)


func _show_error(message: String) -> void:
	status.text = message


func _format_score(score: int) -> String:
	return "%d pts" % score
