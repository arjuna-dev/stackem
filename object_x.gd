extends Node3D


@onready var character_body = $CharacterBody3D
@onready var rigid_body = $RigidBody3D
@onready var pivot = $Pivot  # Shared pivot for player mesh
@onready var player_mesh = $Pivot/player
@onready var raycast = $RayCast3D
@onready var laser_mesh = $LaserMesh

# State tracking
var is_character_mode = true
var is_dropped = false  # Tracks if the object is dropped.
#var target_velocity = Vector3.ZERO
var initial_scale

# Movement parameters
@export var speed = 14

func _ready():
	initial_scale = laser_mesh.scale
	# Freeze the rigid body initially
	rigid_body.freeze = true
	rigid_body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	raycast.target_position = Vector3(0, -1000, 0)

func _process(_delta):
	if is_dropped:
		# Synchronize Pivot with RigidBody3D
		pivot.global_transform = rigid_body.global_transform
		return  # No input control during rigid mode
	
	if is_character_mode:
		handle_character_movement(_delta)
		
	if raycast.is_colliding():
		var start_point = global_transform.origin + Vector3(0, -scale.y * 0.5, 0)
		var end_point = raycast.get_collision_point()
		#print("end_point: ", end_point)

		# Force vertical laser by ignoring horizontal displacement
		end_point.x = start_point.x
		end_point.z = start_point.z

		update_laser(start_point, end_point)
		laser_mesh.visible = true
	else:
		laser_mesh.visible = false

func handle_character_movement(delta):
	var direction = Vector3.ZERO
	var horizontal_input = 0
	var vertical_input = 0

	# Capture movement inputs
	if Input.is_action_pressed("move_right"):
		horizontal_input += 1
	if Input.is_action_pressed("move_left"):
		horizontal_input -= 1
	if Input.is_action_pressed("move_down"):
		vertical_input -= 1
	if Input.is_action_pressed("move_up"):
		vertical_input += 1

	# Prevent diagonal movement
	if horizontal_input != 0 and vertical_input != 0:
		vertical_input = 0  # Prioritize horizontal movement.

	direction.x = horizontal_input
	direction.y = vertical_input

	if direction != Vector3.ZERO:
		# Normalize direction for consistent speed
		direction = direction.normalized()

		# Rotate the Pivot to face the direction
		pivot.basis = Basis.looking_at(direction)

		# Move the parent Node3D (ObjectX)
		var move_amount = direction * speed * delta
		var current_transform = transform
		current_transform.origin += move_amount
		transform = current_transform


func drop_object():
	# Switch to rigid body behavior
	is_character_mode = false
	is_dropped = true

	# Sync RigidBody3D with ObjectX's current transform
	rigid_body.global_transform = transform

	# Enable rigid body physics
	rigid_body.freeze = false
	rigid_body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC  # Unfreeze to allow movement

	# Disable CharacterBody3D
	character_body.queue_free()  # Free or disable it if no longer needed

func update_laser(start_point: Vector3, end_point: Vector3):
	var direction = end_point - start_point
	var distance = direction.length()
	var bottom_point = start_point
	var mid_point = bottom_point + Vector3(0, -distance * 0.5, 0)

	# Position laser at midpoint
	laser_mesh.global_transform.origin = mid_point

	# Reset the scale to the original before applying the new length
	laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)

func get_distance_to_next_collision() -> float:
	if raycast.is_colliding():
		var collision_point = raycast.get_collision_point()
		var ray_origin = raycast.global_transform.origin
		return ray_origin.distance_to(collision_point)
	else:
		return -1 

func _on_drop_button_2_pressed() -> void:
	drop_object()
