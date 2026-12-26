extends SceneTree
const Game = preload("res://main.tscn")
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	assert("rules2" in preload("res://scripts/infinite_save.gd").slot(1), "Old V1 saves must not load under the new rules")
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.start_local_game("infinite")
	board._update_tools()
	var original = board.run.current
	board.run.current = {"shape":board.current_asset.trim_prefix("native:"), "size":0.8,
		"scale":Vector3(0.8,0.9,1.0), "basis":Basis.IDENTITY, "angle":1.0, "band":1}
	var custom = board._native_model()
	assert(custom.get_meta("recipe", {}) == board.run.current, "Replay must apply the supplied scale and angle")
	custom.free()
	board.run.current = original
	board.network_round = true
	board.infinite_together = true
	board.shared_mode_id = "coop_high_rise"
	board.local_turn = true
	board.run.count = 1
	board._update_tools()
	assert(not board.lock_button.get_parent().visible)
	assert(not board._toggle_glue() and not board._lock_tower())
	board.network_round = false
	board.infinite_together = false
	board.run.count = 0
	var opening = board.Solo.EXTRA.duplicate()
	for tier in board.Solo.TIERS.data:
		opening.append_array(tier.pieces)
	for seed_value in 24:
		board.run.rng.seed = seed_value
		board.run.upcoming = {}
		var asset = board._random_shape()
		if not board.run.current.is_empty() or asset == board.current_asset or not asset.trim_prefix("native:") in opening:
			push_error("High Rise must use the original support picker")
			quit(1)
			return
	assert(not board.lock_button.get_parent().visible, "Infinite V1 must have no powers")
	assert(not board._toggle_glue(), "Infinite V1 must not allow glue")
	assert(not board._lock_tower(), "Infinite V1 must not allow lock")
	assert(board.run.get("auto_lock") == false, "Auto lock must default off")
	board.run.auto_lock = true
	var path := "user://mode-rules-test.run"
	assert(preload("res://scripts/infinite_save.gd").write(board, path))
	var saved = preload("res://scripts/infinite_save.gd").read(path)
	assert(saved.auto_lock and saved.mode_id == "high_rise")
	DirAccess.remove_absolute(path)
	board.run.auto_lock = false
	for i in 19:
		var piece = board.create_stackable_object(false)
		piece.set_downloaded_model(board._native_model())
	board.run.settle(board, 19)
	assert(board.anchored_count == 0, "Auto-lock off must leave the tower dynamic")
	board.run.auto_lock = true
	board.run.settle(board, 19)
	assert(board.anchored_count == 2, "Auto-lock must leave the newest 18 bodies dynamic")
	assert(board.stackable_objects[0].freeze and not board.stackable_objects[2].freeze)
	board.queue_free()
	await process_frame
	print("Infinite mode rules passed")
	quit()
