extends SceneTree

const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.placement_checks_enabled = false
	board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	board.run.upcoming = board.run.current.duplicate(true)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	assert(board.lock_left == 1 and board.glue_left == 1)
	board._update_tools()
	assert(board.lock_button.text.contains("Lock-in entire tower"))
	assert(board.glue_button.text.contains("Glue Piece"))
	assert(not board._lock_tower())
	var foundation = board.current_stackable
	foundation.global_position = Vector3(0,2,0)
	foundation.sync_manual_transform()
	board._request_drop()
	for i in 360:
		await physics_frame
		if board.run.count == 1: break
	assert(board.run.count == 1)
	assert(board._lock_tower() and foundation.freeze and board.lock_left == 0)
	assert(foundation.has_meta("tower_gray"), "Locked tower must turn gray")
	assert(gray_meshes(foundation.downloaded_model) > 0, "Locked tower needs a gray visible material")
	assert(not board._lock_tower())
	assert(board._toggle_glue() and board.glue_armed)
	var glued = board.current_stackable
	glued.global_position = Vector3(0,6,0)
	glued.sync_manual_transform()
	board._request_drop()
	for i in 480:
		await physics_frame
		if board.run.count >= 2: break
	assert(board.run.count == 2 and not glued.freeze and foundation in glued.get_meta("glue_targets", []))
	assert(board.glue_left == 0 and not board.glue_armed)
	board.run.count = 10
	var sounds: Array[String] = []
	board.sfx_requested.connect(func(sound: String): sounds.append(sound))
	board._confirm_solo_height(1000)
	assert(board.reward_piece_mark == 1 and board.reward_height_mark == 1)
	assert(board.reward_label.text.contains("10 PIECES") and board.reward_label.text.contains("10 METERS"))
	assert(board.reward_confetti.progress > 0.0 and sounds == ["milestone"])
	board._confirm_solo_height(1001)
	assert(sounds == ["milestone"])
	board.run.settle(board, 2)
	assert(foundation.freeze and not glued.freeze)
	board.run.count = 2
	var file := "user://powers-validation.run"
	assert(Save.write(board, file))
	var data := Save.read(file)
	assert(data.lock_left == 0 and data.glue_left == 0 and data.reward_piece_mark == 1)
	assert(data.bodies[0].power_locked and data.bodies[0].tower_gray and data.bodies[1].glue_targets == [0])
	board.queue_free()
	await process_frame
	board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	assert(Save.consume(board, file))
	assert(board.lock_left == 0 and board.glue_left == 0 and board.reward_height_mark == 1)
	assert(board.stackable_objects[0].freeze and not board.stackable_objects[1].freeze)
	assert(board.stackable_objects[0] in board.stackable_objects[1].get_meta("glue_targets", []))
	assert(board.stackable_objects[0].has_meta("tower_gray"))
	assert(gray_meshes(board.stackable_objects[0].downloaded_model) > 0)
	board.queue_free()
	await process_frame
	if "--only" in OS.get_cmdline_user_args():
		await ground_glue(1)
		print("Infinite powers passed")
		quit()
		return
	await ground_glue(1)
	await ground_glue(2)
	await undo_powers()
	print("Infinite powers passed")
	quit()


func ground_glue(version: int) -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = version
	board.placement_checks_enabled = false
	board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	board.run.upcoming = board.run.current.duplicate(true)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	assert(board._toggle_glue())
	assert(board.glue_armed)
	assert(board._toggle_glue())
	assert(not board.glue_armed and board.glue_left == 1)
	assert(board._toggle_glue())
	var armed_path := "user://powers-armed-%d.run" % version
	assert(Save.write(board, armed_path))
	board.queue_free()
	await process_frame
	board = Game.instantiate()
	root.add_child(board)
	board.run.variant = version
	assert(Save.consume(board, armed_path))
	assert(board.glue_armed and board.glue_left == 1)
	var piece = board.current_stackable
	piece.global_position = Vector3(0, 3, 0)
	piece.sync_manual_transform()
	board._request_drop()
	assert(board.glue_left == 0 and piece.has_meta("glue_pending"))
	var path := "user://powers-flight-%d.run" % version
	assert(Save.write(board, path))
	var saved := Save.read(path)
	assert(saved.glue_left == 0 and saved.bodies[0].glue_pending)
	board.queue_free()
	await process_frame
	board = Game.instantiate()
	root.add_child(board)
	board.run.variant = version
	assert(Save.consume(board, path))
	piece = board.current_stackable
	assert(piece.has_meta("glue_pending") and board.glue_left == 0)
	for i in 360:
		await physics_frame
		if board.run.count == 1: break
	assert(board.run.count == 1 and not piece.freeze and board.get_node("Ground") in piece.get_meta("glue_targets", []))
	assert(not board.game_over)
	# The tower lock also freezes a subsequent, still-dynamic piece in V1 and V2.
	board.placement_checks_enabled = false
	var next = board.current_stackable
	next.global_position = Vector3(0, 6, 0)
	next.sync_manual_transform()
	board._request_drop()
	for i in 480:
		await physics_frame
		if board.run.count == 2: break
	assert(board.run.count == 2 and not next.freeze)
	assert(board._lock_tower() and piece.freeze and next.freeze)
	assert(board.lock_left == 0 and not board._lock_tower())
	board.queue_free()
	await process_frame


func undo_powers() -> void:
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app.infinite_menu.variant = 1
	var board = app._replace_game(false, "infinite")
	board.placement_checks_enabled = false
	board.undo_slot = "user://power-undo-test-%d.run" % OS.get_process_id()
	board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	board.run.upcoming = board.run.current.duplicate(true)
	board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
	var foundation = board.current_stackable
	foundation.global_position = Vector3(0,2,0)
	foundation.sync_manual_transform()
	board._request_drop()
	for i in 360:
		await physics_frame
		if board.run.count == 1: break
	assert(board.run.count == 1 and board._lock_tower())
	assert(board._toggle_glue())
	var held = board.current_stackable
	held.global_position = Vector3(0, 7, 0)
	held.sync_manual_transform()
	board._request_drop()
	assert(board.glue_left == 0 and board.undo_ready)
	board.reward_piece_mark = 2
	board.reward_height_mark = 3
	app._undo_infinite(board)
	var restored = app.get_node("Main")
	assert(restored != board and restored.run.count == 1)
	assert(restored.lock_left == 0 and restored.glue_left == 0 and restored.undo_left == 2)
	assert(not restored.glue_armed and not restored.current_stackable.is_dropped)
	assert(restored.reward_piece_mark == 2 and restored.reward_height_mark == 3)
	assert(restored.stackable_objects[0].freeze and restored.stackable_objects[0].has_meta("power_locked"))
	var audio = app.get_node("AudioManager")
	app._play_game_sfx("milestone")
	assert(audio.sfx_players.any(func(player): return player.stream == audio.fallback_sfx.milestone))
	app._play_game_sfx("power")
	assert(audio.sfx_players.any(func(player): return player.stream == audio.fallback_sfx.power))
	audio.stop_all()
	app.queue_free()
	await process_frame
	await process_frame


func gray_meshes(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		var material = node.material_override
		assert(material is StandardMaterial3D and material.albedo_color.is_equal_approx(Color(0.5, 0.5, 0.5)))
		count += 1
	for child in node.get_children():
		count += gray_meshes(child)
	return count
