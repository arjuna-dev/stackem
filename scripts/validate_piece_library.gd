extends SceneTree

const Catalog = preload("res://native_piece_catalog.gd")
const Pieces = preload("res://utils/available_objects.gd")


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		quit(1)


func run() -> void:
	change_scene_to_file("res://app.tscn")
	await scene_changed
	var app = current_scene
	if is_instance_valid(app.login):
		app.login.guest_button.pressed.emit()
	await process_frame
	var menu = app.menu
	menu.open_library()
	var library = menu.library
	var total = 0
	while true:
		await process_frame
		total += library.get_node("%Grid").get_child_count()
		if library.get_node("%Next").disabled:
			break
		library.get_node("%Next").pressed.emit()
	check(total == Catalog.PIECES.size(), "Missing thumbnails")
	library._search("no matching shapes")
	check(library.matches.is_empty(), "Empty search failed")
	library._search("  heLIx ")
	check(library.selected == "Helix", "Shape search failed")
	library.get_node("%Try").pressed.emit()
	await process_frame
	await process_frame
	var game = app.get_node("Main")
	check(game.current_asset == "native:Helix", "Trial did not start on selected shape")
	check(game.current_stackable.asset_loaded, "Trial piece did not load")
	var key = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)
	await process_frame
	check(menu.visible and library.selected == "Helix", "Selection was lost")
	menu.close_library()
	app._try_piece("Cube")
	await process_frame
	await process_frame
	game = app.get_node("Main")
	var order = game.piece_queue.duplicate()
	check(order[0] == "native:Cube" and order.size() == Catalog.PIECES.size(), "Trial sequence")
	for item in Catalog.PIECES:
		check(order.count("native:" + item.name) == 1, "Missing or duplicate " + item.name)
	game.restart_requested.emit()
	await process_frame
	await process_frame
	game = app.get_node("Main")
	check(game.piece_queue == order, "Restart changed trial sequence")
	game.exit_requested.emit()
	await process_frame
	app.audio_manager.stop_all()
	await create_timer(0.15).timeout
	print("Piece library, search, trial, mixed sequences and restart passed")
	quit()
