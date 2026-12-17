extends SceneTree

const MaterialCatalog = preload("res://physics_material_catalog.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var controls = game.get_node("GameHUD/PhysicsPanel/Controls")
	for control_name in [
		"Density", "Bounce", "Friction", "Rough",
		"AngularDamp", "LinearDamp", "FaceSnap",
	]:
		_assert(controls.has_node(control_name), "%s HUD control is missing" % control_name)
	var density: OptionButton = controls.get_node("Density")
	_assert(
		density.item_count == MaterialCatalog.MATERIALS.size(),
		"Density dropdown is not fully populated"
	)

	game.current_asset = "native:Rhombic dodecahedron"
	game.current_stackable = game.create_stackable_object()
	game._prepare_current_asset()
	await process_frame
	_assert(
		game.get_node("GameHUD/PieceName").text == "Rhombic dodecahedron",
		"Active piece name is not displayed"
	)
	_assert(game.current_stackable.asset_loaded, "Native HUD test piece did not load")
	_assert(game.current_stackable.mass > 0.05, "HUD test piece mass was not calculated")

	controls.get_node("Help").button_pressed = true
	_assert(game.get_node("GameHUD/HelpPanel").visible, "Physics explanations are hidden")
	_assert(game.get_node("GameHUD/HelpPanel/Guide").get_child_count() == 14, "Missing physics help")
	print("[physics HUD validate] controls, density, name, and mass passed")
	game.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
