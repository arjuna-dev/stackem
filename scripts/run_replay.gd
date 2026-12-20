extends CanvasLayer

const Movie = preload("res://scripts/replay_avi.gd")
const FPS := 30
const WINDOW := 5.0
const VIDEO_SIZE := Vector2i(1280, 720)
var board
var history: Array[Dictionary] = []
var elapsed := 0.0
var finished := false
var won := false
var viewer: ColorRect
var cursor := -1
var actions: HBoxContainer
var watch: Button
var stage: SubViewport
var camera: Camera3D
var models := {}
var bounds := {}
var tower: AABB
var ending: AABB
var victory: Image
var frames: Array[PackedByteArray] = []
var resolution := VIDEO_SIZE
var rendering := false


func _ready() -> void:
	layer = 90
	board = get_parent()
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(delta: float) -> void:
	elapsed += delta
	if not finished:
		if history.is_empty() or elapsed - history.back().time >= 0.016:
			_sample()
	elif cursor >= 0:
		cursor = int(elapsed * FPS)
		if elapsed >= WINDOW:
			_stop()
		else:
			_pose(elapsed / WINDOW)


func _sample() -> void:
	if not is_instance_valid(board):
		return
	var poses := {}
	for body in board.stackable_objects:
		if is_instance_valid(body) and body.asset_loaded and (body.is_dropped or body == board.current_stackable):
			poses[body.get_instance_id()] = body.global_transform
	if board.terrain and "balls" in board.terrain:
		for ball in board.terrain.balls:
			if is_instance_valid(ball):
				poses[ball.get_instance_id()] = ball.global_transform
	if not history.is_empty() and history.back().time == elapsed:
		history.pop_back()
	history.append({"time": elapsed, "poses": poses})
	while history.size() > 1 and history[1].time <= elapsed - WINDOW:
		history.pop_front()


func finish(content: Control, success: bool, title := "", height := 0, count := 0) -> void:
	if finished or not is_processing() or not is_instance_valid(board):
		return
	finished = true
	won = success
	_sample()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_stage()
	if models.is_empty():
		return
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(actions)
	watch = _button(actions, "Video Replay", _play)
	_button(actions, "Save Video Replay", _export)
	if won:
		var save := _button(actions, "Save Postcard", _choose.bind(true))
		save.disabled = true
		if title.is_empty():
			title = "Multiplayer"
			height = board.get_tower_height_cm()
			count = models.size()
		await _postcard(title, height, count)
		if is_instance_valid(save):
			save.disabled = false
	if won:
		history = history.slice(-1)


func _copy_meshes(source: Node3D, target: Node3D) -> void:
	for part in source.find_children("*", "MeshInstance3D", true, false):
		if not part.visible or not part.mesh:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = part.mesh
		copy.material_override = part.material_override
		copy.transform = target.global_transform.affine_inverse() * part.global_transform
		target.add_child(copy)


func _build_stage() -> void:
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.size = resolution
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	camera = Camera3D.new()
	camera.environment = board.get_node("WorldEnvironment").environment
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	for light in board.find_children("*", "DirectionalLight3D", false, false):
		stage.add_child(light.duplicate())
	var base := Node3D.new()
	stage.add_child(base)
	if board.get_node("Ground").visible:
		_copy_meshes(board.get_node("Ground"), base)
	if board.terrain:
		for pad in board.terrain.get_children():
			if pad.is_in_group("start_pad") or ("opening" in board.terrain and pad == board.terrain.opening):
				_copy_meshes(pad, base)
	for id in history.back().poses:
		var body = instance_from_id(id)
		if won and "is_dropped" in body and not body.is_dropped and board.dropped_count > 0:
			continue
		var model := Node3D.new()
		stage.add_child(model)
		model.transform = body.global_transform
		_copy_meshes(body.downloaded_model if "downloaded_model" in body else body, model)
		models[id] = model
		bounds[id] = body.cached_local_collision_bounds if "cached_local_collision_bounds" in body else model.get_child(0).get_aabb()
	# Start at the first visible piece on short runs and replacement boards.
	while history.size() > 1 and not history.front().poses.keys().any(func(id): return models.has(id)):
		history.pop_front()
	ending = _extent(history.back().poses)
	tower = ending if won else _extent(_at(0.78))


