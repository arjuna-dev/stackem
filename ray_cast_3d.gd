extends RayCast3D

@export var tracked_object: Node3D
@onready var laser_mesh = $LaserMesh
var initial_scale

func _ready():
	target_position = Vector3(0, -1000, 0)
	enabled = true
	initial_scale = laser_mesh.scale

func _process(_delta):
	if tracked_object:
		global_position = tracked_object.global_position
		
		global_rotation = Vector3.ZERO

	if is_colliding():
		var start_point = global_position
		var end_point = get_collision_point()
		end_point.x = start_point.x
		end_point.z = start_point.z

		update_laser(start_point, end_point)
		laser_mesh.visible = true
	else:
		laser_mesh.visible = false

func update_laser(start_point: Vector3, end_point: Vector3):
	var distance = start_point.y - end_point.y
	var mid_point = start_point - Vector3(0, distance * 0.5, 0)
	laser_mesh.global_transform.origin = mid_point
	laser_mesh.scale = Vector3(initial_scale.x, distance * 0.5, initial_scale.z)
	laser_mesh.global_rotation = Vector3.ZERO
