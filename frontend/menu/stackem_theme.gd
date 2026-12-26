class_name StackEmTheme
extends RefCounted

const FONT = preload("res://fonts/Montserrat-Medium.ttf")

const INK = Color("172326")
const INK_DEEP = Color("0c1518")
const INK_RAISED = Color("223235")
const PAPER = Color("f1e6cc")
const PAPER_MUTED = Color("c8bea7")
const ORANGE = Color("FF7840")
const ORANGE_HOVER = Color("ff925b")
const ORANGE_PRESSED = Color("e76535")
const MOSS = Color("8ca37c")
const ERROR = Color("ff8a6a")


static func create() -> Theme:
	var theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 17

	_set_control_colors(theme)
	_set_buttons(theme)
	_set_fields(theme)
	_set_panels(theme)
	return theme


static func _set_control_colors(theme: Theme) -> void:
	theme.set_color("font_color", "Label", PAPER)
	theme.set_color("font_shadow_color", "Label", Color(0.02, 0.04, 0.04, 0.5))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 1)
	theme.set_color("font_color", "CheckButton", PAPER_MUTED)
	theme.set_color("font_hover_color", "CheckButton", PAPER)
	theme.set_color("font_pressed_color", "CheckButton", ORANGE)
	theme.set_color("font_color", "CheckBox", PAPER_MUTED)
	theme.set_color("font_hover_color", "CheckBox", PAPER)


static func _set_buttons(theme: Theme) -> void:
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_hover_color", "Button", PAPER)
	theme.set_color("font_pressed_color", "Button", PAPER)
	theme.set_color("font_focus_color", "Button", PAPER)
	theme.set_color("font_disabled_color", "Button", Color(0.58, 0.57, 0.52, 0.72))
	theme.set_font_size("font_size", "Button", 17)
	theme.set_stylebox("normal", "Button", _box(INK_RAISED, Color("34474a"), 1, 10, 18, 13))
	theme.set_stylebox("hover", "Button", _box(Color("30474a"), ORANGE, 1, 10, 18, 13))
	theme.set_stylebox("pressed", "Button", _box(Color("132023"), ORANGE_PRESSED, 2, 10, 18, 13))
	theme.set_stylebox("focus", "Button", _outline(ORANGE, 3, 12))
	theme.set_stylebox("disabled", "Button", _box(Color("172124"), Color("293638"), 1, 10, 18, 13))

	theme.set_type_variation("PrimaryButton", "Button")
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, "PrimaryButton", Color("10191E"))
	theme.set_stylebox("normal", "PrimaryButton", _box(ORANGE, ORANGE, 1, 10, 20, 14))
	theme.set_stylebox("hover", "PrimaryButton", _box(ORANGE_HOVER, Color("ff9a75"), 1, 10, 20, 14))
	theme.set_stylebox("pressed", "PrimaryButton", _box(ORANGE_PRESSED, ORANGE_PRESSED, 2, 10, 20, 14))
	theme.set_stylebox("focus", "PrimaryButton", _outline(Color("ffd09d"), 3, 12))

	theme.set_type_variation("QuietButton", "Button")
	theme.set_color("font_color", "QuietButton", PAPER_MUTED)
	theme.set_color("font_hover_color", "QuietButton", PAPER)
	theme.set_stylebox("normal", "QuietButton", _box(Color("152124"), Color("344346"), 1, 10, 16, 11))
	theme.set_stylebox("hover", "QuietButton", _box(Color("223236"), MOSS, 1, 10, 16, 11))

	theme.set_type_variation("ModeButton", "Button")
	theme.set_font_size("font_size", "ModeButton", 18)
	theme.set_stylebox("normal", "ModeButton", _box(Color("1c2a2d"), Color("3b4d50"), 1, 12, 20, 15))
	theme.set_stylebox("hover", "ModeButton", _box(Color("293c3f"), ORANGE, 2, 12, 20, 15))


static func _set_fields(theme: Theme) -> void:
	for type_name in ["LineEdit", "SpinBox"]:
		theme.set_color("font_color", type_name, PAPER)
		theme.set_color("font_placeholder_color", type_name, Color(0.75, 0.72, 0.65, 0.75))
		theme.set_color("caret_color", type_name, ORANGE)
		theme.set_stylebox("normal", type_name, _box(Color("101c1f"), Color("3a4a4d"), 1, 8, 13, 10))
		theme.set_stylebox("focus", type_name, _box(Color("101c1f"), ORANGE, 2, 8, 13, 10))

	theme.set_color("font_color", "OptionButton", PAPER)
	theme.set_color("font_hover_color", "OptionButton", PAPER)
	theme.set_stylebox("normal", "OptionButton", _box(Color("101c1f"), Color("3a4a4d"), 1, 8, 13, 10))
	theme.set_stylebox("hover", "OptionButton", _box(Color("203033"), ORANGE, 1, 8, 13, 10))
	theme.set_stylebox("focus", "OptionButton", _outline(ORANGE, 2, 9))


static func _set_panels(theme: Theme) -> void:
	theme.set_stylebox("panel", "PanelContainer", _box(INK_DEEP, Color("39494c"), 1, 18, 30, 28))
	theme.set_type_variation("ResultPanel", "PanelContainer")
	theme.set_stylebox("panel", "ResultPanel", _box(Color("10191c"), ORANGE, 2, 16, 28, 24))
	theme.set_type_variation("PaperPanel", "PanelContainer")
	theme.set_stylebox("panel", "PaperPanel", _box(Color("efe3c9"), ORANGE, 2, 18, 30, 28))
	theme.set_type_variation("PaperLabel", "Label")
	theme.set_color("font_color", "PaperLabel", INK)
	theme.set_color("font_shadow_color", "PaperLabel", Color.TRANSPARENT)
	theme.set_type_variation("H1", "Label")
	theme.set_font_size("font_size", "H1", 48)
	theme.set_color("font_color", "H1", PAPER)
	theme.set_type_variation("H2", "Label")
	theme.set_font_size("font_size", "H2", 32)
	theme.set_color("font_color", "H2", PAPER)
	theme.set_type_variation("Eyebrow", "Label")
	theme.set_font_size("font_size", "Eyebrow", 13)
	theme.set_color("font_color", "Eyebrow", ORANGE)
	theme.set_type_variation("MutedLabel", "Label")
	theme.set_font_size("font_size", "MutedLabel", 16)
	theme.set_color("font_color", "MutedLabel", PAPER_MUTED)
	theme.set_type_variation("StatusLabel", "Label")
	theme.set_font_size("font_size", "StatusLabel", 16)
	theme.set_color("font_color", "StatusLabel", Color("f2a47d"))


static func _box(
	background: Color,
	border: Color,
	border_width: int,
	radius: int,
	horizontal_padding: int,
	vertical_padding: int
) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = horizontal_padding
	style.content_margin_right = horizontal_padding
	style.content_margin_top = vertical_padding
	style.content_margin_bottom = vertical_padding
	return style


static func _outline(color: Color, width: int, radius: int) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = color
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.expand_margin_left = 2.0
	style.expand_margin_top = 2.0
	style.expand_margin_right = 2.0
	style.expand_margin_bottom = 2.0
	return style