func _extent(poses: Dictionary) -> AABB:
	var box := AABB()
	for id in models:
		if poses.has(id):
			var piece: AABB = poses[id] * bounds[id]
			box = box.merge(piece) if box.has_surface() else piece
	return box if box.has_surface() else ending


func _at(fraction: float) -> Dictionary:
	var time := lerpf(maxf(history.front().time, history.back().time - WINDOW), history.back().time, fraction)
	var i := history.size() - 1
	while i > 0 and history[i].time > time:
		i -= 1
	var result: Dictionary = history[i].poses.duplicate()
	if i + 1 < history.size():
		var next := history[i + 1]
		var weight := inverse_lerp(history[i].time, next.time, time)
		for id in result:
			if next.poses.has(id):
				result[id] = result[id].interpolate_with(next.poses[id], weight)
	return result


func _pose(t: float, photo := false) -> void:
	# Spend the second half of the shot on the last second of the fall.
	var source_time := minf(t * 1.6, 0.6 + t * 0.4)
	if t > 0.4 and t < 0.6:
		source_time = 1.6 * t - 3.0 * pow(t - 0.4, 2)
	var poses: Dictionary = history.back().poses if won else _at(source_time)
	for id in models:
		models[id].visible = poses.has(id)
		if poses.has(id):
			models[id].transform = poses[id]
	var pan := smoothstep(0, 1, t)
	var yaw := 0.66 if photo else lerpf(-0.85, 1.14, pan)
	var pitch := 0.29 if photo else lerpf(0.44, 0.18, pan)
	camera.rotation = Vector3(-pitch, yaw, 0)
	var box := tower
	if not won:
		var follow := smoothstep(0.32, 1, t)
		box = AABB(tower.position.lerp(ending.position, follow), tower.size.lerp(ending.size, follow))
		box = box.merge(_extent(poses))
	var projected := Transform3D(camera.basis.inverse(), Vector3.ZERO) * box
	var aspect := float(stage.size.x) / stage.size.y
	camera.size = maxf(projected.size.y / (0.64 if photo else 0.87), projected.size.x / (aspect * 0.88))
	var target := box.get_center()
	if not photo:
		target.y += box.size.y * 0.055 * sin(TAU * pan)
	camera.position = target + camera.basis.z * (box.size.length() + 10)
	camera.far = box.size.length() * 3 + 50


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _postcard(title: String, height: int, count: int) -> void:
	stage.size = Vector2i(1200, 1500)
	_pose(0.5, true)
	var card := Control.new()
	stage.add_child(card)
	card.size = stage.size
	var font := preload("res://fonts/Montserrat-Medium.ttf")
	var ink := Color("0b2029")
	var mint := Color("91ffdc")
	var outlines := []
	for model in models.values():
		for part in model.get_children():
			var points := PackedVector2Array()
			for vertex in part.mesh.get_faces():
				points.append(camera.unproject_position(part.global_transform * vertex) * 0.125)
			if points.size() >= 3:
				outlines.append(Geometry2D.convex_hull(points))
	card.draw.connect(func():
		card.draw_rect(Rect2(0, 0, 1200, 225), ink)
		card.draw_rect(Rect2(0, 1260, 1200, 240), ink)
		card.draw_rect(Rect2(22, 22, 1156, 1456), mint, false, 4)
		card.draw_string(font, Vector2(72, 94), "STACK'EM     /     LEVEL PASSED", 0, -1, 34, mint)
		var size := 72
		while size > 20 and font.get_string_size(title, 0, -1, size).x > 1050:
			size -= 2
		card.draw_string(font, Vector2(68, 182), title, 0, 1050, size)
		card.draw_string(font, Vector2(72, 1330), "HEIGHT", 0, -1, 30, mint)
		card.draw_string(font, Vector2(570, 1330), "PIECES", 0, -1, 30, mint)
		card.draw_string(font, Vector2(68, 1420), "%.2f m" % (height / 100.0), 0, -1, 70)
		card.draw_string(font, Vector2(568, 1420), str(count), 0, -1, 70)
		card.draw_circle(Vector2(1020, 1368), 87, mint)
		card.draw_set_transform(Vector2(945, 1274))
		for outline in outlines:
			if outline.size() >= 4:
				card.draw_colored_polygon(outline, ink)
	)
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	victory = stage.get_texture().get_image()
	card.queue_free()
	stage.size = resolution


