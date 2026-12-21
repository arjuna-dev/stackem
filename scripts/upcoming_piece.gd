extends PanelContainer

# Use the live mesh builder in a separate, render-once world without bodies.
func show_piece(spec: Dictionary):
	name = "Upcoming"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 24
	offset_top = -245
	offset_bottom = -116
	var style := StyleBoxFlat.new()
	style.bg_color = Color("09131ee8")
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel",style)
	var row := HBoxContainer.new()
	add_child(row)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(112,108)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.add_child(picture)
	var view := SubViewport.new()
	view.size = Vector2i(288,288)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	picture.add_child(view)
	picture.texture = view.get_texture()
	var model := preload("res://scripts/architecture_parts.gd").build(spec)
	view.add_child(model)
	var box := AABB()
	for child in model.get_children():
		if child.name.ends_with("_visual"):
			var bounds: AABB = child.mesh.get_aabb()
			box = box.merge(bounds) if box.has_volume() else bounds
	model.position = -box.get_center()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(1.0,box.size.length()*1.06)
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.55
	view.add_child(camera)
	camera.look_at_from_position(Vector3(14,17,28),Vector3.ZERO)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50,-30,0)
	view.add_child(light)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	var dims := "%.2f × %.2f × %.2f m" % [box.size.x,box.size.y,box.size.z]
	for line in ["NEXT PIECE",spec.shape,dims]:
		var label := Label.new()
		label.text = line
		label.custom_minimum_size.x = 246
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size",20 if line==spec.shape else 16)
		if line == "NEXT PIECE":
			label.add_theme_color_override("font_color",Color("ffdb8c"))
		text.add_child(label)
	for control in find_children("*","Control",true,false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
