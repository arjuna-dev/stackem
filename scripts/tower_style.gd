extends RefCounted

const MIDNIGHT := Color("#10191E")
const GRAPHITE := Color("#303842")
const EMBER := Color("#FF7840")
const WHITE := Color("#FFFFFF")
const TITANIUM := Color("#607D9B")
const DEEP_SPACE := Color("#060812")
const TEAL := Color("#36D8D0")
const COSMIC_METAL := Color("#697487")
const COSMIC_RIM := Color("#A78BFA")
const OBSIDIAN := Color("#252A34")
const SPECTRUM := [Color("FF4059"), EMBER, Color("FFC744"), Color("34D399"),
	TEAL, Color("38BDF8"), Color("E4F0FF"), COSMIC_RIM]
static var clouds: NoiseTexture2D
static var metals := {}
static var edges := {}


static func environment(cosmic: bool) -> Environment:
	var world := Environment.new()
	world.background_mode = Environment.BG_SKY if cosmic else Environment.BG_COLOR
	world.background_color = DEEP_SPACE if cosmic else MIDNIGHT
	if cosmic:
		if not clouds:
			var noise := FastNoiseLite.new()
			noise.seed = 718
			noise.frequency = 0.015
			noise.fractal_octaves = 5
			clouds = NoiseTexture2D.new()
			clouds.seamless = true
			clouds.noise = noise
		var sky_material := ShaderMaterial.new()
		sky_material.shader = preload("res://scripts/cosmic_sky.gdshader")
		sky_material.set_shader_parameter("clouds", clouds)
		sky_material.set_shader_parameter("deep_space", DEEP_SPACE)
		world.sky = Sky.new()
		world.sky.process_mode = Sky.PROCESS_MODE_REALTIME
		world.sky.sky_material = sky_material
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = COSMIC_METAL.lerp(WHITE, 0.72) if cosmic else WHITE
	world.ambient_light_energy = 0.34
	world.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.glow_enabled = true
	world.ssao_enabled = true
	world.ssao_radius = 2.5
	world.ssao_intensity = 1.35
	return world


static func platform_body(cosmic: bool) -> Color:
	return OBSIDIAN if cosmic else GRAPHITE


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


static func ground_visuals(mesh: MeshInstance3D, cosmic: bool, accent: Color) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/platform.gdshader")
	mat.set_shader_parameter("size", mesh.mesh.get_aabb().size)
	mat.set_shader_parameter("cosmic", cosmic)
	mat.set_shader_parameter("landing", Color("DDE5F4") if cosmic else WHITE)
	mat.set_shader_parameter("landing_glow", 0.35 if cosmic else 4.5)
	mat.set_shader_parameter("body", platform_body(cosmic))
	mat.set_shader_parameter("accent", accent)
	mat.set_shader_parameter("metal", 0.39 if cosmic else 0.18)
	mat.set_shader_parameter("inner_size", Vector2.ZERO)
	mesh.material_override = mat


static func pad_visuals(pad: Node3D, size: Vector3, cosmic: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.name = "PlatformTop"
	part.mesh = mesh
	ground_visuals(part, cosmic, platform_rim(cosmic))
	part.material_override.set_shader_parameter("inner_size", Vector2(size.x, size.z))
	pad.add_child(part)
	if not cosmic:
		# Raised platforms need a receiver for spill beyond the box silhouette.
		var halo := MeshInstance3D.new()
		halo.name = "LandingHalo"
		var plane := PlaneMesh.new()
		plane.size = Vector2(size.x, size.z) + Vector2.ONE * 2.4
		halo.mesh = plane
		halo.position.y = -size.y * 0.5 + 0.005
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var spill := ShaderMaterial.new()
		spill.shader = preload("res://scripts/landing_halo.gdshader")
		spill.set_shader_parameter("half_size", Vector2(size.x, size.z) * 0.5)
		halo.material_override = spill
		part.add_child(halo)


static func spectrum_accent(color: Color) -> Color:
	# The native palette is a continuous hue wheel. Map the cool periwinkle
	# range and neutral pieces to platinum, keeping red wrapped through zero.
	if color.s < 0.12:
		return SPECTRUM[6]
	var degrees := color.h * 360.0
	var boundaries := [13, 33, 90, 167, 188, 221, 243, 307]
	for i in boundaries.size():
		if degrees < boundaries[i]:
			return SPECTRUM[i]
	return SPECTRUM[0]


static func finish(model: Node, spectrum: bool) -> void:
	if not spectrum or not is_instance_valid(model):
		return
	# The native factory emits each body followed by its optional edge lines.
	# Composite shapes can use more than one color. Cache at most eight pairs.
	var accent := WHITE
	for part in _visual_meshes(model):
		if _is_edge(part):
			if edges.has(accent):
				part.material_override = edges[accent]
			continue
		var original := part.get_active_material(0) as StandardMaterial3D
		if not original:
			continue
		accent = spectrum_accent(original.albedo_color)
		if not metals.has(accent):
			var metal := ShaderMaterial.new()
			metal.shader = preload("res://scripts/spectrum.gdshader")
			metal.set_shader_parameter("body", OBSIDIAN)
			metal.set_shader_parameter("accent", accent)
			metals[accent] = metal
			var neon := surface(accent, 0.5, 0.0, 1.7)
			neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			edges[accent] = neon
		part.material_override = metals[accent]


static func _is_edge(part: MeshInstance3D) -> bool:
	return part.has_meta("native_edge") or part.name.ends_with("_edge_lines")


static func locked(model: Node) -> void:
	if not is_instance_valid(model):
		return
	var material := surface(TITANIUM, 0.67, 0.09)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for part in _visual_meshes(model):
		if _is_edge(part):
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
