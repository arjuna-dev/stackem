extends CanvasLayer

signal settings_requested
signal try_piece_requested(piece_name: String)
signal local_game_requested(version: int)
signal campaign_level_requested(level_index: int, piece_order: Array)
signal online_mode_requested(mode_index: int)
signal ui_sfx_requested(name: String)
@warning_ignore("unused_signal")
signal recreate_history_requested
signal challenge_requested
signal invites_requested
signal account_action_requested
signal profile_requested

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
var account_label: Label
var account_button: Button
var name_button: Button
var invites_button: Button


func _ready() -> void:
	$Backdrop.theme = StackTheme.create()
	var account_row := HBoxContainer.new()
	account_label = Label.new()
	account_label.text = "Playing as"
	name_button = Button.new()
	name_button.flat = true
	name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var bold := FontVariation.new()
	bold.base_font = preload("res://fonts/Montserrat-Medium.ttf")
	bold.variation_embolden = 0.8
	name_button.add_theme_font_override("font", bold)
	name_button.add_theme_font_size_override("font_size", 24)
	name_button.add_theme_color_override("font_disabled_color", StackTheme.PAPER)
	name_button.pressed.connect(func(): profile_requested.emit())
	account_button = Button.new()
	account_button.theme_type_variation = &"QuietButton"
	account_button.pressed.connect(func(): account_action_requested.emit())
	account_row.add_child(account_label)
	account_row.add_child(name_button)
	account_row.add_child(account_button)
	main_content.add_child(account_row)
	main_content.move_child(account_row, 3)
	var social_row := HBoxContainer.new()
	var contacts_button := Button.new()
	contacts_button.text = "Friends"
	contacts_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contacts_button.theme_type_variation = &"QuietButton"
	contacts_button.pressed.connect(func(): challenge_requested.emit())
	social_row.add_child(contacts_button)
	invites_button = Button.new()
	invites_button.text = "Invites"
	invites_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	invites_button.theme_type_variation = &"QuietButton"
	invites_button.pressed.connect(func(): invites_requested.emit())
	social_row.add_child(invites_button)
	main_content.add_child(social_row)
	main_content.move_child(social_row, 4)
	set_account("", false)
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
	# Open the four-seat party first. The selector there can change modes
	# without disbanding the group. Keep the quick mode grid keyboard accessible.
	var party := main_content.get_node("Multiplayer") as Button
	party.pressed.connect(_request_online_mode.bind(0))
	var choices := Button.new()
	choices.name = "OnlineModes"
	choices.text = "Online modes"
	choices.theme_type_variation = &"ModeButton"
	main_content.get_node("QuickPlay").add_child(choices)
	choices.pressed.connect(func():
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
		main_content.get_node("QuickPlay/OnlineModes").grab_focus()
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
	main_content.get_node("Multiplayer").text = "Multiplayer   ·   Party lobby"
	main_content.get_node("Title").text = "Multiplayer" if open else "Stack 'em higher."
	mode_list.get_parent().visible = open


func set_invite_count(count: int) -> void:
	invites_button.text = "Invites (%d)" % count if count > 0 else "Invites"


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


func set_account(identity: String, signed_in: bool) -> void:
	account_label.text = "Playing as"
	name_button.text = identity if signed_in and not identity.is_empty() else "Guest"
	name_button.disabled = not signed_in
	name_button.tooltip_text = "Edit player name" if signed_in else "Sign in to set a player name"
	account_button.text = "Sign out" if signed_in else "Sign in"
