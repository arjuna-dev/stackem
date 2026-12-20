extends RefCounted

# Never replay rigid bodies. Keep mesh resources and a rolling history of
# transforms in absolute tower coordinates, even across a V1 origin shift.
const FPS := 24
const HISTORY := 6.0
const TAIL := 1.6
var board
var tracks := {}
var clock := 0.0
var next_sample := 0.0
var trigger := -1.0
var start := 0.0
var rise := 0.0
var duration := 0.0
var bounds := AABB()
var full := AABB()
var camera: Camera3D
var viewport: SubViewport
var actors := {}


func attach(game) -> void:
	board = game
	tracks.clear()
	clock = 0
	next_sample = 0
	trigger = -1


func tick(delta: float) -> void:
	if not is_instance_valid(board) or trigger >= 0 and clock >= trigger + TAIL:
		return
	if board.competitive:
		return
	clock += delta
	if clock < next_sample:
		return
	next_sample = clock + 1.0 / FPS - 0.00001
	sample()


func sample() -> void:
	if not is_instance_valid(board):
		return
	for i in board.stackable_objects.size():
		var piece = board.stackable_objects[i]
		if not is_instance_valid(piece) or not piece.is_dropped or not piece.asset_loaded:
			continue
		var id = board.run.archived.size()+i if board.run.variant else piece.get_instance_id()
		if not tracks.has(id):
			var visuals := []
			for mesh in piece.downloaded_model.find_children("*", "MeshInstance3D", true, false):
				if mesh.visible and mesh.mesh and not mesh.name.ends_with("-convcolonly"):
					visuals.append([mesh.mesh, mesh.material_override, piece.global_transform.affine_inverse() * mesh.global_transform])
			if visuals.is_empty():
				continue
			tracks[id] = {"visuals":visuals, "times":[], "poses":[], "born":clock, "rest":false}
		var track = tracks[id]
		var pose: Transform3D = piece.global_transform
		pose.origin.y += board.run.origin_y
		var times: Array = track.times
		var poses: Array = track.poses
		if not poses.is_empty() and poses.back() == pose:
			track.rest = true
			continue
		if not times.is_empty() and times.back() == clock:
			poses[-1] = pose
			continue
		if track.rest:
			times.append(maxf(times.back(), clock - 1.0/FPS))
			poses.append(poses.back())
			track.rest = false
		times.append(clock)
		poses.append(pose)
		while times.size() > 2 and times[1] < clock - HISTORY:
			times.pop_front()
			poses.pop_front()


func mark() -> bool:
	sample()
	trigger = clock
	if not is_instance_valid(board) or tracks.is_empty():
		return false
	# Older V1 bodies may already be absent when recording starts on resume.
	for i in board.run.archived.size():
		if tracks.has(i):
			continue
		var entry = board.run.archived[i]
		var pose: Transform3D = entry.transform
		pose.origin.y += entry.origin_y
		var model = preload("res://native_piece_factory.gd").create_infinite(entry.piece.trim_prefix("native:"))
		var visuals := []
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.visible and mesh.mesh and not mesh.name.ends_with("-convcolonly"):
				visuals.append([mesh.mesh,mesh.material_override,mesh.transform])
		model.free()
		tracks[i] = {"visuals":visuals,"times":[0.0],"poses":[pose],"born":0.0}
	return true


func pose_at(track: Dictionary, time: float) -> Transform3D:
	var index: int = track.times.bsearch(time)
	if index == 0:
		return track.poses.front()
	if index >= track.times.size():
		return track.poses.back()
	if track.times[index] == time or track.poses[index-1] == track.poses[index]:
		return track.poses[index]
	var span: float = track.times[index] - track.times[index-1]
	return track.poses[index-1].interpolate_with(track.poses[index], (time - track.times[index-1]) / maxf(0.00001, span))


func build(parent: Node, resolution: Vector2i) -> bool:
	if trigger < 0 or tracks.is_empty() or clock < 0.05:
		return false
	# Walk back through continuous motion to the last quiet construction.
	start = trigger
	while start > maxf(0, trigger - (HISTORY - TAIL)):
		var moving := false
		for track in tracks.values():
			if track.times.size() < 2 or track.born > start:
				continue
			var a := pose_at(track, start)
			var b := pose_at(track, start-0.125)
			if a.origin.distance_to(b.origin) > 0.025 or a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()) > 0.03:
				moving = true
				break
		start = maxf(0, start - 0.125)
		if not moving:
			break
	var earliest: float = trigger
	for track in tracks.values():
		earliest = minf(earliest,track.born)
	start = maxf(start,earliest)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = resolution
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(viewport)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("0a141e")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.65
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45,-32,0)
	viewport.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60,1,60)
	floor_mesh.mesh = slab
	floor_mesh.position.y = -0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("334354")
	floor_mesh.material_override = mat
	viewport.add_child(floor_mesh)
	bounds = AABB(Vector3(-1,0,-1),Vector3(2,1,2))
	full = bounds
	for key in tracks:
		var track = tracks[key]
		var actor := Node3D.new()
		actors[key] = actor
		viewport.add_child(actor)
		for item in track.visuals:
			var visual := MeshInstance3D.new()
			visual.mesh = item[0]
			visual.material_override = item[1]
			visual.transform = item[2]
			actor.add_child(visual)
			var box: AABB = visual.transform * visual.get_aabb()
			bounds = bounds.merge(pose_at(track,start) * box)
			for pose in track.poses:
				full = full.merge(pose * box)
		actor.transform = pose_at(track,start)
	full = full.merge(bounds)
	rise = clampf(1.5 + log(1 + bounds.size.y)*0.95,2.1,8.0)
	duration = rise + 1.6 + clock - start
	return true


func seek(time: float) -> void:
	var climb := smoothstep(0, rise, time)
	var pull := smoothstep(rise, rise+1.6, time)
	var fall := maxf(0, time - rise - 1.6)
	var focus := bounds.get_center()
	var span := maxf(bounds.size.x, bounds.size.z)
	var near_size := maxf(6, maxf(span * 1.5, minf(bounds.size.y * 0.32, 24)))
	var half := minf(near_size * 0.28,bounds.size.y * 0.5)
	focus.y = lerpf(bounds.position.y + half, bounds.end.y - half, climb)
	focus = focus.lerp(full.get_center(), pull)
	var distance := full.size.length() + 40.0
	camera.far = distance * 3
	camera.size = lerpf(near_size, maxf(near_size,full.size.length()*1.12),pull)
	camera.position = focus + Vector3(0.52 + 0.32*climb,0.24,1).normalized()*distance
	camera.look_at(focus)
	for key in actors:
		var track = tracks[key]
		actors[key].visible = track.born <= start + fall + 0.001
		if track.times.size() > 1:
			actors[key].transform = pose_at(track, start+fall)
