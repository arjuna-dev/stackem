extends RigidBody3D

signal dropped
signal drop_requested

const RuntimeTransformGizmo = preload("res://runtime_transform_gizmo.gd")

@export var speed = 4
@export var safe_distance = 5.0
var camera : Camera3D = null

# start-- Joystick
@export var joystick_left : VirtualJoystick
@export var joystick_right : VirtualJoystick
var move_vector := Vector2.ZERO
# Joystick --end

var is_dropped = false
@onready var ray_cast = $RayCast3D
@onready var placeholder_collision = $CollisionShape3D

var downloaded_model = null
var transform_gizmo = null
var multiplayer_authority = false
var input_enabled = true
var multiplayer_piece_index = -1

func set_camera(cam: Camera3D):
	camera = cam
	if not transform_gizmo:
		transform_gizmo = RuntimeTransformGizmo.new()
		transform_gizmo.name = "RuntimeTransformGizmo"
		add_child(transform_gizmo)
		transform_gizmo.setup(self, camera)

func set_editor_navigation_enabled(enabled: bool) -> void:
	if transform_gizmo:
		transform_gizmo.set_editor_navigation_enabled(enabled)

func set_server_drop_authority(enabled: bool) -> void:
	multiplayer_authority = enabled

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if transform_gizmo:
		transform_gizmo.set_selected(enabled)

func set_downloaded_model(model: Node) -> void:
	if downloaded_model and downloaded_model.is_inside_tree():
		downloaded_model.queue_free()
	downloaded_model = model
	downloaded_model.name = "DownloadedModel"
	add_child(downloaded_model)
	var collision_count = _install_downloaded_collisions(downloaded_model)
	placeholder_collision.disabled = collision_count > 0
	if transform_gizmo:
		transform_gizmo.refresh_selection_bounds()
	print("Installed %d downloaded collision hulls" % collision_count)

func _install_downloaded_collisions(root: Node) -> int:
	var collision_meshes: Array[MeshInstance3D] = []
	_find_collision_meshes(root, collision_meshes)

	for mesh_instance in collision_meshes:
		var collision_shape = CollisionShape3D.new()
		collision_shape.name = mesh_instance.name.trim_suffix("-convcolonly")
		collision_shape.shape = mesh_instance.mesh.create_convex_shape()
		collision_shape.transform = global_transform.affine_inverse() * mesh_instance.global_transform
		add_child(collision_shape)
		mesh_instance.visible = false
		mesh_instance.queue_free()

	return collision_meshes.size()

func _find_collision_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.name.to_lower().ends_with("-convcolonly"):
		result.append(node)
	for child in node.get_children():
		_find_collision_meshes(child, result)

func get_world_top_y() -> float:
	var top_y = global_position.y
	for child in get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		var debug_mesh = child.shape.get_debug_mesh()
		if debug_mesh == null:
			continue
		var bounds = debug_mesh.get_aabb()
		for endpoint_index in range(8):
			var world_point = child.global_transform * bounds.get_endpoint(endpoint_index)
			top_y = max(top_y, world_point.y)
	return top_y

func _ready():
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true


func sync_manual_transform() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(
		get_rid(),
		PhysicsServer3D.BODY_STATE_TRANSFORM,
		global_transform
	)
	reset_physics_interpolation()


func apply_manual_transform(new_transform: Transform3D) -> void:
	global_transform = new_transform
	sync_manual_transform()


func _physics_process(delta):
	if is_dropped or not input_enabled:
		return

	var input_vector = Vector3.ZERO
	if Input.is_action_pressed("move_right"):
		input_vector.x += 1
	if Input.is_action_pressed("move_left"):
		input_vector.x -= 1
	if Input.is_action_pressed("move_forward"):
		input_vector.z -= 1
	if Input.is_action_pressed("move_back"):
		input_vector.z += 1
	if Input.is_action_pressed("move_up"):
		input_vector.y += 1
	if Input.is_action_pressed("move_down"):
		input_vector.y -= 1

	var rotation_speed = deg_to_rad(90) * delta	# 90 degrees per second
	if camera:
		var camera_basis = camera.global_transform.basis
		var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized() 
		var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()
		if Input.is_action_pressed("rotate_object_left"):
			rotate(Vector3.UP, -rotation_speed)
		if Input.is_action_pressed("rotate_object_right"):
			rotate(Vector3.UP, rotation_speed)
		if Input.is_action_pressed("rotate_object_up") and not Input.is_key_pressed(KEY_SHIFT):
			rotate(right, -rotation_speed)
		if Input.is_action_pressed("rotate_object_down") and not Input.is_key_pressed(KEY_SHIFT):
			rotate(right, rotation_speed)
		if Input.is_action_pressed("rotate_object_roll_left") and not Input.is_key_pressed(KEY_SHIFT):
			rotate(forward, rotation_speed)
		if Input.is_action_pressed("rotate_object_roll_right") and not Input.is_key_pressed(KEY_SHIFT):
			rotate(forward, -rotation_speed)
		if Input.is_action_just_pressed("drop_object"):
			_on_drop_button_pressed()
			
		move_vector = Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		input_vector.x += move_vector.x
		input_vector.z += move_vector.y
		input_vector = adjust_input_for_camera_rotation(input_vector)
		position += input_vector * speed * delta
		sync_manual_transform()
	else:
		print("Camera reference is null!")

func adjust_input_for_camera_rotation(input_vector: Vector3) -> Vector3:
	var camera_basis = camera.global_transform.basis
	var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized()    # Flattened Right
	var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()  # Flattened Forward
	var horizontal_movement = right * input_vector.x
	var depth_movement = forward * input_vector.z  # Negate forward to match Godot's -Z forward direction
	var vertical_movement = Vector3(0, input_vector.y, 0)
	var final_direction = horizontal_movement + depth_movement + vertical_movement
	return final_direction

func _on_drop_button_pressed():
	if is_dropped:
		return
	if multiplayer_authority:
		emit_signal("drop_requested")
		return
	commit_drop()

func commit_drop():
	if is_dropped:
		return
	print("_on_drop_button_pressed() called on obj_0")
	is_dropped = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	ray_cast.visible = false
	ray_cast.set_process(false)
	if transform_gizmo:
		transform_gizmo.set_selected(false)
	set_physics_process(false)
	freeze = false
	emit_signal("dropped")
