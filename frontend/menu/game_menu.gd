extends CanvasLayer

signal settings_requested
signal try_piece_requested(piece_name: String)
signal local_game_requested(version: int)
signal campaign_level_requested(level_index: int, piece_order: Array)
signal online_mode_requested(mode_index: int)
signal ui_sfx_requested(name: String)

const Levels = preload("res://game_levels.gd")
const GameModes = preload("res://game_modes.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")

@onready var mode_list: GridContainer = $Backdrop/Panel/Content/ModeScroll/Modes
@onready var main_content: VBoxContainer = $Backdrop/Panel/Content
@onready var level_content: VBoxContainer = $Backdrop/Panel/Levels
@onready var level_list: VBoxContainer = $Backdrop/Panel/Levels/LevelScroll/LevelList

const Library = preload("res://frontend/menu/piece_library.tscn")
const SETTINGS = "user://quick_play.cfg"
@onready var gizmo = $Backdrop/Panel/Content/Options/Gizmo
var library
var completed_levels := {}


func _ready() -> void:
	$Backdrop.theme = StackTheme.create()
	var config = ConfigFile.new()
	config.load(SETTINGS)
	gizmo.button_pressed = config.get_value("quick_play", "gizmo", false)
	$Backdrop/Panel/Levels/Back.text = "Main Menu"
	gizmo.toggled.connect(func(enabled):
		config.set_value("quick_play", "gizmo", enabled)
		config.save(SETTINGS)
	)
	$Backdrop/Panel/Content/QuickPlay/Library.pressed.connect(open_library)
	$Backdrop/Panel/Content/Infinite/LocalGame.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			local_game_requested.emit(1)
	)
	$Backdrop/Panel/Content/Infinite/V2.pressed.connect(
		func():
			ui_sfx_requested.emit("select")
			local_game_requested.emit(2)
	)
	main_content.get_node("Multiplayer").pressed.connect(func():
		main_content.get_node("Options").hide()
		_set_modes(not mode_list.get_parent().visible)
		if mode_list.get_parent().visible:
			mode_list.get_child(0).grab_focus()
	)
	main_content.get_node("QuickPlay/Settings").pressed.connect(func():
		mode_list.get_parent().hide()
		settings_requested.emit()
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
	for index in GameModes.ONLINE_MODES.size():
		var mode = GameModes.ONLINE_MODES[index]
		var button = preload("res://frontend/menu/mode_row.gd").new()
		button.configure(mode, index)
		button.pressed.connect(_request_online_mode.bind(index))
		mode_list.add_child(button)
	show_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if is_instance_valid(library):
		close_library()
	elif main_content.get_node("Options").visible and main_content.visible:
		main_content.get_node("Options").hide()
	elif mode_list.get_parent().visible and main_content.visible:
		_set_modes(false)
		main_content.get_node("Multiplayer").grab_focus()
	elif level_content.visible:
		ui_sfx_requested.emit("back")
		show_main_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func _request_online_mode(index: int) -> void:
	ui_sfx_requested.emit("select")
	online_mode_requested.emit(index)


func _set_modes(open: bool) -> void:
	for item in ["Infinite","Campaign","QuickPlay","Subtitle"]:
		main_content.get_node(item).visible = not open
	main_content.get_node("Multiplayer").text = "Back to main menu" if open else "Multiplayer   ·   Play with friends"
	main_content.get_node("Title").text = "Multiplayer" if open else "Stack 'em higher."
	mode_list.get_parent().visible = open


func show_main_menu() -> void:
	_set_modes(false)
	main_content.visible = true
	level_content.visible = false
	$Backdrop/Panel/Content/Infinite/LocalGame.grab_focus.call_deferred()


func show_campaign_levels() -> void:
	main_content.visible = false
	level_content.visible = true
	$Backdrop/Panel/Levels/Progress.text = "%d of %d levels cleared" % [
		completed_levels.size(),
		Levels.LEVELS.size(),
	]
	_clear_container(level_list)
	var first_available_button: Button = null
	var previous_button: Button = null
	var back := $Backdrop/Panel/Levels/Back as Button
	$Backdrop/Panel/Levels/LevelScroll.follow_focus = true
	for index in Levels.LEVELS.size():
		var level = Levels.level(index)
		var unlocked = Levels.unlocked(index, completed_levels)
		var button = Button.new()
		var target_text = "%s · %s" % [level.type, level.difficulty]
		var status_text = "CLEARED" if completed_levels.has(level.id) else ("OPEN" if unlocked else "LOCKED")
		var order_text = " · %d pieces" % level.pieces.size()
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
		if unlocked:
			if first_available_button == null:
				first_available_button = button
			if previous_button:
				previous_button.focus_neighbor_bottom = previous_button.get_path_to(button)
				button.focus_neighbor_top = button.get_path_to(previous_button)
			previous_button = button
	if previous_button:
		previous_button.focus_neighbor_bottom = previous_button.get_path_to(back)
		back.focus_neighbor_top = back.get_path_to(previous_button)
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
	campaign_level_requested.emit(level_index, pieces)


func _clear_container(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func open_library() -> void:
	ui_sfx_requested.emit("select")
	$Backdrop/Panel.hide()
	library = Library.instantiate()
	$Backdrop.add_child(library)
	library.back_requested.connect(close_library)
	library.try_requested.connect(try_piece_requested.emit)


func close_library() -> void:
	ui_sfx_requested.emit("back")
	library.queue_free()
	library = null
	$Backdrop/Panel.show()
	$Backdrop/Panel/Content/QuickPlay/Library.grab_focus.call_deferred()
