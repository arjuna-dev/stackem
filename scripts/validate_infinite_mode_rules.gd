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
	assert(not board.undo_button.get_parent().visible, "Infinite V1 must have no powers")
	assert(not board._toggle_glue(), "Infinite V1 must not allow glue")
	assert(not board._lock_tower(), "Infinite V1 must not allow lock")
	assert(board.run.get("auto_lock") == false, "Auto lock must default off")
	board.run.auto_lock = true
	var path := "user://mode-rules-test.run"
	assert(preload("res://scripts/infinite_save.gd").write(board, path))
	assert(preload("res://scripts/infinite_save.gd").read(path).auto_lock)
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
