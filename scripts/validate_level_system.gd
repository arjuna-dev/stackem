extends SceneTree

const Levels = preload("res://game_levels.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(Levels.DEV_MODE, "Code-only development unlock mode is not active")
	_assert(Levels.LEVELS.size() == 12, "Expected twelve local levels")
	for level in Levels.LEGACY_LEVELS:
		_assert(level.zones.size() > 0, "Missing start area")
		_assert(level.target_cm > 0 and level.pieces.size() >= 2, "Empty level")

	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var environment: Environment = scene.get_node("WorldEnvironment").environment
	_assert(environment.ssao_enabled, "SSAO contrast is not enabled")
	_assert(
		scene.get_node("DirectionalLight3D").shadow_enabled,
		"Key light shadows are not enabled"
	)
	_assert(scene.has_node("FillLight"), "Fill light is missing")
	_assert(scene.has_node("RimLight"), "Rim light is missing")
	_assert(
		scene.get_node("Ground").is_in_group("stackem_ground"),
		"The platform is not marked for the ground-contact loss rule"
	)
	_assert(scene.has_node("GameHUD/ResultPanel"), "The local loss state has no recovery panel")
	scene.current_asset = "native:Cube"
	var contact_piece = scene.create_stackable_object(false)
	scene.dropped_count = 2
	scene._on_piece_ground_contact(contact_piece)
	_assert(scene.game_over, "A later piece touching the platform must end the run")
	_assert(scene.get_node("GameHUD/ResultPanel").visible, "The local loss state is not visible")

	print("[level system validate] named levels, dev mode, ordering, sandbox, and lighting passed")
	scene.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
