extends Camera3D

const Prefs = preload("res://scripts/player_settings.gd")
var web_callback: JavaScriptObject
var detach_web: JavaScriptObject

@export var target_node_path: NodePath
@export var distance_from_target = 20.0
@export var rotation_speed = 180.0
@export var mouse_orbit_sensitivity = 0.25
var mouse_orbit_scale := 1.0
@export var mouse_pan_sensitivity = 0.015
var trackpad_orbit_gain := 8.0
var trackpad_pan_gain := 8.0
@export var zoom_step = 1.5
@export var initial_pivot_height = 6.0
@export var focus_transition_duration = 0.8

var target: Node3D
var focus_position = Vector3.ZERO
var focus_target: Node3D
var focus_offset = Vector3.ZERO
var current_yaw = 0.0
var target_yaw = 0.0
var pitch = -25.0
var is_rotating = false
var default_size = 30.0
var focus_tween: Tween
var max_zoom := 80.0
var dragging_ring := false
var fixed_25d_mode = false


func _ready() -> void:
	if OS.has_feature("web"):
		web_callback = JavaScriptBridge.create_callback(_web_input)
		JavaScriptBridge.eval(WEB_INPUT, true)
		detach_web = JavaScriptBridge.get_interface("window").stackemCamera(web_callback)
	target = get_node(target_node_path)
	default_size = size
	focus_position = target.global_position + Vector3.UP * initial_pivot_height
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if dragging_ring:
		return
	if fixed_25d_mode:
		if event is InputEventMagnifyGesture:
			size = clamp(size / pow(event.factor, Prefs.factor("zoom")), 8.0, max_zoom)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				size = max(8.0, size - zoom_step * Prefs.factor("zoom"))
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				size = min(max_zoom, size + zoom_step * Prefs.factor("zoom"))
		return

	if event.is_action_pressed("rotate_camera_right"):
		target_yaw += 90.0
		is_rotating = true
	elif event.is_action_pressed("rotate_camera_left"):
		target_yaw -= 90.0
		is_rotating = true

	if event is InputEventMagnifyGesture:
		size = clamp(size / pow(event.factor, Prefs.factor("zoom")), 4.0, max_zoom)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		if event.shift_pressed:
			_pan(-event.delta * trackpad_pan_gain)
		else:
			_orbit(-event.delta * trackpad_orbit_gain)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		if Input.is_key_pressed(KEY_SHIFT):
			_pan(event.relative)
		else:
			_orbit(event.relative * mouse_orbit_scale)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			size = max(4.0, size - zoom_step * Prefs.factor("zoom"))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			size = min(max_zoom, size + zoom_step * Prefs.factor("zoom"))
		elif event.button_index == MOUSE_BUTTON_MIDDLE and event.double_click:
			_reset_focus()


func _process(delta: float) -> void:
	if fixed_25d_mode:
		_update_25d_camera()
		return
	if focus_target and is_instance_valid(focus_target):
		focus_position = focus_target.global_position + focus_offset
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
	var pan_offset = (
		-right * mouse_delta.x + up * mouse_delta.y
	) * mouse_pan_sensitivity * size * Prefs.factor("pan")
	focus_offset += pan_offset
	focus_position += pan_offset


func _orbit(mouse_delta: Vector2) -> void:
	mouse_delta *= Prefs.factor("orbit")
	target_yaw -= mouse_delta.x * mouse_orbit_sensitivity
	current_yaw = target_yaw
	pitch = wrapf(
		pitch - mouse_delta.y * mouse_orbit_sensitivity,
		-180.0,
		180.0
	)


func _update_camera() -> void:
	var yaw = deg_to_rad(current_yaw)
	var pitch_radians = deg_to_rad(pitch)
	var orbit_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch_radians)
	var distance = distance_from_target * size / default_size if projection == PROJECTION_PERSPECTIVE else distance_from_target
	var offset = orbit_basis * Vector3(0.0, 0.0, distance)
	global_position = focus_position + offset
	global_basis = Basis.looking_at(
		focus_position - global_position,
		orbit_basis.y
	)


func set_focus_target(new_target: Node3D) -> void:
	if focus_tween:
		focus_tween.kill()
	focus_target = new_target
	focus_offset = Vector3.ZERO
	if focus_target and is_instance_valid(focus_target):
		focus_position = focus_target.global_position
	_update_camera()


