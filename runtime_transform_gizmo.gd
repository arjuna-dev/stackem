extends Node3D

const AXES = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const AXIS_COLORS = [
	Color(0.95, 0.2, 0.2),
	Color(0.3, 0.9, 0.35),
	Color(0.25, 0.5, 1.0),
]
const PICK_DISTANCE = 14.0
const RING_RADIUS = 1.65

var target: Node3D
var camera: Camera3D
var active_axis_index := -1
var last_mouse := Vector2.ZERO
var pending_angle := 0.0
var pending_axis := Vector3.ZERO
var radius := RING_RADIUS
var enabled_rotation_axes = [true, true, true]


func setup(p_target: Node3D, p_camera: Camera3D) -> void:
	target = p_target
	camera = p_camera
	top_level = true
	_build_visuals()
	set_selected(true)
	set_physics_process(false)


func set_selected(selected: bool) -> void:
	visible = selected
	set_process_unhandled_input(selected)
	if not selected:
		_end_drag()
		pending_angle = 0
		set_physics_process(false)


func configure_axes(rotation_axes: Array) -> void:
	enabled_rotation_axes = rotation_axes.duplicate()
	for axis in AXES.size():
		get_node("RotateAxis%d" % axis).visible = rotation_axes[axis]


func refresh_selection_bounds() -> void:
	radius = maxf(RING_RADIUS, target.hull_radius + 0.15)


func _exit_tree() -> void:
	_end_drag()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_end_drag()


func _process(_delta: float) -> void:
	if not target or not is_instance_valid(target) or not camera:
		return
	global_position = target.global_position
	var screen_scale = camera.size / 18.0 if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else global_position.distance_to(camera.global_position) * 0.08
	scale = Vector3.ONE * maxf(screen_scale, radius / RING_RADIUS)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not camera:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			var handle = _pick_handle(event.position)
			if handle.x >= 0:
				active_axis_index = handle.y
				last_mouse = event.position
				camera.dragging_ring = true
				get_viewport().set_input_as_handled()
		elif active_axis_index >= 0:
			_end_drag()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and active_axis_index >= 0:
		_update_drag(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if active_axis_index >= 0:
			pending_angle = 0
			_end_drag()
			get_viewport().set_input_as_handled()


func _pick_handle(mouse_position: Vector2) -> Vector2i:
	var best_distance = PICK_DISTANCE
	var best = Vector2i(-1, -1)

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
				best = Vector2i(1, axis_index)
	return best


func _update_drag(mouse: Vector2) -> void:
	var axis: Vector3 = AXES[active_axis_index]
	# Use angular motion on the ring plane. Edge-on rings project to a
	# line, so drag along the visible tangent instead of dividing by zero.
	var ray := camera.project_ray_normal(last_mouse)
	var angle := 0.0
	if absf(ray.dot(axis)) < 0.14:
		var tangent := axis.cross(-camera.global_basis.z).normalized()
		var span := camera.unproject_position(global_position + tangent * RING_RADIUS * scale.x) - camera.unproject_position(global_position)
		angle = (mouse - last_mouse).dot(span) / maxf(1.0, span.length_squared())
	else:
		var plane := Plane(axis, global_position)
		var a = plane.intersects_ray(camera.project_ray_origin(last_mouse), ray)
		var b = plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
		if a != null and b != null:
			angle = (a - global_position).signed_angle_to(b - global_position, axis)
	last_mouse = mouse
	if target.precision_active():
		angle *= target.PRECISION_MULTIPLIER
	if axis != pending_axis:
		pending_angle = 0
	pending_axis = axis
	pending_angle += angle
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	if not visible or not is_instance_valid(target) or target.is_dropped:
		return
	# Read the live origin here so simultaneous keyboard movement is never undone.
	var pose := target.global_transform
	pose.basis = (Basis(pending_axis, pending_angle) * pose.basis).orthonormalized()
	pending_angle = 0
	target.apply_manual_transform(pose)


func _end_drag() -> void:
	if active_axis_index >= 0 and is_instance_valid(camera):
		camera.dragging_ring = false
	active_axis_index = -1


func _build_visuals() -> void:
	for axis_index in AXES.size():
		var ring_mesh = MeshInstance3D.new()
		ring_mesh.name = "RotateAxis%d" % axis_index
		var torus = TorusMesh.new()
		torus.inner_radius = RING_RADIUS - 0.035
		torus.outer_radius = RING_RADIUS + 0.035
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


func _create_gizmo_material() -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = false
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


func _distance_to_segment(point: Vector2, start: Vector2, end: Vector2) -> float:
	var segment = end - start
	if segment.length_squared() == 0:
		return point.distance_to(start)
	var t = clamp((point - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
	return point.distance_to(start + segment * t)
