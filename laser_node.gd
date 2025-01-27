extends Node3D

@onready var raycast = $RayCast3D
@onready var laser_mesh = $LaserMesh
@onready var object_1 = $object_1

var initial_scale

func _ready():
	# Store the original scale so we can reset to this every time
	initial_scale = laser_mesh.scale
	laser_mesh.visible = false

func _process(_delta):
	raycast.global_transform.origin = object_1.global_transform.origin
	raycast.target_position = object_1.global_transform.origin + Vector3(0, -1000, 0)
	#print("raycast.target_position: ", raycast.target_position)

	if raycast.is_colliding():
		var start_point = object_1.global_transform.origin - Vector3(0, object_1.scale.y, 0)
		var end_point = raycast.get_collision_point()
		#print("end_point: ", end_point)

		# Force vertical laser by ignoring horizontal displacement
		end_point.x = start_point.x
		end_point.z = start_point.z

		update_laser(start_point, end_point)
		laser_mesh.visible = true
	else:
		laser_mesh.visible = false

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
