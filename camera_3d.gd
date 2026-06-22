extends Camera3D

signal control_mode_changed(editor_navigation_enabled: bool)

@export var target_node_path: NodePath
@export var distance_from_target = 20.0
@export var rotation_speed = 180.0
@export var height_offset = 10.0
@export var mouse_orbit_sensitivity = 0.25
@export var mouse_pan_sensitivity = 0.015
@export var zoom_step = 1.5
@export var initial_pivot_height = 6.0

var target: Node3D
var focus_position = Vector3.ZERO
var current_yaw = 0.0
var target_yaw = 0.0
var pitch = -25.0
var editor_navigation_enabled = true
var is_rotating = false


func _ready() -> void:
	target = get_node(target_node_path)
	focus_position = target.global_position + Vector3.UP * initial_pivot_height
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		editor_navigation_enabled = not editor_navigation_enabled
		control_mode_changed.emit(editor_navigation_enabled)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("rotate_camera_right"):
		target_yaw += 90.0
		is_rotating = true
	elif event.is_action_pressed("rotate_camera_left"):
		target_yaw -= 90.0
		is_rotating = true

	if not editor_navigation_enabled:
		return

	if event is InputEventMagnifyGesture:
		size = clamp(size / event.factor, 4.0, 80.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		if event.shift_pressed:
			_pan(-event.delta * 8.0)
		else:
			_orbit(-event.delta * 8.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		if Input.is_key_pressed(KEY_SHIFT):
			_pan(event.relative)
		else:
			_orbit(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			size = max(4.0, size - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			size = min(80.0, size + zoom_step)
		elif event.button_index == MOUSE_BUTTON_MIDDLE and event.double_click:
			focus_position = target.global_position + Vector3.UP * initial_pivot_height


func _process(delta: float) -> void:
	if is_rotating:
		var angle_difference = wrapf(target_yaw - current_yaw, -180.0, 180.0)
		var angle_step = rotation_speed * delta
		if abs(angle_difference) <= angle_step:
			current_yaw = target_yaw
			is_rotating = false
		else:
			current_yaw += angle_step * sign(angle_difference)
	_update_camera()


func _pan(mouse_delta: Vector2) -> void:
	var right = global_transform.basis.x.normalized()
	var up = global_transform.basis.y.normalized()
	focus_position += (
		-right * mouse_delta.x + up * mouse_delta.y
	) * mouse_pan_sensitivity * size


func _orbit(mouse_delta: Vector2) -> void:
	target_yaw -= mouse_delta.x * mouse_orbit_sensitivity
	current_yaw = target_yaw
	pitch = clamp(
		pitch - mouse_delta.y * mouse_orbit_sensitivity,
		-80.0,
		-5.0
	)


func _update_camera() -> void:
	var yaw = deg_to_rad(current_yaw)
	var pitch_radians = deg_to_rad(pitch)
	var horizontal_distance = distance_from_target * cos(pitch_radians)
	var offset = Vector3(
		horizontal_distance * sin(yaw),
		-distance_from_target * sin(pitch_radians) + height_offset,
		horizontal_distance * cos(yaw)
	)
	global_position = focus_position + offset
	look_at(focus_position, Vector3.UP)
