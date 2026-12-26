extends RigidBody3D

signal dropped
signal before_drop
signal drop_requested
signal drop_blocked(message: String)
signal first_contact
signal controlled_impulse(other, impulse: Vector3, point: Vector3)
signal ground_contact

const MaterialCatalog = preload("res://physics_material_catalog.gd")
const TowerStyle = preload("res://scripts/tower_style.gd")
var spectrum_blocks := false

@export var speed = 6.0
const FAST_MULTIPLIER = 2.0
const PRECISION_MULTIPLIER = 0.25
@export var safe_distance = 5.0
var camera : Camera3D = null

# start-- Joystick
@export var joystick_left : StackemJoystick
@export var joystick_right : StackemJoystick
var move_vector := Vector2.ZERO
# Joystick --end

var is_dropped = false
@onready var ray_cast = $RayCast3D
@onready var placeholder_collision = $CollisionShape3D

var downloaded_model = null
var mouse_controls := false
var transform_gizmo = null
var multiplayer_authority = false
var input_enabled = true
var multiplayer_piece_index = -1
var asset_loaded = false
var placement_validator = Callable()
var has_contacted = false
var piece_name = "Unknown piece"
var density_kg_m3 = 1040.0
var face_snapping = false
var infinite_piece := false
var solo_experiment := false
var live_infinite := false
var live_foundation := false
var inset_stacking_contacts := false
var rotation_collision_mask := 0xffffffff
var credited := false
var foundation := false
var solid_volume := 0.0
var ball_radius := 0.0
var hull_radius := 1.0
var restore_until := -1
var load_pose: Transform3D
var stackem_physics_material: PhysicsMaterial
var plane_25d_enabled = false
var gameplay_plane_depth = 0.0
var cached_local_collision_bounds = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)

func set_camera(cam: Camera3D):
	camera = cam
	if mouse_controls and not transform_gizmo:
		transform_gizmo = load("res://runtime_transform_gizmo.gd").new()
		transform_gizmo.name = "RuntimeTransformGizmo"
		add_child(transform_gizmo)
		transform_gizmo.setup(self, camera)
		_configure_transform_gizmo()


func set_25d_constraints(enabled: bool, plane_depth := 0.0) -> void:
	plane_25d_enabled = enabled
	gameplay_plane_depth = plane_depth
	axis_lock_linear_z = enabled
	axis_lock_angular_x = enabled
	axis_lock_angular_y = enabled
	axis_lock_angular_z = false
	if enabled:
		var constrained = global_transform
		constrained.origin.z = gameplay_plane_depth
		constrained.basis = _basis_projected_to_25d(constrained.basis)
		global_transform = constrained
		if is_inside_tree():
			sync_manual_transform()
	_configure_transform_gizmo()


func _configure_transform_gizmo() -> void:
	if not transform_gizmo:
		return
	if plane_25d_enabled:
		transform_gizmo.configure_axes([false, false, true])
	else:
		transform_gizmo.configure_axes([true, true, true])

func set_server_drop_authority(enabled: bool) -> void:
	multiplayer_authority = enabled

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	set_physics_process(enabled and not is_dropped)
	if transform_gizmo:
		transform_gizmo.set_selected(enabled and asset_loaded)

func set_placement_validator(validator: Callable) -> void:
	placement_validator = validator

func set_downloaded_model(model: Node) -> void:
	if model == null:
		drop_blocked.emit("This piece could not be created.")
		return
	if downloaded_model and downloaded_model.is_inside_tree():
		remove_child(downloaded_model)
		downloaded_model.queue_free()
	for child in get_children():
		if child is CollisionShape3D and child != placeholder_collision:
			remove_child(child)
			child.queue_free()
	downloaded_model = model
	downloaded_model.name = "DownloadedModel"
	add_child(downloaded_model)
	var collision_count = _install_downloaded_collisions(downloaded_model)
	TowerStyle.finish(downloaded_model, spectrum_blocks)
	placeholder_collision.disabled = collision_count > 0
	asset_loaded = true
	_cache_local_collision_bounds()
	_recalculate_mass()
	if transform_gizmo:
		transform_gizmo.refresh_selection_bounds()
		transform_gizmo.set_selected(input_enabled)


func set_piece_identity(display_name: String) -> void:
	piece_name = display_name


func set_density(material_name: String) -> void:
	density_kg_m3 = MaterialCatalog.density_for(material_name)
	_recalculate_mass()


