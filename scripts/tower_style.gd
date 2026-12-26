extends RefCounted

const MIDNIGHT := Color("#080C10")
const GRAPHITE := Color("#303842")
const EMBER := Color("#FF7840")
const WHITE := Color("#F5F5F5")
const TITANIUM := Color("#607D9B")
const COSMIC_BODY := Color("#252934")
const COSMIC_RIM := Color("#A78BFA")
const OBSIDIAN := Color("#11141B")


static func environment(cosmic: bool) -> Environment:
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = MIDNIGHT.lerp(COSMIC_RIM, 0.1) if cosmic else MIDNIGHT
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = WHITE
	world.ambient_light_energy = 0.48
	world.reflected_light_source = Environment.REFLECTED_SOURCE_DISABLED
	world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.glow_enabled = true
	world.ssao_enabled = true
	world.ssao_radius = 2.5
	world.ssao_intensity = 1.35
	return world


static func platform_body(cosmic: bool) -> Color:
	return COSMIC_BODY if cosmic else GRAPHITE


static func platform_rim(cosmic: bool) -> Color:
	return COSMIC_RIM if cosmic else EMBER


static func surface(color: Color, roughness: float, metallic: float, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if glow > 0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material


static func pad_visuals(pad: Node3D, size: Vector3, cosmic: bool) -> void:
	# Split the existing pad profile into body, rim and a contact surface.
	# Their combined dimensions match the unchanged box collider.
	var band := minf(size.y / 5.0, 0.055)
	var body_height := size.y - 2.0 * band
	_pad_band(pad, "PlatformBody", size, body_height, -band, surface(platform_body(cosmic), 0.56, 0.26))
	_pad_band(pad, "PlatformRim", size, band, size.y / 2.0 - band * 1.5, surface(platform_rim(cosmic), 0.64, 0.1, 0.55))
	_pad_band(pad, "PlatformTop", size, band, size.y / 2.0 - band * 0.5, surface(WHITE, 0.8, 0.02, 0.28))


static func _pad_band(pad: Node3D, label: String, size: Vector3, height: float, y: float, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, height, size.z)
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.position.y = y
	pad.add_child(part)


static func finish(model: Node, spectrum: bool) -> void:
	if not spectrum or not is_instance_valid(model):
		return
	var edge_color := WHITE
	var edges: Array[MeshInstance3D] = []
	for part in _visual_meshes(model):
		if part.has_meta("native_edge") or part.name.ends_with("_edge_lines"):
			edges.append(part)
			continue
		var original := part.get_active_material(0) as StandardMaterial3D
		if not original:
			continue
		var color := original.albedo_color
		var tint := Color.from_hsv(color.h, color.s, OBSIDIAN.v)
		var colored_body := Color.from_hsv(color.h, color.s * 0.48, OBSIDIAN.v + 0.14)
		var metal := original.duplicate() as StandardMaterial3D
		metal.albedo_color = colored_body
		metal.metallic = 0.62
		metal.roughness = 0.34
		metal.rim_enabled = true
		metal.rim = 0.36
		metal.rim_tint = 0.7
		metal.emission_enabled = true
		metal.emission = tint
		metal.emission_energy_multiplier = 0.35
		part.material_override = metal
		edge_color = Color.from_hsv(color.h, color.s, 1.0)
	var neon := surface(edge_color, 0.5, 0.0)
	neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for edge in edges:
		edge.material_override = neon


static func locked(model: Node) -> void:
	if not is_instance_valid(model):
		return
	var material := surface(TITANIUM, 0.67, 0.09)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for part in _visual_meshes(model):
		if part.has_meta("native_edge") or part.name.ends_with("_edge_lines"):
			part.hide()
		else:
			part.material_override = material


static func _visual_meshes(model: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if model is MeshInstance3D and model.mesh:
		meshes.append(model)
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh and not part.name.ends_with("-convcolonly") and not part.is_queued_for_deletion():
			meshes.append(part)
	return meshes
