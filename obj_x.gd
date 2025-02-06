extends RigidBody3D

signal dropped

@export var speed = 4  # Movement speed in meters per second.
@export var gravity = 9.8  # Gravity force in meters/second².
@export var safe_distance = 5.0  # Minimum distance to the next object to prevent downward movement.
var camera : Camera3D = null  # Initialize as null

# start-- Joystick
@export var joystick_left : VirtualJoystick
@export var joystick_right : VirtualJoystick
var move_vector := Vector2.ZERO
# Joystick --end

var is_dropped = false  # Tracks if the object is dropped.
var distance_to_collision = null
var target_velocity = Vector3.ZERO
var initial_scale
var previous_position = Vector3.ZERO  # Tracks the object's position from the previous frame.

@onready var collision_shape = $CollisionShape3D
@onready var ray_cast = $RayCast3D

var downloaded_model = null

func set_camera(cam: Camera3D):
	camera = cam

func set_downloaded_model(model: Node) -> void:
	# Remove previous downloaded model if it exists
	if downloaded_model and downloaded_model.is_inside_tree():
		downloaded_model.queue_free()
	downloaded_model = model
	downloaded_model.name = "DownloadedModel"
	add_child(downloaded_model)

func _ready():
	previous_position = global_transform.origin


func _physics_process(delta):
	if is_dropped:
		linear_velocity.y -= gravity * delta
		return

	# Reset position to the previous frame's position unless there's input
	global_transform.origin = previous_position
	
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
		if input_vector != Vector3.ZERO:
			input_vector = adjust_input_for_camera_rotation(input_vector)
			linear_velocity = input_vector * speed
			global_transform.origin += linear_velocity * delta

		if Input.is_action_just_pressed("drop_object"):
			_on_drop_button_pressed()
			
		# For joystick:
		move_vector = Vector2.ZERO
		move_vector = Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		input_vector.x = move_vector.x
		input_vector.z = move_vector.y
		input_vector = adjust_input_for_camera_rotation(input_vector)
		linear_velocity = input_vector * speed
		position += linear_velocity * delta
		
		# Record the position for the next frame
		previous_position = global_transform.origin
	else:
		print("Camera reference is null!")
	#var camera_basis = camera.global_transform.basis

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
	print("_on_drop_button_pressed() called on obj_0")
	is_dropped = true
	linear_velocity = Vector3.ZERO
	ray_cast.visible = false
	emit_signal("dropped")
