extends PanelContainer

signal back_requested
signal try_requested(piece_name: String)

const Catalog = preload("res://native_piece_catalog.gd")
const Factory = preload("res://native_piece_factory.gd")
const PAGE_SIZE = 12
var matches: Array = []
var page := 0
var selected := ""
var view: SubViewport
var pivot: Node3D
var zoom := 1.0


func _ready() -> void:
	%Back.pressed.connect(back_requested.emit)
	%Search.text_changed.connect(_search)
	%Prev.pressed.connect(_page.bind(-1))
	%Next.pressed.connect(_page.bind(1))
	%Try.pressed.connect(func(): try_requested.emit(selected))
	%Reset.pressed.connect(_reset)
	%Preview.gui_input.connect(_rotate)
	_search("")


func restore_focus() -> void:
	%Try.grab_focus.call_deferred()


func _search(query: String) -> void:
	query = query.strip_edges()
	matches.clear()
	for item in Catalog.PIECES:
		if query.is_empty() or item.name.containsn(query):
			matches.append(item)
	page = 0
	_page(0)


func _page(delta: int) -> void:
	page += delta
	for child in %Grid.get_children():
		%Grid.remove_child(child)
		child.queue_free()
	var start = page * PAGE_SIZE
	var end = mini(start + PAGE_SIZE, matches.size())
	%Prev.disabled = page == 0
	%Next.disabled = end == matches.size()
	%Count.text = "%d SHAPES    /    SHOWING %d TO %d" % [matches.size(), start + 1, end]
	%Page.text = "Page %d of %d" % [page + 1, ceili(matches.size() / float(PAGE_SIZE))]
	%Detail.visible = not matches.is_empty()
	if matches.is_empty():
		%Count.text = "NO MATCHES"
		%Page.text = "Try another name or clear the search."
		return
	for index in range(start, end):
		var item = matches[index]
		var card = Button.new()
		card.custom_minimum_size = Vector2(228, 214)
		card.tooltip_text = item.name.capitalize()
		var caption = Label.new()
		caption.position = Vector2(8, 149)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_font_size_override("font_size", 15)
		caption.text = card.tooltip_text
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(caption)
		caption.size = Vector2(212, 58)
		var image = TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.position = Vector2(44, 10)
		image.size = Vector2(140, 140)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(image)
		card.pressed.connect(_select.bind(index))
		%Grid.add_child(card)
		var thumbnail = _make_view(card, item.name, 260)
		image.texture = thumbnail.get_texture()
	_select(start)


func _select(index: int) -> void:
	var item = matches[index]
	selected = item.name
	for card in %Grid.get_children():
		card.theme_type_variation = &"ModeButton" if card.get_index() == index % PAGE_SIZE else &"QuietButton"
		card.modulate = Color.WHITE if card.get_index() == index % PAGE_SIZE else Color(0.84,0.89,0.9)
		card.remove_theme_stylebox_override("normal")
		if card.get_index() == index % PAGE_SIZE:
			card.add_theme_stylebox_override("normal", get_theme_stylebox("hover", "Button"))
	%Name.text = selected.capitalize()
	%Category.text = "%03d   /   %s" % [Catalog.PIECES.find(item) + 1, item.category.to_upper()]
	if is_instance_valid(view):
		view.queue_free()
	view = _make_view(%Preview, selected, 800)
	%Preview.texture = view.get_texture()
	pivot = view.get_node("Pivot")
	var dimensions = view.get_meta("dimensions")
	%Size.text = "Width %.2f m     Height %.2f m     Depth %.2f m" % [dimensions.x, dimensions.y, dimensions.z]
	_reset()


# Each preview renders only when its orientation or zoom changes.
func _make_view(parent: Control, piece_name: String, pixels: int) -> SubViewport:
	var viewport = SubViewport.new()
	viewport.size = Vector2i(pixels, pixels)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(viewport)
	var holder = Node3D.new()
	holder.name = "Pivot"
	viewport.add_child(holder)
	var model = Factory.create(piece_name)
	holder.add_child(model)
	var bounds = AABB()
	for part in model.get_children():
		if part.name.ends_with("_visual"):
			var box = part.transform * part.mesh.get_aabb()
			bounds = bounds.merge(box) if bounds.has_volume() else box
	model.position = -bounds.get_center()
	viewport.set_meta("dimensions", bounds.size)
	holder.scale = Vector3.ONE * 3.8 / bounds.size.length()
	holder.rotation_degrees = Vector3(24, -32, 0)
	var camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	camera.position.z = 6
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.55
	viewport.add_child(camera)
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -35, 0)
	light.light_energy = 1.5
	viewport.add_child(light)
	return viewport


func _reset() -> void:
	zoom = 1.0
	pivot.rotation_degrees = Vector3(24, -32, 0)
	_refresh()


func _rotate(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pivot.rotate_y(event.relative.x * 0.012)
		pivot.rotate_x(event.relative.y * 0.012)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom *= 1.12
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom /= 1.12
	elif event is InputEventMagnifyGesture:
		zoom *= event.factor
	else:
		return
	accept_event()
	_refresh()


func _refresh() -> void:
	zoom = clampf(zoom, 0.6, 3.0)
	view.get_camera_3d().size = 4.0 / zoom
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
