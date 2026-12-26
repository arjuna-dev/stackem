extends CanvasLayer

const Art = preload("res://frontend/multiplayer/avatar_art.gd")
const Style = preload("res://frontend/menu/stackem_theme.gd")
signal chosen(id: String)
var ids := Art.IDS.duplicate()
var titles := Art.TITLES.duplicate()
var cards: Array[Button] = []
var status := Label.new()
var panel := PanelContainer.new()
var grid := GridContainer.new()
var previous_focus: Control
var busy := false
var selected := ""

func _ready():
	layer = 94
	var dim := ColorRect.new()
	dim.color = Color(0.015,0.026,0.03,0.78)
	dim.theme = Style.create()
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(panel)
	panel.theme_type_variation = &"ResultPanel"
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",18)
	panel.add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	var title := Label.new()
	title.text = "Choose your avatar"
	title.theme_type_variation = &"H2"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var back := Button.new()
	back.text = "Close"
	back.pressed.connect(close)
	top.add_child(back)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",14)
	grid.add_theme_constant_override("v_separation",14)
	body.add_child(grid)
	_build_cards()
	body.add_child(status)
	status.theme_type_variation = &"StatusLabel"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 29
	dim.resized.connect(_layout)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and not panel.get_global_rect().has_point(e.position):
			close()
	)
	hide()


func _build_cards():
	var available := Art.IDS.duplicate()
	var names := Art.TITLES.duplicate()
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory:
		for i in Art.PREMIUM_IDS.size():
			if Art.PREMIUM_IDS[i] in inventory.owned:
				available.append(Art.PREMIUM_IDS[i])
				names.append(Art.PREMIUM_TITLES[i])
	if available == ids and not cards.is_empty():
		return
	for card in cards:
		grid.remove_child(card)
		card.queue_free()
	cards.clear()
	ids = available
	titles = names
	for i in ids.size():
		var id = ids[i]
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(func():
			if not busy: chosen.emit(id)
		)
		grid.add_child(button)
		cards.append(button)
		var art = Art.new()
		art.avatar = id
		art.index = i
		button.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_bottom = -66
		var caption := Label.new()
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.text = titles[i]
		button.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_top = -75
		caption.offset_bottom = -10
		button.accessibility_name = caption.text


func _layout():
	var full := get_viewport().get_visible_rect().size
	var tall := full.y > full.x
	grid.columns = 2 if tall else ids.size()
	panel.size = Vector2(minf(1400,full.x*0.91), minf(1850,full.y*0.76) if tall else minf(535,full.y*0.86))
	panel.position = (full-panel.size)/2
	for button in cards:
		button.get_child(1).add_theme_font_size_override("font_size",36 if tall else 19)


func present(id: String):
	_build_cards()
	selected = id
	previous_focus = get_viewport().gui_get_focus_owner()
	set_pending(false)
	for i in cards.size():
		var active = ids[i]==selected
		cards[i].add_theme_stylebox_override("normal",Style._box(Color("36281f") if active else Style.INK, Style.ORANGE if active else Color("3a494c"),3 if active else 1,16,4,4))
		cards[i].get_child(1).text = titles[i] + ("\nSelected" if active else "")
		cards[i].get_child(1).add_theme_color_override("font_color",Style.ORANGE_HOVER if active else Style.PAPER)
	show()
	_layout()
	cards[maxi(0,ids.find(selected))].grab_focus()


func set_pending(waiting: bool, error := ""):
	busy = waiting
	status.text = "Saving avatar…" if busy else error
	for card in cards:
		card.disabled = busy


func close():
	hide()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	previous_focus = null


func _unhandled_input(e):
	if visible and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
