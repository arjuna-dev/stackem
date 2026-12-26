extends RefCounted

# Never replay rigid bodies. Keep mesh resources and a rolling history of
# transforms in absolute tower coordinates, even across a V1 origin shift.
const TowerStyle = preload("res://scripts/tower_style.gd")
const FPS := 24
const HISTORY := 6.0
const TAIL := 1.6
var board
var tracks := {}
var loss_ids := {}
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
var stage: PackedScene
var render_settings := {}
var render_size := Vector2i.ZERO


func attach(game) -> void:
	board = game
	tracks.clear()
	loss_ids.clear()
	stage = null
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
		if trigger >= 0 and board.run.variant:
			id = loss_ids.get(piece.get_instance_id(), id)
		var locked: bool = piece.has_meta("tower_gray")
		if not tracks.has(id) or tracks[id].locked != locked:
			var visuals := []
			for mesh in piece.downloaded_model.find_children("*", "MeshInstance3D", true, false):
				if mesh.visible and mesh.mesh and not mesh.name.ends_with("-convcolonly"):
					visuals.append(_visual(mesh, piece.global_transform.affine_inverse() * mesh.global_transform))
			if visuals.is_empty():
				continue
			if not tracks.has(id):
				tracks[id] = {"times":[], "poses":[], "born":clock, "rest":false}
			tracks[id].visuals = visuals
			tracks[id].locked = locked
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
	if not _capture_stage():
		return false
	# Cleanup removes fallen bodies while the last seconds are still being
	# recorded. Keep survivors on their original tracks as indices shift.
	if board.run.variant:
		for i in board.stackable_objects.size():
			var piece = board.stackable_objects[i]
			if is_instance_valid(piece):
				loss_ids[piece.get_instance_id()] = board.run.archived.size() + i
	# Older V1 bodies may already be absent when recording starts on resume.
	for i in board.run.archived.size():
		if tracks.has(i):
			continue
		var entry = board.run.archived[i]
		var pose: Transform3D = entry.transform
		pose.origin.y += entry.origin_y
		var model = preload("res://scripts/architecture_parts.gd").build(entry.recipe) if entry.has("recipe") else preload("res://native_piece_factory.gd").create_infinite(entry.piece.trim_prefix("native:"))
		if entry.get("tower_gray", false) or entry.get("power_locked", false):
			TowerStyle.locked(model)
		else:
			TowerStyle.finish(model, board.spectrum_blocks)
		var visuals := []
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.visible and mesh.mesh and not mesh.name.ends_with("-convcolonly"):
				visuals.append(_visual(mesh, mesh.transform))
		model.free()
		tracks[i] = {"visuals":visuals,"times":[0.0],"poses":[pose],"born":0.0}
	return true


# A mesh resource alone omits instance overrides and e.g. non-shadowing edges.
func _visual(mesh: MeshInstance3D, pose: Transform3D) -> Dictionary:
	var surfaces := []
	for i in mesh.get_surface_override_material_count():
		surfaces.append(mesh.get_surface_override_material(i))
	return {"mesh": mesh.mesh, "pose": pose, "material": mesh.material_override,
		"overlay": mesh.material_overlay, "surfaces": surfaces, "layers": mesh.layers,
		"shadow": mesh.cast_shadow, "transparency": mesh.transparency}


# Capture at loss, before a multiplayer board can leave the tree. Pack only
# render nodes, sharing the original resources without scripts or physics.
func _capture_stage() -> bool:
	var source: Viewport = board.get_viewport()
	render_size = Vector2i(source.get_texture().get_size())
	for key in ["msaa_3d", "screen_space_aa", "use_taa", "use_debanding",
			"scaling_3d_mode", "scaling_3d_scale", "mesh_lod_threshold"]:
		render_settings[key] = source.get(key)
	var scene := Node3D.new()
	for node in board.get_children():
		if node is WorldEnvironment or node is Light3D:
			scene.add_child(node.duplicate(0))
	var lens: Camera3D = board.camera.duplicate(0)
	lens.name = "Lens"
	scene.add_child(lens)
	for surface in board.find_children("*", "MeshInstance3D", true, false):
		if surface.get_parent() is StaticBody3D and surface.is_visible_in_tree():
			var copy: MeshInstance3D = surface.duplicate(0)
			copy.transform = surface.global_transform
			copy.position.y += board.run.origin_y
			scene.add_child(copy)
	for child in scene.get_children():
		child.owner = scene
	stage = PackedScene.new()
	var result := stage.pack(scene)
	scene.free()
	return result == OK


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
	if not stage or trigger < 0 or tracks.is_empty() or clock < 0.05:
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
	for key in render_settings:
		viewport.set(key, render_settings[key])
	parent.add_child(viewport)
	var scene := stage.instantiate()
	viewport.add_child(scene)
	camera = scene.get_node("Lens")
	bounds = AABB(Vector3(-1,0,-1),Vector3(2,1,2))
	full = bounds
	for key in tracks:
		var track = tracks[key]
		var actor := Node3D.new()
		actors[key] = actor
		viewport.add_child(actor)
		for item in track.visuals:
			var visual := MeshInstance3D.new()
			visual.mesh = item.mesh
			visual.material_override = item.material
			visual.material_overlay = item.overlay
			for i in item.surfaces.size():
				visual.set_surface_override_material(i, item.surfaces[i])
			visual.layers = item.layers
			visual.cast_shadow = item.shadow
			visual.transparency = item.transparency
			visual.transform = item.pose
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
	# Match the gameplay projection. Move a perspective lens back to fit
	# the recorded bounds instead of zooming an orthographic substitute.
	var aspect := float(viewport.size.x) / viewport.size.y
	var fit := minf(1.0, aspect)
	var diameter := full.size.length() * 1.12 / fit
	var distance := full.size.length() + 40.0
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		var half_fov := deg_to_rad(camera.fov) * 0.5
		var close := maxf(near_size / (2 * tan(half_fov)) + span * 0.5, span / fit)
		distance = lerpf(close, maxf(close, diameter / (2 * sin(half_fov))), pull)
	else:
		camera.size = lerpf(near_size, maxf(near_size, diameter), pull)
	camera.far = maxf(camera.far, distance + full.size.length())
	camera.position = focus + Vector3(0.52 + 0.32*climb,0.24,1).normalized()*distance
	camera.look_at(focus)
	for key in actors:
		var track = tracks[key]
		actors[key].visible = track.born <= start + fall + 0.001
		if track.times.size() > 1:
			actors[key].transform = pose_at(track, start+fall)
