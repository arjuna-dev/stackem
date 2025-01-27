#extends RigidBody3D
#
#@export var speed = 10  # Movement speed in meters per second.
#
#var is_dropped = false  # Tracks if the object is dropped.
#
#@onready var raycast = $RayCast3D
#
#func _ready():
	#raycast.target_position = Vector3(0, -1000, 0)
	#raycast.enabled = true  # Enable the raycast.
#
#func _physics_process(delta):
	#if is_dropped:
		## Let physics take over once dropped.
		#return
#
	#var direction = Vector3.ZERO
#
	## Movement control
	#if Input.is_action_pressed("ui_right"):
		#direction.x += 1
	#if Input.is_action_pressed("ui_left"):
		#direction.x -= 1
	#if Input.is_action_pressed("ui_down"):
		#direction.z += 1
	#if Input.is_action_pressed("ui_up"):
		#direction.z -= 1
#
	#if direction != Vector3.ZERO:
		## Normalize the direction for smooth movement and apply velocity incrementally
		#direction = direction.normalized()
		#var target_velocity = direction * speed
		#linear_velocity = Vector3(
			#target_velocity.x,
			#linear_velocity.y,  # Keep vertical velocity unaffected
			#target_velocity.z
		#)
#
	## Drop the object when the drop action is triggered
	#if Input.is_action_just_pressed("drop_object"):
		#drop_object()
#
#func drop_object():
	#is_dropped = true
	## Clear horizontal velocity but retain vertical movement
	#linear_velocity = Vector3(0, linear_velocity.y, 0)
	#angular_velocity = Vector3.ZERO
	## Allow physics simulation to fully take over
	#freeze = false

extends RigidBody3D

@export var speed = 14  # Movement speed in meters per second.
@export var safe_distance = 5.0  # Minimum distance to the next object to prevent downward movement.

var is_dropped = false  # Tracks if the object is dropped.
var initial_scale

@onready var raycast = $RayCast3D
@onready var laser_mesh = $LaserMesh
@onready var collision_shape = $CollisionShape3D

func _ready():
	initial_scale = laser_mesh.scale
	raycast.target_position = Vector3(0, -1000, 0)
	raycast.enabled = true  # Enable the raycast.

func _process(delta):
	if is_dropped:
		set_physics_process(true)
		
	# Update laser visibility and positioning
	if raycast.is_colliding():
		var start_point = global_transform.origin + Vector3(0, -scale.y * 0.5, 0)
		var end_point = raycast.get_collision_point()

		# Force vertical laser by ignoring horizontal displacement
		end_point.x = start_point.x
		end_point.z = start_point.z

		update_laser(start_point, end_point)
		laser_mesh.visible = true
	else:
		laser_mesh.visible = false


	var direction = Vector3.ZERO
	var horizontal_input = 0
	var vertical_input = 0

	if Input.is_action_pressed("move_right"):
		horizontal_input += 1
	if Input.is_action_pressed("move_left"):
		horizontal_input -= 1
	if Input.is_action_pressed("move_down"):
		var distance_to_collision = get_distance_to_next_collision()
		if distance_to_collision > 1.0:
			vertical_input -= 1
	if Input.is_action_pressed("move_up"):
		vertical_input += 1

	# Prevent diagonal movement
	if horizontal_input != 0 and vertical_input != 0:
		vertical_input = 0  # Prioritize horizontal movement.

	direction.x = horizontal_input
	direction.z = vertical_input

	#if direction != Vector3.ZERO:
		#$Pivot.basis = Basis.looking_at(direction.normalized())

	# Apply impulse for movement
	var impulse = direction.normalized() * speed * delta
	apply_impulse(Vector3.ZERO, impulse)

func drop_object():
	is_dropped = true
	print("droped!!!")
	# Clear velocities to ensure proper dropping behavior
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	# Enable full physics simulation by unfreezing the object
	freeze = false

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
	var bottom_point = start_point
	var mid_point = bottom_point + Vector3(0, -distance * 0.5, 0)

	# Position laser at midpoint
	laser_mesh.global_transform.origin = mid_point

	# Reset the scale to the original before applying the new length
	laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)

func _on_drop_button_2_pressed() -> void:
	drop_object()
