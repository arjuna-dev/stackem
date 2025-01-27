extends Node3D

 

var immediate_mesh = ImmediateMesh.new()
var mesh_instance = MeshInstance3D.new()

func _ready():
	mesh_instance.mesh = immediate_mesh
	add_child(mesh_instance)
	mesh_instance.visible = false  # Hide initially

func _process(delta):
	if raycast.is_colliding():
		var start_point = raycast.global_transform.origin
		var end_point = raycast.get_collision_point()
		draw_laser(start_point, end_point)
		mesh_instance.visible = true
	else:
		mesh_instance.visible = false

func draw_laser(start_point: Vector3, end_point: Vector3):
	immediate_mesh.clear_surfaces()
	immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	immediate_mesh.surface_add_vertex(start_point)
	immediate_mesh.surface_add_vertex(end_point)
	immediate_mesh.surface_end()
