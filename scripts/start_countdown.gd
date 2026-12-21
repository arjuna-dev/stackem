extends CanvasLayer

var label := Label.new()
var remaining := 3.0


func _ready() -> void:
	name = "Countdown"
	get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	layer = 80
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var shade := ColorRect.new()
	shade.color = Color(0.02,0.04,0.07,0.55)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",112)
	label.add_theme_color_override("font_color",Color("ffdb8c"))
	label.add_theme_constant_override("outline_size",6)
	label.text = "3"


func _process(delta: float) -> void:
	remaining -= delta
	if remaining > 0:
		label.text = str(ceili(remaining))
		return
	get_parent().process_mode = Node.PROCESS_MODE_INHERIT
	queue_free()
