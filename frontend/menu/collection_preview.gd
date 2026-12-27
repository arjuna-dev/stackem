extends SubViewportContainer

const Art = preload("res://frontend/multiplayer/avatar_art.gd")
const Pieces = preload("res://native_piece_factory.gd")
const Style = preload("res://scripts/tower_style.gd")
var view := SubViewport.new()
var pivot := Node3D.new()
var avatar: Control
var elapsed := 0.0
var portrait := false
var camera := Camera3D.new()
var environment := WorldEnvironment.new()


func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_2X
	view.size = Vector2i(880,495)
	add_child(view)
	stretch = true
	view.add_child(pivot)
	view.add_child(environment)
	clear()
	camera.name = "Camera3D"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.5
	view.add_child(camera)
	camera.position = Vector3(0,3.6,10)
	camera.look_at(Vector3.ZERO)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38,-27,0)
	key.light_energy = 1.6
	view.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-28,150,0)
	fill.light_energy = 0.75
	view.add_child(fill)


func _process(delta: float):
	elapsed += delta
	if portrait:
		pivot.rotation.y = -0.17 + sin(elapsed*0.8)*0.38
	else:
		pivot.rotate_y(delta * 0.32)


func clear():
	environment.environment = null
	view.transparent_bg = true
	if is_instance_valid(avatar):
		view.remove_child(avatar)
		avatar.queue_free()
		avatar = null
	for node in pivot.get_children():
		pivot.remove_child(node)
		node.queue_free()
	set_process(false)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func display(group: String, id: String, active_theme: String, active_blocks: String):
	clear()
	elapsed = 0
	portrait = group == "avatar"
	camera.position = Vector3(0,1.9 if portrait else 3.6,10)
	camera.look_at(Vector3.ZERO)
	camera.size = 6.5 if portrait else 5.6
	pivot.rotation.y = -0.17 if portrait else -0.35
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	set_process(true)
	if portrait and (id in Art.IDS or id in Art.PREMIUM_IDS):
		var model := preload("res://frontend/menu/starter_portrait.gd").new()
		pivot.add_child(model)
		model.build(id)
		return
	if portrait:
		var art := Art.new()
		avatar = art
		art.avatar = id
		view.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	var cosmic := (id if group == "theme" else active_theme) == "cosmic_obsidian"
	var spectrum := (id if group == "blocks" else active_blocks) == "obsidian_spectrum"
	environment.environment = Style.environment(cosmic)
	view.transparent_bg = false
	var ground := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(4.55, 0.25, 4.55)
	ground.mesh = slab
	ground.position.y = -2.05
	pivot.add_child(ground)
	Style.ground_visuals(ground, cosmic, Style.platform_rim(cosmic))
	var pad := Node3D.new()
	pad.position.y = -1.925
	pivot.add_child(pad)
	Style.pad_visuals(pad, Vector3(2.8, 0.08, 2.8), cosmic)
	var positions := [Vector3(0,-1.55,0), Vector3(-0.70,-0.64,0), Vector3(0.8,-0.64,0), Vector3(0,0.86,0)]
	var shapes := ["Square slab", "Cube", "Cylinder", "Sphere"]
	for i in shapes.size():
		var piece = Pieces.create_infinite(shapes[i])
		piece.scale = Vector3.ONE * (0.90 if i == 0 else 0.67)
		piece.position = positions[i]
		pivot.add_child(piece)
		Style.finish(piece, spectrum)