func _play() -> void:
	if rendering or cursor >= 0:
		return
	viewer = ColorRect.new()
	viewer.color = Color.BLACK
	add_child(viewer)
	viewer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var screen := TextureRect.new()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	screen.texture = stage.get_texture()
	viewer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var close := _button(viewer, "Back to results", _stop)
	close.position = Vector2(24, 24)
	close.grab_focus()
	elapsed = 0
	cursor = 0
	_pose(0)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _stop() -> void:
	cursor = -1
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewer.queue_free()
	watch.grab_focus()


func _export() -> void:
	if rendering or cursor >= 0:
		return
	if frames.is_empty():
		await _render_video()
	_choose(false)


func _render_video() -> void:
	rendering = true
	watch.disabled = true
	var save := actions.get_child(1) as Button
	save.disabled = true
	for i in range(int(WINDOW * FPS)):
		_pose(i / (WINDOW * FPS - 1))
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		frames.append(stage.get_texture().get_image().save_jpg_to_buffer(0.9))
		save.text = "Rendering %d%%" % roundi(frames.size() * 100 / (WINDOW * FPS))
	save.text = "Save Video Replay"
	save.disabled = false
	watch.disabled = false
	rendering = false


func _choose(photo: bool) -> void:
	var extension := "png" if photo else "avi"
	var filename := "StackEm_%s.%s" % [Time.get_datetime_string_from_system().replace(":", ""), extension]
	if OS.has_feature("web"):
		if photo:
			JavaScriptBridge.download_buffer(victory.save_png_to_buffer(), filename, "image/png")
			return
		# The AVI writer seeks back to fill in frame offsets. Use the virtual
		# filesystem for assembly, then hand the complete file to the browser.
		var temp := "user://replay-%d.tmp" % get_instance_id()
		var error := Movie.write(temp, frames, resolution, FPS)
		if error == OK:
			JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(temp), filename, "video/x-msvideo")
		else:
			var failure := AcceptDialog.new()
			add_child(failure)
			failure.dialog_text = "Replay export failed. " + error_string(error)
			failure.confirmed.connect(failure.queue_free)
			failure.canceled.connect(failure.queue_free)
			failure.popup_centered()
		DirAccess.remove_absolute(temp)
		return
	var dialog := FileDialog.new()
	add_child(dialog)
	dialog.use_native_dialog = true
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES if photo else OS.SYSTEM_DIR_MOVIES)
	dialog.add_filter("*." + extension)
	dialog.current_file = filename
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		if path.get_extension().to_lower() != extension:
			path += "." + extension
		var error := victory.save_png(path) if photo else Movie.write(path, frames, resolution, FPS)
		var notice := AcceptDialog.new()
		add_child(notice)
		notice.title = "Saved" if error == OK else "Save failed"
		notice.dialog_text = path if error == OK else error_string(error)
		notice.visibility_changed.connect(func():
			if not notice.visible:
				notice.queue_free()
		)
		notice.popup_centered()
	)
	dialog.popup_centered_ratio(0.75)
