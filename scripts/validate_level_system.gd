extends SceneTree

const Levels = preload("res://game_levels.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_assert(Levels.DEV_MODE, "Code-only development unlock mode is not active")
	_assert(Levels.LEVELS.size() == 5, "Expected five local levels")
	_assert(Levels.level(1).name == "Skyline Shuffle", "6m level name changed")
	_assert(int(Levels.level(1).target_cm) == 600, "6m target is wrong")
	_assert(int(Levels.level(2).target_cm) == 1000, "10m target is wrong")
	_assert(int(Levels.level(3).target_cm) == 2000, "20m target is wrong")
	for index in [1, 2, 3]:
		var level = Levels.level(index)
		_assert(level.selectable_order, "%s must allow ordering" % level.name)
		_assert(level.pieces.size() == 10, "%s must contain ten pieces" % level.name)
	_assert(Levels.level(4).all_native_pieces, "507-piece level flag is missing")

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