func apply_physics_settings(
	bounce_value: float,
	friction_value: float,
	rough_value: bool,
	absorbent_value: bool,
	angular_damp_value: float,
	linear_damp_value: float
) -> void:
	if stackem_physics_material == null:
		stackem_physics_material = PhysicsMaterial.new()
		physics_material_override = stackem_physics_material
	stackem_physics_material.bounce = clampf(bounce_value, 0.0, 1.0)
	stackem_physics_material.friction = clampf(friction_value, 0.0, 1.0)
	stackem_physics_material.rough = rough_value
	stackem_physics_material.absorbent = absorbent_value
	angular_damp = maxf(0.0, angular_damp_value)
	linear_damp = maxf(0.0, linear_damp_value)


func set_face_snapping(enabled: bool) -> void:
	face_snapping = enabled


func _estimate_collision_volume() -> float:
	var volume = 0.0
	for child in get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		var debug_mesh = child.shape.get_debug_mesh()
		if debug_mesh == null:
			continue
		var shape_volume = _mesh_volume(debug_mesh, child.transform)
		if shape_volume <= 0.0:
			var bounds = debug_mesh.get_aabb()
			var scaled_size = bounds.size * child.transform.basis.get_scale().abs()
			shape_volume = scaled_size.x * scaled_size.y * scaled_size.z
		volume += shape_volume
	return maxf(volume, 0.001)


func _mesh_volume(mesh: ArrayMesh, mesh_pose: Transform3D) -> float:
	var signed_volume = 0.0
	for surface_index in mesh.get_surface_count():
		var arrays = mesh.surface_get_arrays(surface_index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index_data = arrays[Mesh.ARRAY_INDEX]
		if index_data == null:
			for index in range(0, vertices.size() - 2, 3):
				var a = mesh_pose * vertices[index]
				var b = mesh_pose * vertices[index + 1]
				var c = mesh_pose * vertices[index + 2]
				signed_volume += a.dot(b.cross(c)) / 6.0
		else:
			var indices: PackedInt32Array = index_data
			for index in range(0, indices.size() - 2, 3):
				var a = mesh_pose * vertices[indices[index]]
				var b = mesh_pose * vertices[indices[index + 1]]
				var c = mesh_pose * vertices[indices[index + 2]]
				signed_volume += a.dot(b.cross(c)) / 6.0
	return absf(signed_volume)


func _recalculate_mass() -> void:
	var volume = solid_volume if infinite_piece and solid_volume > 0 else _estimate_collision_volume()
	mass = maxf(volume * density_kg_m3, 0.05)
	if downloaded_model and downloaded_model.has_meta("recipe"):
		# Retain volume ordering while limiting extreme solver mass ratios.
		mass = clampf(4000.0*pow(mass/4000.0,0.65),200.0,40000.0)
	elif infinite_piece and not solo_experiment:
		# Preserve relative weight but soften extreme ratios on thin supports.
		mass = 4000.0 * pow(mass / 4000.0, 0.75)


# Integrate uniform solids from the closed triangles of each convex part.
# The debug wireframe used by the general mass estimate has no solid faces.
func _measure_solid(parts: Array[MeshInstance3D]) -> void:
	var moment := Vector3.ZERO
	solid_volume = 0.0
	for part in parts:
		var faces := part.mesh.get_faces()
		if faces.is_empty():
			continue
		var part_pose := global_transform.affine_inverse() * part.global_transform
		var inside := Vector3.ZERO
		for vertex in faces:
			inside += vertex
		inside = part_pose * (inside / faces.size())
		for i in range(0, faces.size(), 3):
			var a := part_pose * faces[i]
			var b := part_pose * faces[i+1]
			var c := part_pose * faces[i+2]
			var volume := absf((a-inside).dot((b-inside).cross(c-inside))) / 6.0
			moment += (inside + a + b + c) * (volume * 0.25)
			solid_volume += volume
	if solid_volume > 0:
		center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = moment / solid_volume


func _install_downloaded_collisions(root: Node) -> int:
	var collision_meshes: Array[MeshInstance3D] = []
	_find_collision_meshes(root, collision_meshes)
	ball_radius = 0.0
	if infinite_piece:
		_measure_solid(collision_meshes)

	for mesh_instance in collision_meshes:
		if mesh_instance.mesh == null:
			push_warning("Skipping empty collision mesh: %s" % mesh_instance.name)
			continue
		var collision_shape = CollisionShape3D.new()
		collision_shape.name = mesh_instance.name.trim_suffix("-convcolonly")
		if root.has_meta("recipe") and root.get_meta("recipe").shape == "Sphere":
			var ball := SphereShape3D.new()
			ball.radius = root.get_meta("recipe").scale.x
			ball_radius = ball.radius
			collision_shape.shape = ball
			solid_volume = (4.0/3.0)*PI*pow(ball.radius,3)
			center_of_mass = Vector3.ZERO
		else:
			collision_shape.shape = mesh_instance.mesh.create_convex_shape()
		if root.has_meta("recipe"):
			collision_shape.shape.margin = 0.001
		collision_shape.transform = global_transform.affine_inverse() * mesh_instance.global_transform
		add_child(collision_shape)
		if infinite_piece and collision_shape.shape is ConvexPolygonShape3D:
			if live_infinite:
				_add_round_contacts(collision_shape)
			if not live_foundation:
				_add_face_contacts(collision_shape)
		mesh_instance.visible = false
		mesh_instance.queue_free()

	var installed_count = 0
	for child in get_children():
		if child is CollisionShape3D and child != placeholder_collision:
			installed_count += 1
	return installed_count


# Use a few flush supports on solid, circular caps. Sampling every rim
# vertex can cause drift under load. Leave curved sides and ring holes alone.
func _add_round_contacts(hull: CollisionShape3D) -> void:
	var vertices: PackedVector3Array = hull.shape.points
	if vertices.size() < 14:
		return
	var lower := INF
	var upper := -INF
	for v in vertices:
		lower = minf(lower, v.y)
		upper = maxf(upper, v.y)
	for side in [-1, 1]:
		var high: float = upper if side > 0 else -lower
		var rim := PackedVector3Array()
		var center := Vector3.ZERO
		for v in vertices:
			if high - v.y * side < 0.0001:
				rim.append(v)
				center += v
		if rim.size() <= 12:
			continue
		center /= rim.size()
		var radius := rim[0].distance_to(center)
		var circular := true
		for v in rim:
			if absf(v.distance_to(center) - radius) > radius * 0.01:
				circular = false
				break
		if not circular or radius < 0.001 or upper - lower < 0.001:
			continue
		var pad := SphereShape3D.new()
		pad.radius = minf(0.02, minf(radius * 0.1, (upper - lower) * 0.25))
		center.y -= side * pad.radius
		for i in 4:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 4) * radius * 0.86
			_add_contact(hull, pad, center + offset)


