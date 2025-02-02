extends RigidBody3D


@export var speed = 14  # Movement speed in meters per second.
@export var gravity = 9.8  # Gravity force in meters/second².
@export var safe_distance = 5.0  # Minimum distance to the next object to prevent downward movement.
@export var camera : Camera3D  # Exported camera reference to get the rotation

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

#@onready var raycast = $RayCast3D
#@onready var laser_mesh = $LaserMesh
@onready var collision_shape = $CollisionShape3D

func _ready():
	#initial_scale = laser_mesh.scale
	#raycast.set_debug_shape_custom_color(Color(0.0, 0.0, 1, 1.0))
	#raycast.target_position = Vector3(0, -1000, 0)
	#print(raycast.get_debug_shape_custom_color())
	#raycast.enabled = true  # Enable the raycast.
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
	var camera_basis = camera.global_transform.basis
	var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized() 
	var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()
	if Input.is_action_pressed("rotate_object_left"):
		rotate(Vector3.UP, -rotation_speed)
	if Input.is_action_pressed("rotate_object_right"):
		rotate(Vector3.UP, rotation_speed)
	if Input.is_action_pressed("rotate_object_up"):
		rotate(right, -rotation_speed)
	if Input.is_action_pressed("rotate_object_down"):
		rotate(right, rotation_speed)
	if Input.is_action_pressed("rotate_object_roll_left"):
		rotate(forward, rotation_speed)
	if Input.is_action_pressed("rotate_object_roll_right"):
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

func adjust_input_for_camera_rotation(input_vector: Vector3) -> Vector3:
	var camera_basis = camera.global_transform.basis
	var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized()    # Flattened Right
	var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()  # Flattened Forward
	var horizontal_movement = right * input_vector.x
	var depth_movement = forward * input_vector.z  # Negate forward to match Godot's -Z forward direction
	var vertical_movement = Vector3(0, input_vector.y, 0)
	var final_direction = horizontal_movement + depth_movement + vertical_movement
	return final_direction

#func _process(_delta):
#
	#if raycast.is_colliding():
		#var start_point = global_transform.origin + Vector3(0, -scale.y * 0.5, 0)
		#var end_point = raycast.get_collision_point()
		##print("end_point: ", end_point)
#
		#end_point.x = start_point.x
		#end_point.z = start_point.z
#
		#update_laser(start_point, end_point)
		#laser_mesh.visible = true
	#else:
		#laser_mesh.visible = false

func _on_drop_button_pressed():
	print("_on_drop_button_pressed() called on obj_0")
	is_dropped = true
	# Ensure velocity is reset so it falls properly.
	linear_velocity = Vector3.ZERO

#func get_distance_to_next_collision() -> float:
	#if raycast.is_colliding():
		#var collision_point = raycast.get_collision_point()
		#var ray_origin = raycast.global_transform.origin
		#return ray_origin.distance_to(collision_point)
	#else:
		#return -1  # Return -1 if no collision is detected.

#func update_laser(start_point: Vector3, end_point: Vector3):
	#var direction = end_point - start_point
	#var distance = direction.length()
	#var bottom_point = start_point
	#var mid_point = bottom_point + Vector3(0, -distance * 0.5, 0)
#
	## Position laser at midpoint
	#laser_mesh.global_transform.origin = mid_point
#
	#laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)
