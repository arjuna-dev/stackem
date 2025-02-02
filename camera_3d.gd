extends Camera3D

@export var target_node_path : NodePath  # Assign 'PivotPoint' in the Inspector
@export var distance_from_target = 20.0  # Distance from the pivot
@export var rotation_speed = 180.0       # Degrees per second for smooth rotation
@export var height_offset = 10.0         # Height above the pivot

var target  # The pivot point (Marker3D) the camera will orbit around
var current_angle = 0  # Current angle in degrees
var target_angle = 0   # Target angle for smooth rotation

var is_rotating = false  # Flag to control whether rotation is active

func _ready():
	target = get_node(target_node_path)

func _input(event):
	if !is_rotating:
		if event.is_action_pressed("rotate_camera_right"):
			target_angle += 90
			is_rotating = true  # Start rotating towards the new angle
		elif event.is_action_pressed("rotate_camera_left"):
			target_angle -= 90
			is_rotating = true  # Start rotating towards the new angle

func _process(delta):
	if is_rotating:
		# Smoothly interpolate current angle towards target angle
		var _angle_difference = wrapf(target_angle - current_angle, -180, 180)
		var angle_step = rotation_speed * delta

		# Check if the step is enough to complete rotation
		if abs(_angle_difference) <= angle_step:
			current_angle = target_angle  # Snap to target if close enough
			is_rotating = false           # Stop rotation
		else:
			# Move towards the target angle smoothly
			current_angle += angle_step * sign(_angle_difference)

	# Convert degrees to radians for movement calculation
	var radians = deg_to_rad(current_angle)

	# Calculate new position based on rotation around the pivot
	var offset = Vector3(
		distance_from_target * sin(radians),  # X-axis movement
		height_offset,                        # Keep the camera elevated
		distance_from_target * cos(radians)   # Z-axis movement
	)

	# Set the new position relative to the pivot point
	global_transform.origin = target.global_transform.origin + offset

	# Ensure the camera always faces the pivot
	look_at(target.global_transform.origin, Vector3.UP)
