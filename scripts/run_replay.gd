extends CanvasLayer

const Movie = preload("res://scripts/replay_avi.gd")
const MEMORY_LIMIT := 64 * 1024 * 1024
const SPEED := 4.0
var frames: Array[PackedByteArray] = []
var interval := 0.2
var elapsed := 0.0
var used := 0
var resolution := Vector2i.ZERO
var victory: Image
var finished := false
var viewer: ColorRect
var screen: TextureRect
var cursor := -1
var actions: HBoxContainer
var watch: Button


func _ready() -> void:
	layer = 90
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(delta: float) -> void:
	elapsed += delta
	if not finished:
		if elapsed >= interval:
			elapsed = fmod(elapsed, interval)
			_sample(get_viewport().get_texture().get_image())
	elif cursor >= 0 and elapsed >= interval / SPEED:
		var steps := floori(elapsed * SPEED / interval)
		elapsed -= steps * interval / SPEED
		if cursor + steps >= frames.size():
			_stop()
		else:
			_display(cursor + steps)


func _sample(frame: Image) -> void:
	if frame == null or frame.is_empty():
		return
	if resolution == Vector2i.ZERO:
		var scale_factor := minf(1.0, 960.0 / maxi(frame.get_width(), frame.get_height()))
		resolution = Vector2i(Vector2(frame.get_size()) * scale_factor)
		resolution.x = maxi(2, resolution.x & ~1)
		resolution.y = maxi(2, resolution.y & ~1)
	frame.resize(resolution.x, resolution.y)
	var jpeg := frame.save_jpg_to_buffer(0.8)
	frames.append(jpeg)
	used += jpeg.size()
	# Keep the entire timeline on long runs, with fewer samples per second.
	if used > MEMORY_LIMIT:
		var reduced: Array[PackedByteArray] = []
		used = 0
		for i in range(0, frames.size(), 2):
			reduced.append(frames[i])
			used += frames[i].size()
		frames = reduced
		interval *= 2.0


func finish(content: Control, won: bool) -> void:
	if finished or not is_processing():
		return
	finished = true
	# The viewport still contains the last rendered frame before the results.
	var last := get_viewport().get_texture().get_image()
	if last == null or last.is_empty():
		return
	if won:
		victory = last.duplicate()
	_sample(last)
	process_mode = Node.PROCESS_MODE_ALWAYS
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(actions)
	watch = _button(actions, "Watch 4×", _play)
	_button(actions, "Save replay", _choose.bind(false))
	if victory:
		_button(actions, "Save screenshot", _choose.bind(true))


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _play() -> void:
	viewer = ColorRect.new()
	viewer.color = Color.BLACK
	add_child(viewer)
	viewer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen = TextureRect.new()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	viewer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var close := _button(viewer, "Back to results", _stop)
	close.position = Vector2(24, 24)
	close.grab_focus()
	elapsed = 0
	_display(0)


func _display(index: int) -> void:
	cursor = index
	var frame := Image.new()
	frame.load_jpg_from_buffer(frames[index])
	screen.texture = ImageTexture.create_from_image(frame)


func _stop() -> void:
	cursor = -1
	viewer.queue_free()
	watch.grab_focus()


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
		var error := Movie.write(temp, frames, resolution, SPEED / interval)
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
		var error := victory.save_png(path) if photo else Movie.write(path, frames, resolution, SPEED / interval)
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
