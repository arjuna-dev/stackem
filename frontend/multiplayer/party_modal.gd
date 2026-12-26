extends CanvasLayer

const Style = preload("res://frontend/menu/stackem_theme.gd")
var dim := ColorRect.new()
var panel := PanelContainer.new()
var body := VBoxContainer.new()
var dismiss := Button.new()
var title := Label.new()
var previous_focus: Control
var preferred := Vector2(1360,760)
var vertical := Vector2(1730,1630)


func _ready():
	layer = 94
	dim.color = Color(0.012,0.024,0.03,0.79)
	dim.theme = Style.create()
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(panel)
	var frame = Style._box(Style.INK_DEEP,Color("455254"),2,26,38,30)
	frame.shadow_size = 24
	frame.shadow_color = Color(0,0,0,0.48)
	panel.add_theme_stylebox_override("panel",frame)
	panel.add_child(body)
	body.add_theme_constant_override("separation",16)
	var header := HBoxContainer.new()
	body.add_child(header)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.theme_type_variation = &"H2"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	dismiss.text = "Close"
	dismiss.theme_type_variation = &"QuietButton"
	dismiss.pressed.connect(close)
	header.add_child(dismiss)
	dim.resized.connect(_layout)
	panel.resized.connect(_center)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and not panel.get_global_rect().has_point(e.position):
			close()
	)
	get_viewport().gui_focus_changed.connect(_guard_focus)
	hide()


func _guard_focus(control: Control):
	if visible and not panel.is_ancestor_of(control):
		dismiss.grab_focus()


func _layout():
	var full := get_viewport().get_visible_rect().size
	var portrait := full.y > full.x
	var target := vertical if portrait else preferred
	title.add_theme_font_size_override("font_size",52 if portrait else 36)
	dismiss.add_theme_font_size_override("font_size",36 if portrait else 20)
	panel.size = target.min(full * 0.93)
	_center()


func _center():
	panel.position = (get_viewport().get_visible_rect().size-panel.size)*0.5


func present_card(first: Control):
	if not visible:
		previous_focus = get_viewport().gui_get_focus_owner()
	show()
	_layout()
	first.grab_focus()


func close():
	hide()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	previous_focus = null


func _unhandled_input(event):
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
