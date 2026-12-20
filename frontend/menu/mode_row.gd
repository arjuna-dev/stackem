extends Button

var index: int


func configure(mode: Dictionary, number: int) -> void:
	index = number
	text = mode.name
	tooltip_text = mode.description
	custom_minimum_size.y = 146
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flat = true
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)
	var lines := VBoxContainer.new()
	add_child(lines)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 116
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	for item in [[mode.name.to_upper(), 29, Color.WHITE], [mode.description, 21, Color("dfe8ee")], [mode.category, 17, Color("9baeba")]]:
		var line := Label.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.text = item[0]
		line.add_theme_font_size_override("font_size", item[1])
		line.add_theme_color_override("font_color", item[2])
		lines.add_child(line)


func _draw() -> void:
	if has_focus() or is_hovered():
		draw_rect(Rect2(0,15,4,size.y-30),Color("ff815b"))
	if index > 0:
		draw_line(Vector2(18,0), Vector2(size.x-18,0), Color("354656"), 1)
	draw_set_transform(Vector2(56, size.y/2))
	match index:
		0:
			var loop := PackedVector2Array()
			for i in 81:
				var t := TAU * i / 80
				loop.append(Vector2(30*sin(t), 14*sin(2*t)))
			draw_polyline(loop, Color.WHITE, 4, true)
		1:
			draw_arc(Vector2(0,4), 20, 0, TAU, 64, Color.WHITE, 4, true)
			stroke([Vector2(-8,-24), Vector2(8,-24)])
			stroke([Vector2(0,-24), Vector2(0,-17)])
			stroke([Vector2(0,4), Vector2(10,-6)])
		2:
			stroke([Vector2(-23,-23), Vector2(23,-23)])
			stroke([Vector2(-17,4), Vector2(0,-13), Vector2(17,4)])
			stroke([Vector2(0,-13), Vector2(0,25)])
		3:
			stroke([Vector2(-16,-21),Vector2(16,-21),Vector2(13,-2),Vector2(0,9),Vector2(-13,-2),Vector2(-16,-21)])
			for side in [-1,1]:
				stroke([Vector2(side*16,-16),Vector2(side*25,-16),Vector2(side*23,-5),Vector2(side*12,0)])
			stroke([Vector2(0,9),Vector2(0,22)])
			stroke([Vector2(-14,22),Vector2(14,22)])


func stroke(points: PackedVector2Array) -> void:
	draw_polyline(points, Color.WHITE, 4, true)
