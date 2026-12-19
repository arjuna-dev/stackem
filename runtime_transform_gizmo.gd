extends Node3D

const AXES = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const AXIS_COLORS = [
	Color(0.95, 0.2, 0.2),
	Color(0.3, 0.9, 0.35),
	Color(0.25, 0.5, 1.0),
]
const HANDLE_TRANSLATE = 0
const HANDLE_ROTATE = 1
const PICK_DISTANCE = 14.0
const AXIS_LENGTH = 2.4
const RING_RADIUS = 1.65

var target: Node3D
var camera: Camera3D
var active_handle_type = -1
var active_axis_index = -1
var drag_plane = Plane()
var drag_start_point = Vector3.ZERO
var drag_start_vector = Vector3.ZERO
var target_start_transform = Transform3D.IDENTITY
var last_drag_amount := 0.0
var applied_drag_amount := 0.0
var pending_transform := Transform3D.IDENTITY
var selection_box: MeshInstance3D
var enabled_translation_axes = [true, true, true]
var enabled_rotation_axes = [true, true, true]


func setup(p_target: Node3D, p_camera: Camera3D) -> void:
	target = p_target
	camera = p_camera
	top_level = true
	_build_visuals()
	refresh_selection_bounds()
	set_selected(true)
	set_physics_process(false)


func set_selected(selected: bool) -> void:
	visible = selected
	set_process_unhandled_input(selected)
	if not selected:
		_end_drag()
		set_physics_process(false)


func configure_axes(translation_axes: Array, rotation_axes: Array) -> void:
	enabled_translation_axes = translation_axes.duplicate()
	enabled_rotation_axes = rotation_axes.duplicate()
	for axis_index in AXES.size():
		var translate_visible = bool(enabled_translation_axes[axis_index])
		var rotate_visible = bool(enabled_rotation_axes[axis_index])
		for child_name in [
			"TranslateAxis%d" % axis_index,
			"TranslateKnob%d" % axis_index,
		]:
			var child = get_node_or_null(child_name)
			if child:
				child.visible = translate_visible
		var ring = get_node_or_null("RotateAxis%d" % axis_index)
		if ring:
			ring.visible = rotate_visible


func refresh_selection_bounds() -> void:
	if not target or not is_instance_valid(target):
		return
	if selection_box:
		selection_box.queue_free()

	var bounds = _get_visual_bounds(target)
	if bounds.size == Vector3.ZERO:
		bounds = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var margin = Vector3.ONE * max(bounds.size.length() * 0.035, 0.08)
	bounds = bounds.grow(margin.x)
	selection_box = MeshInstance3D.new()
	selection_box.name = "SelectionOutline"
	selection_box.mesh = _create_box_lines(bounds, Color(1.0, 0.78, 0.18, 0.9))
	selection_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(selection_box)
	selection_box.top_level = true