# Sample just inside the perimeter of the two broad stacking faces.
# A single hull can alternate contacts between opposite edges each tick.
func _add_face_contacts(hull: CollisionShape3D) -> void:
	var axis := preload("res://scripts/infinite_faces.gd").preferred_axis(self)
	var pad := SphereShape3D.new()
	pad.radius = 0.004
	for sign_y in [-1, 1]:
		var normal: Vector3 = hull.transform.basis.inverse() * axis * sign_y
		var high := -INF
		for v in hull.shape.points:
			high = maxf(high, v.dot(normal))
		var points := PackedVector3Array()
		var center := Vector3.ZERO
		for v in hull.shape.points:
			if high - v.dot(normal) < 0.002:
				points.append(v)
				center += v
		# Dense rims (the cylinder alone adds 40 tiny shapes) over-sample
		# coplanar contacts and drift under load. Keep the full solid hull.
		if live_infinite and points.size() > 12:
			continue
		if points.size() < 3:
			continue
		center /= points.size()
		for v in points:
			var inset := v.lerp(center, 0.14)
			# Keep inset contact samples inside the modeled face.
			var depth := normal * pad.radius if inset_stacking_contacts else Vector3.ZERO
			_add_contact(hull, pad, inset - depth)
			# The ends of the long beam often both overhang its support.
			if piece_name == "Beam" and not downloaded_model.has_meta("recipe"):
				_add_contact(hull, pad, Vector3(inset.x * 0.35, inset.y, inset.z) - depth)


func _add_contact(hull: CollisionShape3D, pad: SphereShape3D, at: Vector3) -> void:
	var point := CollisionShape3D.new()
	point.shape = pad
	point.transform = hull.transform.translated_local(at)
	add_child(point)