func transition_to_target(new_target: Node3D) -> void:
	if new_target == null or not is_instance_valid(new_target):
		return
	if focus_tween:
		focus_tween.kill()
	focus_target = null
	focus_offset = Vector3.ZERO
	focus_tween = create_tween()
	focus_tween.set_trans(Tween.TRANS_CUBIC)
	focus_tween.set_ease(Tween.EASE_IN_OUT)
	focus_tween.set_parallel(true)
	focus_tween.tween_property(
		self,
		"focus_position",
		new_target.global_position,
		focus_transition_duration
	)
	focus_tween.tween_property(
		self,
		"size",
		default_size,
		focus_transition_duration
	)
	focus_tween.set_parallel(false)
	focus_tween.tween_callback(
		func():
			focus_target = new_target
			focus_position = new_target.global_position
	)


func set_25d_mode(enabled: bool) -> void:
	fixed_25d_mode = enabled
	projection = (
		Camera3D.PROJECTION_ORTHOGONAL
		if enabled
		else Camera3D.PROJECTION_PERSPECTIVE
	)
	if enabled:
		current_yaw = 0.0
		target_yaw = 0.0
		pitch = 0.0
		size = default_size
		_update_25d_camera()
	else:
		_update_camera()


func _update_25d_camera() -> void:
	var target_position = focus_position
	if focus_target and is_instance_valid(focus_target):
		target_position = focus_target.global_position + focus_offset
	global_position = Vector3(target_position.x, target_position.y, 35.0)
	global_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)


func _reset_focus() -> void:
	if focus_target and is_instance_valid(focus_target):
		focus_offset = Vector3.ZERO
		focus_position = focus_target.global_position
	else:
		focus_position = target.global_position + Vector3.UP * initial_pivot_height


# Godot's Web wheel callback carries deltas, but no trackpad device identity.
# Consume once in capture phase, before the engine maps the wheel to buttons.
const WEB_INPUT = """
window.stackemCamera = callback => {
  const canvas = document.getElementById("canvas");
  const opts = {capture:true, passive:false};
  let scale = 1, gesture = false;
  const consume = e => { e.preventDefault(); e.stopImmediatePropagation(); };
  function wheel(e) {
    consume(e);
    if (gesture) return;
    const x = e.deltaX, y = e.deltaY;
    if (e.ctrlKey) callback("pinch", 0, Math.exp(-y * 0.01));
    else {
      const smooth = e.deltaMode === 0 && (x || Math.abs(y) < 80 || !Number.isInteger(y));
      callback(smooth ? "smooth" : "wheel", x, y, e.shiftKey);
    }
  }
  function pinch(e) {
    consume(e);
    if (e.type === "gesturestart") { scale = 1; gesture = true; }
    if (e.type === "gesturechange" && e.scale > 0) {
      callback("pinch", 0, e.scale / scale);
      scale = e.scale;
    }
    if (e.type === "gestureend") gesture = false;
  }
  const types = ["gesturestart","gesturechange","gestureend"];
  canvas.addEventListener("wheel", wheel, opts);
  types.forEach(t => canvas.addEventListener(t, pinch, opts));
  return {detach() {
    canvas.removeEventListener("wheel", wheel, opts);
    types.forEach(t => canvas.removeEventListener(t, pinch, opts));
  }};
};
"""


func _exit_tree() -> void:
	if detach_web:
		detach_web.detach()


func _web_input(args: Array) -> void:
	if dragging_ring:
		return
	if not can_process() or not current or get_viewport().get_meta("menu_blocks_piece_input", false):
		return
	var low := 8.0 if fixed_25d_mode else 4.0
	var kind: String = args[0]
	if kind in ["smooth", "wheel"]:
		# High-resolution mice and fast vertical swipes can be indistinguishable.
		var mode: int = Prefs.values.get("scroll", 0)
		if mode == 1 or (mode == 0 and kind == "smooth"):
			kind = "pan" if args[3] else "orbit"
		else:
			kind = "wheel"
	match kind:
		"pinch":
			size = clampf(size / pow(args[2], Prefs.factor("zoom")), low, max_zoom)
		"wheel":
			size = clampf(size + signf(args[2]) * zoom_step * Prefs.factor("zoom"), low, max_zoom)
		"orbit", "pan":
			if fixed_25d_mode:
				return
			# Browser pixel deltas to gesture units, preserving the mode's gain.
			var delta := -Vector2(args[1], args[2]) / 10.0
			if kind == "pan":
				_pan(delta * trackpad_pan_gain)
			else:
				_orbit(delta * trackpad_orbit_gain)
