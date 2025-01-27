extends CharacterBody3D

@export var speed = 14  # Movement speed in meters per second.
@export var gravity = 9.8  # Gravity force in meters/second².
@export var safe_distance = 5.0  # Minimum distance to the next object to prevent downward movement.

var is_dropped = false  # Tracks if the object is dropped.
var distance_to_collision = null
var target_velocity = Vector3.ZERO
var initial_scale

@onready var raycast = $RayCast3D
@onready var laser_mesh = $LaserMesh
@onready var collision_shape = $CollisionShape3D

func _ready():
	initial_scale = laser_mesh.scale
	#raycast.set_debug_shape_custom_color(Color(0.0, 0.0, 1, 1.0))
	raycast.target_position = Vector3(0, -1000, 0)
	print(raycast.get_debug_shape_custom_color())
	raycast.enabled = true  # Enable the raycast.


func _physics_process(delta):
	if is_dropped:
		# Apply gravity to make the object fall.
		velocity.y -= gravity * delta
		move_and_slide()
		return

	var direction = Vector3.ZERO
	var horizontal_input = 0
	var vertical_input = 0

	if Input.is_action_pressed("move_right"):
		horizontal_input += 1
	if Input.is_action_pressed("move_left"):
		horizontal_input -= 1
	if Input.is_action_pressed("move_down"):
		distance_to_collision = get_distance_to_next_collision()
		print(distance_to_collision)
		if (distance_to_collision>1.0):
			vertical_input -= 1
	if Input.is_action_pressed("move_up"):
		vertical_input += 1

	# Prevent diagonal movement.
	if horizontal_input != 0 and vertical_input != 0:
		vertical_input = 0  # Prioritize horizontal movement.

	direction.x = horizontal_input
	direction.y = vertical_input

	if direction != Vector3.ZERO:
		$Pivot.basis = Basis.looking_at(direction.normalized())

	# Ground Velocity.
	target_velocity.x = direction.x * speed
	target_velocity.y = direction.y * speed

	# Moving the Character.
	velocity = target_velocity
	move_and_slide()


func _process(_delta):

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
		
func drop_object():
	is_dropped = true
	# Ensure velocity is reset so it falls properly.
	velocity = Vector3.ZERO

func get_distance_to_next_collision() -> float:
	if raycast.is_colliding():
		var collision_point = raycast.get_collision_point()
		var ray_origin = raycast.global_transform.origin
		return ray_origin.distance_to(collision_point)
	else:
		return -1  # Return -1 if no collision is detected.

func update_laser(start_point: Vector3, end_point: Vector3):
	var direction = end_point - start_point
	var distance = direction.length()
	#var mid_point = start_point + direction * 0.5
	#var mid_point = start_point - Vector3(0, distance * 0.5, 0)
	var bottom_point = start_point
	var mid_point = bottom_point + Vector3(0, -distance * 0.5, 0)

	# Position laser at midpoint
	laser_mesh.global_transform.origin = mid_point

	#laser_mesh.scale = Vector3(laser_mesh.scale.x, distance * 0.5, laser_mesh.scale.z)
	# Reset the scale to the original before applying the new length
	laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)
