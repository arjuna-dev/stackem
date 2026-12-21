extends CanvasLayer

const Movie = preload("res://scripts/replay_avi.gd")
const MEMORY_LIMIT := 64 * 1024 * 1024
var elapsed := 0.0
var victory: Image
var finished := false
var viewer: ColorRect
var screen: TextureRect
var cursor := -1
var actions: HBoxContainer
var watch: Button
var film = preload("res://scripts/collapse_film.gd").new()
var cinema: Array[PackedByteArray] = []
var cinematic := false
var rendering := false
var film_fps := 24.0
var movie_button: Button


func _physics_process(delta: float) -> void:
	if is_processing() and (not finished or film.trigger >= 0) and not get_tree().paused:
		film.tick(delta)


func _frames() -> Array[PackedByteArray]:
	return cinema


func _video_size() -> Vector2i:
	return film.render_size


func _rate() -> float:
	return film_fps


func _ready() -> void:
	layer = 90
	film.attach(get_parent())
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(delta: float) -> void:
	if cursor < 0:
		return
	elapsed += delta
	if elapsed >= 1.0 / _rate():
		var steps := floori(elapsed * _rate())
		elapsed -= steps / _rate()
		if cursor + steps >= _frames().size():
			_stop()
		else:
			_display(cursor + steps)


func finish(content: Control, won: bool) -> void:
	if finished or not is_processing():
		return
	finished = true
	if won:
		victory = get_viewport().get_texture().get_image()
		if victory == null or victory.is_empty():
			return
	elif not film.mark():
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(actions)
	if won:
		_button(actions, "Save screenshot", _choose.bind(true))
	else:
		watch = _button(actions, "Watch collapse", _prepare.bind(false))
		movie_button = _button(actions, "Save replay", _prepare.bind(true))


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _prepare(save_video: bool) -> void:
	if rendering:
		return
	if cinema.is_empty():
		rendering = true
		watch.disabled = true
		movie_button.disabled = true
		watch.text = "Preparing…"
		if not get_tree().paused and is_instance_valid(film.board):
			await get_tree().create_timer(maxf(0, film.trigger + film.TAIL - film.clock)).timeout
		if film.build(self, film.render_size):
			var bytes := 0
			var stride := 1
			var i := 0
			var count := ceili(film.duration * film.FPS)
			while i < count:
				film.seek(float(i)/film.FPS)
				await get_tree().process_frame
				# A covered native window can stop emitting frame_post_draw.
				# Render the isolated viewport explicitly, without a buffer swap.
				RenderingServer.force_draw(false)
				var frame: Image = film.viewport.get_texture().get_image()
				if not frame or frame.is_empty():
					cinema.clear()
					break
				var jpeg := frame.save_jpg_to_buffer(0.95)
				cinema.append(jpeg)
				bytes += jpeg.size()
				if bytes > MEMORY_LIMIT:
					cinema = cinema.slice(0, cinema.size(), 2)
					stride *= 2
					bytes = 0
					for buffer in cinema:
						bytes += buffer.size()
				i = cinema.size() * stride
				watch.text = "Preparing %d%%" % mini(100,floori(100.0*i/count))
			film_fps = float(film.FPS) / stride
			film.viewport.queue_free()
			film.actors.clear()
		watch.text = "Watch collapse"
		watch.disabled = false
		movie_button.disabled = false
		rendering = false
	if cinema.is_empty():
		return
	cinematic = true
	if save_video:
		_choose(false)
	else:
		_play()


func _play() -> void:
	if _frames().is_empty() or is_instance_valid(viewer):
		return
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
	frame.load_jpg_from_buffer(_frames()[index])
	screen.texture = ImageTexture.create_from_image(frame)


func _stop() -> void:
	cursor = -1
	viewer.queue_free()
	watch.grab_focus()


func _choose(photo: bool) -> void:
	var video := _frames()
	var fps := _rate()
	var size := _video_size()
	var extension := "png" if photo else "avi"
	var filename := "StackEm_%s.%s" % [Time.get_datetime_string_from_system().replace(":", ""), extension]
	if OS.has_feature("web"):
		if photo:
			JavaScriptBridge.download_buffer(victory.save_png_to_buffer(), filename, "image/png")
			return
		# The AVI writer seeks back to fill in frame offsets. Use the virtual
		# filesystem for assembly, then hand the complete file to the browser.
		var temp := "user://replay-%d.tmp" % get_instance_id()
		var error := Movie.write(temp, video, size, fps)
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
		var error := victory.save_png(path) if photo else Movie.write(path, video, size, fps)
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
