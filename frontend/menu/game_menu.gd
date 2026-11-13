extends CanvasLayer

signal local_game_requested
signal local_25d_game_requested
signal campaign_level_requested(level_index: int, piece_order: Array)
signal online_mode_requested(mode_index: int)
signal ui_sfx_requested(name: String)

const Levels = preload("res://game_levels.gd")
const NativePieceCatalog = preload("res://native_piece_catalog.gd")
const GameModes = preload("res://game_modes.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")

@onready var mode_list: GridContainer = $Backdrop/Panel/Content/ModeScroll/Modes
@onready var main_content: VBoxContainer = $Backdrop/Panel/Content
@onready var level_content: VBoxContainer = $Backdrop/Panel/Levels
@onready var level_list: VBoxContainer = $Backdrop/Panel/Levels/LevelScroll/LevelList
@onready var order_content: VBoxContainer = $Backdrop/Panel/OrderEditor
@onready var order_list: VBoxContainer = $Backdrop/Panel/OrderEditor/OrderScroll/OrderList

var completed_levels = 0
var selected_level_index = -1
var selected_piece_order: Array = []


func _ready() -> void:
	$Backdrop.theme = StackTheme.create()
	$Backdrop/Panel/Content/LocalGame.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			local_game_requested.emit()
	)
	$Backdrop/Panel/Content/Local25DGame.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			local_25d_game_requested.emit()
	)
	$Backdrop/Panel/Content/Campaign.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			show_campaign_levels()
	)
	$Backdrop/Panel/Levels/Back.pressed.connect(
		func():
			ui_sfx_requested.emit("back")
			show_main_menu()
	)
	$Backdrop/Panel/OrderEditor/Back.pressed.connect(
		func():
			ui_sfx_requested.emit("back")
			show_campaign_levels(completed_levels)
	)
	$Backdrop/Panel/OrderEditor/Play.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			_play_selected_level()
	)
	for index in GameModes.ONLINE_MODES.size():
		var mode = GameModes.ONLINE_MODES[index]
		var button = Button.new()
		button.text = "%s\n%s" % [mode.name, mode.get("description", "Online match")]
		button.custom_minimum_size = Vector2(0.0, 68.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.theme_type_variation = &"ModeButton"
		button.pressed.connect(_request_online_mode.bind(index))
		mode_list.add_child(button)
	show_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if order_content.visible:
		ui_sfx_requested.emit("back")
		show_campaign_levels(completed_levels)
	elif level_content.visible:
		ui_sfx_requested.emit("back")
		show_main_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func _request_online_mode(index: int) -> void:
	ui_sfx_requested.emit("select")
	online_mode_requested.emit(index)


func show_main_menu() -> void:
	main_content.visible = true
	level_content.visible = false
	order_content.visible = false
	$Backdrop/Panel/Content/LocalGame.grab_focus.call_deferred()


func show_campaign_levels(completed_level_count := 0) -> void:
	completed_levels = clampi(completed_level_count, 0, Levels.LEVELS.size())
	main_content.visible = false
	level_content.visible = true
	order_content.visible = false
	$Backdrop/Panel/Levels/Progress.text = "%d of %d levels cleared" % [
		completed_levels,
		Levels.LEVELS.size(),
	]
	_clear_container(level_list)
	var first_available_button: Button = null
	for index in Levels.LEVELS.size():
		var level = Levels.level(index)
		var unlocked = Levels.DEV_MODE or index == 0 or index <= completed_levels
		var button = Button.new()
		var target_text = (
			"OPEN SANDBOX · ALL %d PIECES" % NativePieceCatalog.PIECES.size()
			if level.get("all_native_pieces", false)
			else "TARGET %.0f m" % (int(level.target_cm) / 100.0)
		)
		var status_text = "CLEARED" if index < completed_levels else ("OPEN" if unlocked else "LOCKED")
		var order_text = " · custom order" if level.selectable_order else " · fixed order"
		button.text = "%02d   %s\n%s%s   /   %s" % [
			index + 1,
			level.name,
			target_text,
			order_text,
			status_text,
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 88.0
		button.theme_type_variation = &"ModeButton"
		button.disabled = not unlocked
		button.pressed.connect(_select_level_with_sfx.bind(index))
		level_list.add_child(button)
		if unlocked and first_available_button == null:
			first_available_button = button
	if first_available_button:
		first_available_button.grab_focus.call_deferred()


func _select_level_with_sfx(level_index: int) -> void:
	ui_sfx_requested.emit("select")
	_select_level(level_index)


func _select_level(level_index: int) -> void:
	if level_index < 0 or level_index >= Levels.LEVELS.size():
		return
	var level = Levels.level(level_index)
	var pieces: Array = level.pieces.duplicate()
	if level.get("all_native_pieces", false):
		pieces = []
		for piece in NativePieceCatalog.PIECES:
			pieces.append("native:%s" % piece.name)
	if not level.selectable_order:
		campaign_level_requested.emit(level_index, pieces)
		return
	selected_level_index = level_index
	selected_piece_order = pieces
	level_content.visible = false
	order_content.visible = true
	$Backdrop/Panel/OrderEditor/Title.text = level.name
	_render_piece_order()
	$Backdrop/Panel/OrderEditor/Play.grab_focus.call_deferred()


func _render_piece_order() -> void:
	_clear_container(order_list)
	for index in selected_piece_order.size():
		var row = HBoxContainer.new()
		row.custom_minimum_size.y = 52.0
		row.add_theme_constant_override("separation", 8)
		var label = Label.new()
		label.text = "%02d   %s" % [
			index + 1,
			_display_piece_name(str(selected_piece_order[index])),
		]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var up = Button.new()
		up.text = "Move up"
		up.custom_minimum_size.x = 118.0
		up.theme_type_variation = &"QuietButton"
		up.disabled = index == 0
		up.pressed.connect(_move_piece_with_sfx.bind(index, -1))
		var down = Button.new()
		down.text = "Move down"
		down.custom_minimum_size.x = 128.0
		down.theme_type_variation = &"QuietButton"
		down.disabled = index == selected_piece_order.size() - 1
		down.pressed.connect(_move_piece_with_sfx.bind(index, 1))
		row.add_child(label)
		row.add_child(up)
		row.add_child(down)
		order_list.add_child(row)


func _move_piece(index: int, direction: int) -> void:
	var destination = index + direction
	if index < 0 or index >= selected_piece_order.size():
		return
	if destination < 0 or destination >= selected_piece_order.size():
		return
	var piece = selected_piece_order[index]
	selected_piece_order[index] = selected_piece_order[destination]
	selected_piece_order[destination] = piece
	_render_piece_order()


func _move_piece_with_sfx(index: int, direction: int) -> void:
	ui_sfx_requested.emit("select")
	_move_piece(index, direction)


func _play_selected_level() -> void:
	if selected_level_index < 0 or selected_piece_order.is_empty():
		return
	campaign_level_requested.emit(selected_level_index, selected_piece_order.duplicate())


func _display_piece_name(piece_id: String) -> String:
	return piece_id.trim_prefix("native:").replace("_", " ").capitalize()


func _clear_container(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
