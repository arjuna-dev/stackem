extends SceneTree

const Save = preload("res://scripts/infinite_save.gd")
const Output = preload("res://scripts/playtest.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app.infinite_menu.variant = 1
	var board = app._replace_game(false, "infinite")
	board.diagnostic_root = "user://diagnostic-test-%d" % OS.get_process_id()
	board.diagnostics_enabled = true
	board.placement_checks_enabled = false
	board.run.current = {"shape":"Cube","scale":Vector3.ONE,"size":1.0,"angle":0.0,"basis":Basis.IDENTITY,"band":2}
	board.run.upcoming = {"shape":"Cube","scale":Vector3.ONE*0.5,"size":0.5,"angle":0.0,"basis":Basis.IDENTITY,"band":1}
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	assert(is_instance_valid(board.diagnostics), "The run must record diagnostics")
	var first = board.current_stackable
	first.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))
	first.sync_manual_transform()
	board._request_drop()
	for tick in 480:
		await physics_frame
		if board.run.count == 1:
			break
	assert(board.run.count == 1)
	var piece = board.current_stackable
	var target := Transform3D(Basis(Vector3.UP, 0.25), Vector3(0.25, 6, -0.2))
	piece.global_transform = target
	piece.sync_manual_transform()
	var expected_recipe: Dictionary = board.run.current.duplicate(true)
	board._request_drop()
	assert(board.diagnostics.entries.size() == 2)
	var entry: Dictionary = board.diagnostics.entries.back()
	assert(entry.piece_number == 2 and FileAccess.file_exists(entry.path))
	for tick in 90:
		await physics_frame
	assert(FileAccess.file_exists(board.diagnostics.log_path))
	board.diagnostics.flush()
	var text := FileAccess.get_file_as_string(board.diagnostics.log_path)
	assert(text.contains('"event":"release"') and text.contains('"event":"sample"'))
	assert(text.contains('"angular_velocity"') and text.contains('"contacts"') and text.contains('"basis"'))
	var path: String = entry.path
	var source_bytes := FileAccess.get_file_as_bytes(path)
	board.practice_run = true
	board._fail_local_game("diagnostic test", piece)
	assert(board.recreate_row.visible and board.recreate_choices.item_count == 2)
	assert(board.recreate_choices.get_item_metadata(board.recreate_choices.selected) == path)
	board.recreate_row.get_child(1).pressed.emit()
	var replay = app.get_node("Main")
	assert(replay != board and replay.run.count == 1 and replay.practice_run)
	assert(replay.run.current == expected_recipe)
	assert(replay.current_stackable.global_transform.is_equal_approx(target))
	assert(FileAccess.get_file_as_bytes(path) == source_bytes, "Recreation must preserve the original checkpoint")
	assert(not replay.current_stackable.is_dropped)
	replay._request_drop()
	assert(replay.current_stackable.is_dropped)
	replay._fail_local_game("practice result")
	assert(not app.arena.config.has_section_key("infinite_rules2_v1", "last_height_cm"))
	app.infinite_menu.choose_recreation(board.diagnostic_root)
	var choices: OptionButton
	for child in app.infinite_menu.body.get_children():
		if child is OptionButton:
			choices = child
	assert(choices and choices.item_count >= 2, "Recent drops must be available from the menu")
	var found := false
	for index in choices.item_count:
		if choices.get_item_metadata(index) == path:
			found = true
	assert(found, "A practice run must not remove the original drop from history")
	app.get_node("AudioManager").stop_all()
	app.queue_free()
	await process_frame
	print("Infinite diagnostics passed")
	quit()