func _find_collision_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.name.to_lower().ends_with("-convcolonly"):
		result.append(node)
	for child in node.get_children():
		_find_collision_meshes(child, result)

func bottom_offset(orientation: Basis) -> float:
	if ball_radius > 0:
		return -ball_radius
	var low := INF
	for part in get_children():
		if part is CollisionShape3D and not part.disabled and part.shape is ConvexPolygonShape3D:
			for point in part.shape.points:
				low = minf(low, (orientation * (part.transform * point)).y)
	if not is_finite(low):
		# Some collision shapes have no convex point list.
		for i in 8:
			low = minf(low, (orientation * cached_local_collision_bounds.get_endpoint(i)).y)
	return low


func get_world_top_y() -> float:
	# Rotated polyhedra often have empty space at the corners of their AABB.
	if infinite_piece:
		if ball_radius > 0:
			return global_position.y+ball_radius
		var high := -INF
		for part in get_children():
			if part is CollisionShape3D and not part.disabled and part.shape is ConvexPolygonShape3D:
				var part_pose: Transform3D = part.global_transform
				for point in part.shape.points:
					high = maxf(high, (part_pose * point).y)
		if is_finite(high):
			return high
	return get_world_bounds(global_transform).end.y


func get_world_bounds(body_transform: Transform3D) -> AABB:
	var first_point = body_transform * cached_local_collision_bounds.get_endpoint(0)
	var bounds = AABB(first_point, Vector3.ZERO)
	for endpoint_index in range(1, 8):
		bounds = bounds.expand(
			body_transform * cached_local_collision_bounds.get_endpoint(endpoint_index)
		)
	return bounds


func _cache_local_collision_bounds() -> void:
	var has_bounds = false
	var local_bounds = AABB()
	for child in get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		var debug_mesh = child.shape.get_debug_mesh()
		if debug_mesh == null:
			continue
		var shape_bounds = debug_mesh.get_aabb()
		for endpoint_index in range(8):
			var local_point = child.transform * shape_bounds.get_endpoint(endpoint_index)
			if not has_bounds:
				local_bounds = AABB(local_point, Vector3.ZERO)
				has_bounds = true
			else:
				local_bounds = local_bounds.expand(local_point)
	if has_bounds:
		cached_local_collision_bounds = local_bounds
		hull_radius = 0.0
		for i in 8:
			hull_radius = maxf(hull_radius, local_bounds.get_endpoint(i).length())

func _ready():
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)
	apply_physics_settings(0.0, 0.9, true, false, 0.05, 0.05)
	_cache_local_collision_bounds()


func sync_manual_transform() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(
		get_rid(),
		PhysicsServer3D.BODY_STATE_TRANSFORM,
		global_transform
	)
	reset_physics_interpolation()


func apply_manual_transform(new_transform: Transform3D) -> void:
	if plane_25d_enabled:
		new_transform.origin.z = gameplay_plane_depth
		new_transform.basis = _basis_projected_to_25d(new_transform.basis)
	if placement_validator.is_valid():
		new_transform = placement_validator.call(self, new_transform)
	if plane_25d_enabled:
		new_transform.origin.z = gameplay_plane_depth
		new_transform.basis = _basis_projected_to_25d(new_transform.basis)
	if solo_experiment and not is_dropped:
		global_transform = _sweep_held(new_transform)
		# Let the engine see kinematic motion and wake bodies struck by it.
	else:
		global_transform = new_transform
		sync_manual_transform()


func _sweep_held(target: Transform3D, push := true) -> Transform3D:
	var pose := global_transform
	var travel := (target.origin - pose.origin).limit_length(0.4)
	var hit := KinematicCollision3D.new()
	if travel.length_squared() > 0.000001:
		if test_move(pose, travel, hit, 0.001):
			if push:
				_push_contact(hit.get_collider(), hit.get_normal(), hit.get_position(), travel)
			var moved := pose.translated(travel * clampf(hit.get_travel().dot(travel) / travel.length_squared(), 0.0, 1.0))
			if not live_infinite or _rotation_contact(moved).is_empty():
				pose = moved
		else:
			var moved := pose.translated(travel)
			# The sweep can miss an overlap with a compound body. Test the
			# destination using the actual collision shapes as well.
			if not live_infinite or _rotation_contact(moved).is_empty():
				pose = moved
	var from := pose.basis.get_rotation_quaternion()
	var to := target.basis.get_rotation_quaternion()
	var angle := from.angle_to(to)
	if angle < 0.0001:
		return pose
	# Sample the short arc, using the actual convex pieces rather than a box.
	var steps := ceili(minf(angle, 0.10) / 0.0125)
	for step in range(1, steps + 1):
		var turned := pose
		turned.basis = Basis(from.slerp(to, minf(angle, 0.10) * step / (steps * angle)))
		var contact := _rotation_contact(turned)
		if not contact.is_empty():
			var axis := (turned.basis * pose.basis.inverse()).get_rotation_quaternion().get_axis()
			var arm: Vector3 = contact.point - pose.origin
			if push:
				_push_contact(instance_from_id(contact.collider_id), contact.normal, contact.point, axis.cross(arm) * 0.0125)
			break
		pose = turned
	return pose