func _process(_delta: float) -> void:
	if not target or not is_instance_valid(target) or not camera:
		return
	global_position = target.global_position
	if selection_box:
		selection_box.global_transform = target.global_transform
	var screen_scale = camera.size / 18.0 if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else global_position.distance_to(camera.global_position) * 0.08
	scale = Vector3.ONE * max(screen_scale, 0.2)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not camera:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var handle = _pick_handle(event.position)
			if handle.x >= 0:
				_begin_drag(handle.x, handle.y, event.position)
				get_viewport().set_input_as_handled()
		elif active_handle_type >= 0:
			_end_drag()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and active_handle_type >= 0:
		_update_drag(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if active_handle_type >= 0:
			_queue_target_transform(target_start_transform)
			_end_drag()
			get_viewport().set_input_as_handled()


func _pick_handle(mouse_position: Vector2) -> Vector2i:
	var origin = camera.unproject_position(global_position)
	var best_distance = PICK_DISTANCE
	var best = Vector2i(-1, -1)

	for axis_index in AXES.size():
		if not enabled_translation_axes[axis_index]:
			continue
		var axis_end = camera.unproject_position(
			global_position + AXES[axis_index] * AXIS_LENGTH * scale.x
		)
		var distance = _distance_to_segment(mouse_position, origin, axis_end)
		if distance < best_distance:
			best_distance = distance
			best = Vector2i(HANDLE_TRANSLATE, axis_index)

	for axis_index in AXES.size():
		if not enabled_rotation_axes[axis_index]:
			continue
		var points = _project_ring(axis_index)
		for point_index in points.size():
			var next_index = (point_index + 1) % points.size()
			var distance = _distance_to_segment(
				mouse_position,
				points[point_index],
				points[next_index]
			)
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(HANDLE_ROTATE, axis_index)
	return best


func _begin_drag(handle_type: int, axis_index: int, mouse_position: Vector2) -> void:
	active_handle_type = handle_type
	active_axis_index = axis_index
	target_start_transform = target.global_transform
	last_drag_amount = 0.0
	applied_drag_amount = 0.0
	var axis = AXES[axis_index]
	var ray_origin = camera.project_ray_origin(mouse_position)
	var ray_direction = camera.project_ray_normal(mouse_position)

	if handle_type == HANDLE_TRANSLATE:
		var view_direction = (camera.global_position - global_position).normalized()
		var plane_normal = axis.cross(view_direction).cross(axis).normalized()
		if plane_normal.length_squared() < 0.001:
			plane_normal = axis.cross(camera.global_transform.basis.y).normalized()
		drag_plane = Plane(plane_normal, global_position)
		drag_start_point = drag_plane.intersects_ray(ray_origin, ray_direction)
	else:
		drag_plane = Plane(axis, global_position)
		var hit = drag_plane.intersects_ray(ray_origin, ray_direction)
		if hit:
			drag_start_vector = (hit - global_position).normalized()


func _update_drag(mouse_position: Vector2) -> void:
	var ray_origin = camera.project_ray_origin(mouse_position)
	var ray_direction = camera.project_ray_normal(mouse_position)
	var hit = drag_plane.intersects_ray(ray_origin, ray_direction)
	if not hit:
		return

	var axis = AXES[active_axis_index]
	if active_handle_type == HANDLE_TRANSLATE:
		var distance = (hit - drag_start_point).dot(axis)
		var translated_transform = target_start_transform
		translated_transform.origin += axis * _drag_amount(distance)
		_queue_target_transform(translated_transform)
	else:
		var current_vector = (hit - global_position).normalized()
		if current_vector.length_squared() < 0.001:
			return
		var angle = atan2(
			axis.dot(drag_start_vector.cross(current_vector)),
			drag_start_vector.dot(current_vector)
		)
		var rotated_basis = Basis(axis, _drag_amount(angle, true)) * target_start_transform.basis
		_queue_target_transform(Transform3D(
			rotated_basis.orthonormalized(),
			target_start_transform.origin
		))


func _drag_amount(raw: float, angular := false) -> float:
	var step := raw - last_drag_amount
	if angular:
		step = wrapf(step, -PI, PI)
	last_drag_amount = raw
	var scale_factor := 1.0
	if target.has_method("precision_active") and target.precision_active():
		scale_factor = target.PRECISION_MULTIPLIER
	applied_drag_amount += step * scale_factor
	return applied_drag_amount


func _queue_target_transform(new_transform: Transform3D) -> void:
	# A kinematic body's next physics step can overwrite poses set in a mouse
	# callback. Apply the latest drag using the usual constrained movement.
	pending_transform = new_transform
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	_apply_target_transform(pending_transform)


func _apply_target_transform(new_transform: Transform3D) -> void:
	if target.has_method("apply_manual_transform"):
		target.apply_manual_transform(new_transform)
	else:
		target.global_transform = new_transform


func _end_drag() -> void:
	active_handle_type = -1
	active_axis_index = -1


func _build_visuals() -> void:
	for axis_index in AXES.size():
		var axis_mesh = MeshInstance3D.new()
		axis_mesh.name = "TranslateAxis%d" % axis_index
		var cylinder = CylinderMesh.new()
		cylinder.height = AXIS_LENGTH
		cylinder.top_radius = 0.055
		cylinder.bottom_radius = 0.055
		cylinder.radial_segments = 12
		cylinder.material = _create_axis_material(AXIS_COLORS[axis_index])
		axis_mesh.mesh = cylinder
		axis_mesh.position = AXES[axis_index] * AXIS_LENGTH * 0.5
		axis_mesh.rotation = _axis_mesh_rotation(axis_index)
		axis_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(axis_mesh)

		var axis_knob = MeshInstance3D.new()
		axis_knob.name = "TranslateKnob%d" % axis_index
		var knob_mesh = SphereMesh.new()
		knob_mesh.radius = 0.14
		knob_mesh.height = 0.28
		knob_mesh.material = _create_axis_material(AXIS_COLORS[axis_index])
		axis_knob.mesh = knob_mesh
		axis_knob.position = AXES[axis_index] * AXIS_LENGTH
		axis_knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(axis_knob)

		var ring_mesh = MeshInstance3D.new()
		ring_mesh.name = "RotateAxis%d" % axis_index
		var torus = TorusMesh.new()
		torus.inner_radius = RING_RADIUS - 0.075
		torus.outer_radius = RING_RADIUS + 0.075
		torus.rings = 64
		torus.ring_segments = 10
		torus.material = _create_axis_material(AXIS_COLORS[axis_index])
		ring_mesh.mesh = torus
		ring_mesh.rotation = _axis_mesh_rotation(axis_index)
		ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring_mesh)


