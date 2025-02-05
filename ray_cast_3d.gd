extends RayCast3D

@export var tracked_object: Node3D  # Reference to obj_0
@onready var laser_mesh = $LaserMesh
var initial_scale

func _ready():
	# Ensure the ray always points straight down
	target_position = Vector3(0, -1000, 0)
	enabled = true
	initial_scale = laser_mesh.scale

func _process(_delta):
	if tracked_object:
		# Follow the tracked object's position
		global_position = tracked_object.global_position
		
		# Reset rotation to ensure the RayCast always points straight down
		global_rotation = Vector3.ZERO  # This keeps the ray from tilting with the object

	if is_colliding():
		var start_point = global_position
		var end_point = get_collision_point()

		# Ensure the laser is strictly vertical
		end_point.x = start_point.x
		end_point.z = start_point.z

		update_laser(start_point, end_point)
		laser_mesh.visible = true
	else:
		laser_mesh.visible = false

func update_laser(start_point: Vector3, end_point: Vector3):
	var distance = start_point.y - end_point.y

	# Position the laser at the midpoint between start and end points
	var mid_point = start_point - Vector3(0, distance * 0.5, 0)
	laser_mesh.global_transform.origin = mid_point

	# Scale the laser vertically according to the distance
	laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)

	# Keep the laser strictly vertical
	laser_mesh.global_rotation = Vector3.ZERO