func _rotation_contact(pose: Transform3D) -> Dictionary:
	for part in get_children():
		if part is CollisionShape3D and not part.disabled and (part.shape is ConvexPolygonShape3D or part.shape is SphereShape3D):
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = part.shape
			query.collision_mask = rotation_collision_mask
			query.transform = pose * part.transform
			query.exclude = [get_rid()]
			var contact := get_world_3d().direct_space_state.get_rest_info(query)
			if not contact.is_empty():
				return contact
	return {}


func _push_contact(other, normal: Vector3, point: Vector3, travel: Vector3) -> void:
	if not other is RigidBody3D or other.freeze or not other.get("is_dropped"):
		return
	# The player supplies motion, but the impact is limited by the incoming
	# speed and the two masses. Apply at the contact to allow tipping.
	var approach := clampf(-travel.dot(normal) * Engine.physics_ticks_per_second, 0.0, speed)
	if approach > 0:
		var reduced_mass: float = mass * other.mass / (mass + other.mass)
		var impulse := -normal * reduced_mass * approach
		other.apply_impulse(impulse, point - other.global_position)
		controlled_impulse.emit(other, impulse, point)


func _basis_projected_to_25d(source_basis: Basis) -> Basis:
	var z_rotation = source_basis.get_euler().z
	return Basis(Vector3.BACK, z_rotation).orthonormalized()


func precision_active() -> bool:
	return (
		input_enabled and not is_dropped and not get_tree().paused
		and DisplayServer.window_is_focused() and Input.is_action_pressed("turtle_time")
	)


func movement_multiplier(precision: bool, boost: bool) -> float:
	if precision:
		return PRECISION_MULTIPLIER
	return FAST_MULTIPLIER if boost else 1.0


