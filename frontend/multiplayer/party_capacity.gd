extends PanelContainer

const Style = preload("res://frontend/menu/stackem_theme.gd")
var buttons: Array[Button] = []
var selected := 0
var minimum := 2
var maximum := 4
var occupied := 1
var disabled := true:
	set(value):
		disabled = value
		_sync()
var caption := Label.new()
signal capacity_changed


func _ready():
	add_theme_stylebox_override("panel",Style._box(Style.INK,Color("405154"),1,17,24,14))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",14)
	add_child(row)
	caption.text = "PLAYERS"
	caption.theme_type_variation = &"Eyebrow"
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var radio := ButtonGroup.new()
	for number in [2,3,4]:
		var button := Button.new()
		button.text = str(number)
		button.accessibility_name = "%d players" % number
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.toggle_mode = true
		button.button_group = radio
		button.add_theme_stylebox_override("normal",Style._box(Style.INK_DEEP,Color("47595a"),1,12,0,0))
		button.add_theme_stylebox_override("hover",Style._box(Style.INK_RAISED,Style.ORANGE_HOVER,2,12,0,0))
		button.add_theme_stylebox_override("pressed",Style._box(Style.ORANGE,Style.ORANGE,1,12,0,0))
		button.add_theme_stylebox_override("hover_pressed",Style._box(Style.ORANGE_HOVER,Style.PAPER,2,12,0,0))
		button.add_theme_stylebox_override("focus",Style._outline(Style.PAPER,2,12))
		button.add_theme_color_override("font_pressed_color",Color("fff5dc"))
		button.pressed.connect(_choose.bind(number-2))
		row.add_child(button)
		buttons.append(button)
	adapt(false)
	_sync()


func adapt(portrait: bool):
	var side := 109 if portrait else 75
	caption.add_theme_font_size_override("font_size",34 if portrait else 20)
	for button in buttons:
		button.custom_minimum_size = Vector2(side,side)
		button.add_theme_font_size_override("font_size",43 if portrait else 28)


func set_limits(low: int, high: int):
	minimum = maxi(2, low)
	maximum = mini(4, high)
	if minimum<=maximum:
		select(clampi(get_selected_id(),minimum,maximum)-2)
	_sync()


func _sync():
	for index in buttons.size():
		var button := buttons[index]
		button.disabled = disabled or index+2 < maxi(occupied,minimum) or index+2 > maximum
		var active := index == selected
		button.add_theme_stylebox_override("disabled",Style._box(Style.ORANGE_PRESSED if active else Style.INK_DEEP,Style.ORANGE if active else Style.INK,1,12,0,0))
		button.add_theme_color_override("font_disabled_color",Style.PAPER if active else Color("78817f"))
		button.set_pressed_no_signal(active)


func _choose(index: int):
	if buttons[index].disabled or index == selected:
		_sync()
		return
	select(index)
	capacity_changed.emit()


func select(index: int):
	if index >= 0 and index < buttons.size():
		selected = index
		_sync()


func get_selected_id() -> int:
	return selected+2


func get_item_index(id: int) -> int:
	return id-2