func _axis_mesh_rotation(axis_index: int) -> Vector3:
	match axis_index:
		0:
			return Vector3(0, 0, -PI * 0.5)
		2:
			return Vector3(PI * 0.5, 0, 0)
		_:
			return Vector3.ZERO


func _create_box_lines(bounds: AABB, color: Color) -> ImmediateMesh:
	var mesh = ImmediateMesh.new()
	var material = _create_gizmo_material()
	var corners = [
		bounds.position,
		bounds.position + Vector3(bounds.size.x, 0, 0),
		bounds.position + Vector3(bounds.size.x, bounds.size.y, 0),
		bounds.position + Vector3(0, bounds.size.y, 0),
		bounds.position + Vector3(0, 0, bounds.size.z),
		bounds.position + Vector3(bounds.size.x, 0, bounds.size.z),
		bounds.end,
		bounds.position + Vector3(0, bounds.size.y, bounds.size.z),
	]
	var edges = [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	mesh.surface_set_color(color)
	for edge in edges:
		mesh.surface_add_vertex(corners[edge[0]])
		mesh.surface_add_vertex(corners[edge[1]])
	mesh.surface_end()
	return mesh


func _create_gizmo_material() -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	return material


func _create_axis_material(color: Color) -> StandardMaterial3D:
	var material = _create_gizmo_material()
	material.albedo_color = color
	return material


func _project_ring(axis_index: int) -> PackedVector2Array:
	var points = PackedVector2Array()
	var axis = AXES[axis_index]
	var tangent = axis.cross(Vector3.UP)
	if tangent.length_squared() < 0.01:
		tangent = axis.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitangent = axis.cross(tangent).normalized()
	for point_index in 32:
		var angle = TAU * point_index / 32.0
		var world_point = global_position + (
			tangent * cos(angle) + bitangent * sin(angle)
		) * RING_RADIUS * scale.x
		points.append(camera.unproject_position(world_point))
	return points


func _get_visual_bounds(root: Node) -> AABB:
	var has_bounds = false
	var result = AABB()
	for child in root.find_children("*", "MeshInstance3D", true, false):
		if (
			is_ancestor_of(child)
			or child.name == "LaserMesh"
			or child.name.to_lower().ends_with("-convcolonly")
			or child.mesh == null
		):
			continue
		var mesh_instance = child as MeshInstance3D
		var mesh_bounds = mesh_instance.get_aabb()
		for corner_index in 8:
			var corner = mesh_bounds.get_endpoint(corner_index)
			var world_corner = mesh_instance.global_transform * corner
			var local_corner = target.global_transform.affine_inverse() * world_corner
			if has_bounds:
				result = result.expand(local_corner)
			else:
				result = AABB(local_corner, Vector3.ZERO)
				has_bounds = true
	return result


func _distance_to_segment(point: Vector2, start: Vector2, end: Vector2) -> float:
	var segment = end - start
	if segment.length_squared() == 0:
		return point.distance_to(start)
	var t = clamp((point - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
	return point.distance_to(start + segment * t)