func _physics_process(delta):
	if is_dropped or not input_enabled or get_viewport().get_meta("menu_blocks_piece_input", false):
		return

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

	var multiplier := movement_multiplier(precision_active(), Input.is_action_pressed("caffeinated_mode"))
	var rotation_speed = deg_to_rad(90) * delta * multiplier
	var transform_changed = false
	var candidate_basis := global_basis
	if camera:
		var camera_basis = camera.global_transform.basis
		var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized() 
		var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()
		if plane_25d_enabled:
			if Input.is_action_pressed("rotate_object_left") or Input.is_action_pressed("rotate_object_roll_left"):
				if solo_experiment:
					candidate_basis = Basis(Vector3.BACK, rotation_speed) * candidate_basis
				else:
					rotate(Vector3.BACK, rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_right") or Input.is_action_pressed("rotate_object_roll_right"):
				if solo_experiment:
					candidate_basis = Basis(Vector3.BACK, -rotation_speed) * candidate_basis
				else:
					rotate(Vector3.BACK, -rotation_speed)
				transform_changed = true
		else:
			if Input.is_action_pressed("rotate_object_left"):
				if solo_experiment:
					candidate_basis = Basis(Vector3.UP, -rotation_speed) * candidate_basis
				else:
					rotate(Vector3.UP, -rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_right"):
				if solo_experiment:
					candidate_basis = Basis(Vector3.UP, rotation_speed) * candidate_basis
				else:
					rotate(Vector3.UP, rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_up") and not Input.is_key_pressed(KEY_SHIFT):
				if solo_experiment:
					candidate_basis = Basis(right, -rotation_speed) * candidate_basis
				else:
					rotate(right, -rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_down") and not Input.is_key_pressed(KEY_SHIFT):
				if solo_experiment:
					candidate_basis = Basis(right, rotation_speed) * candidate_basis
				else:
					rotate(right, rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_roll_left") and not Input.is_key_pressed(KEY_SHIFT):
				if solo_experiment:
					candidate_basis = Basis(forward, rotation_speed) * candidate_basis
				else:
					rotate(forward, rotation_speed)
				transform_changed = true
			if Input.is_action_pressed("rotate_object_roll_right") and not Input.is_key_pressed(KEY_SHIFT):
				if solo_experiment:
					candidate_basis = Basis(forward, -rotation_speed) * candidate_basis
				else:
					rotate(forward, -rotation_speed)
				transform_changed = true
		if Input.is_action_just_pressed("drop_object"):
			# Simultaneous rotation and release bypass the normal movement pass.
			if solo_experiment and transform_changed:
				apply_manual_transform(Transform3D(candidate_basis, global_position))
			_on_drop_button_pressed()
			if is_dropped or not input_enabled:
				return
			
		move_vector = Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		input_vector.x += move_vector.x
		input_vector.z += move_vector.y
		if plane_25d_enabled:
			input_vector = Vector3(input_vector.x, input_vector.y, 0.0)
		else:
			input_vector = adjust_input_for_camera_rotation(input_vector)
		if input_vector.length_squared() > 0.0001:
			transform_changed = true
		if transform_changed:
			var next_transform = global_transform
			if solo_experiment:
				next_transform.basis = candidate_basis
			next_transform.origin += input_vector * speed * delta * multiplier
			apply_manual_transform(next_transform)

func adjust_input_for_camera_rotation(input_vector: Vector3) -> Vector3:
	var camera_basis = camera.global_transform.basis
	var right = Vector3(camera_basis.x.x, 0, camera_basis.x.z).normalized()    # Flattened Right
	var forward = Vector3(camera_basis.z.x, 0, camera_basis.z.z).normalized()  # Flattened Forward
	var horizontal_movement = right * input_vector.x
	var depth_movement = forward * input_vector.z  # Negate forward to match Godot's -Z forward direction
	var vertical_movement = Vector3(0, input_vector.y, 0)
	var final_direction = horizontal_movement + depth_movement + vertical_movement
	return final_direction

func _on_drop_button_pressed():
	if is_dropped or not input_enabled:
		return
	if not asset_loaded:
		drop_blocked.emit("The next piece is still loading.")
		return
	if live_infinite:
		var hit := KinematicCollision3D.new()
		if test_move(global_transform, Vector3.ZERO, hit, 0.001, true) and hit.get_depth() > 0.025:
			var blocker: Object = hit.get_collider()
			print("[Stack'em] Drop blocked by overlapping collision ", piece_name, " depth=", hit.get_depth(), " position=", global_position,
				" blocker=", blocker, " blocker_position=", blocker.global_position if blocker is Node3D else null)
			drop_blocked.emit("Piece overlaps another surface. Raise it or move it clear.")
			return
	if multiplayer_authority:
		emit_signal("drop_requested")
		return
	commit_drop()

func commit_drop():
	if is_dropped:
		return
	before_drop.emit()
	is_dropped = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	ray_cast.visible = false
	if solo_experiment:
		ray_cast.enabled = false
	ray_cast.set_process(false)
	if transform_gizmo:
		transform_gizmo.set_selected(false)
	if face_snapping:
		_snap_rotation_to_faces()
	if plane_25d_enabled:
		set_25d_constraints(true, gameplay_plane_depth)
	set_physics_process(false)
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = false
	emit_signal("dropped")


func _snap_rotation_to_faces() -> void:
	var degrees = rotation_degrees
	degrees.x = roundf(degrees.x / 90.0) * 90.0
	degrees.y = roundf(degrees.y / 90.0) * 90.0
	degrees.z = roundf(degrees.z / 90.0) * 90.0
	rotation_degrees = degrees
	sync_manual_transform()


func _on_body_entered(body: Node) -> void:
	if not is_dropped:
		return
	if body.is_in_group("stackem_ground"):
		ground_contact.emit()
	if has_contacted:
		return
	has_contacted = true
	first_contact.emit()

# A new physics world can wake a sleeping island while creating contacts.
# Initialize its saved rest state once. A real drop cancels this immediately.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if Engine.get_physics_frames() <= restore_until:
		restore_until = -1
		state.transform = load_pose
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		state.sleeping = true
