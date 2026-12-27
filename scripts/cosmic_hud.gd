extends RefCounted

const CYAN := Color("00e5ff")
const VIOLET := Color("a855f7")
const OBSIDIAN := Color("101018de")


# Each board owns its HUD. Watch containers for objectives, previews and
# controls added after the initial scene, without modifying shared themes.
static func apply(node: Node) -> void:
	if node is Label or node is LineEdit:
		node.add_theme_color_override("font_color", CYAN)
	elif node is Button:
		for key in ["font_color", "font_hover_color", "font_pressed_color",
				"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			node.add_theme_color_override(key, CYAN)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			_frame(node, state)
	elif node is PanelContainer or node is Panel:
		_frame(node, "panel")
	if node is CanvasLayer or node is Container or node is Panel:
		if not node.child_entered_tree.is_connected(apply):
			node.child_entered_tree.connect(apply)
		for child in node.get_children():
			apply(child)


static func _frame(control: Control, state: String) -> void:
	var original := control.get_theme_stylebox(state)
	var frame := StyleBoxFlat.new()
	# Preserve the original content rectangle even on native button styles.
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		frame.set_content_margin(side, original.get_margin(side))
	frame.set_corner_radius_all(9)
	frame.set_border_width_all(2 if state in ["focus", "pressed"] else 1)
	frame.border_color = VIOLET
	frame.draw_center = state != "focus"
	frame.bg_color = OBSIDIAN
	if state in ["hover", "pressed"]:
		frame.bg_color = OBSIDIAN.lerp(VIOLET, 0.22)
		frame.shadow_color = Color(VIOLET, 0.25)
		frame.shadow_size = 4
	control.add_theme_stylebox_override(state, frame)
