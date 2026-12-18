extends Node3D

@export var raycast: RayCast3D

var immediate_mesh = ImmediateMesh.new()
var mesh_instance = MeshInstance3D.new()

func _ready():
	if not is_instance_valid(raycast):
		raycast = get_node_or_null("RayCast3D") as RayCast3D
	mesh_instance.mesh = immediate_mesh
	add_child(mesh_instance)
	mesh_instance.visible = false  # Hide initially

func _process(_delta):
	if is_instance_valid(raycast) and raycast.enabled and raycast.is_colliding():
		var start_point = raycast.global_position
		var end_point = raycast.get_collision_point()
		draw_laser(start_point, end_point)
		mesh_instance.visible = true
	else:
		mesh_instance.visible = false

func draw_laser(start_point: Vector3, end_point: Vector3):
	immediate_mesh.clear_surfaces()
	immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	immediate_mesh.surface_add_vertex(mesh_instance.to_local(start_point))
	immediate_mesh.surface_add_vertex(mesh_instance.to_local(end_point))
	immediate_mesh.surface_end()
