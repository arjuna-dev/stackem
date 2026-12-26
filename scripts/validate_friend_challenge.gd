extends SceneTree

const Challenge = preload("res://scripts/friend_challenge.gd")
const Save = preload("res://scripts/infinite_save.gd")
const Game = preload("res://main.tscn")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var pieces := [{"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}, {"shape":"Cube", "size":0.8, "scale":Vector3(0.8,0.9,1.0), "angle":1.0, "basis":Basis.IDENTITY, "band":1}]
	var code: String = Challenge.encode(pieces, 1234, 1)
	var locked_code: String = Challenge.encode(pieces, 1234, 1, true)
	assert(Challenge.decode(locked_code).get("auto_lock", false), "Challenge must preserve auto-lock")
	var parsed: Dictionary = Challenge.decode(code)
	assert(parsed.get("pieces") == pieces and parsed.get("height") == 1234 and parsed.get("variant") == 1)
	var future := parsed.duplicate(true)
	future.rules_version = 999
	assert(Challenge.decode(Challenge.PREFIX + Marshalls.raw_to_base64(var_to_bytes(future))).is_empty(), "Future challenge must be rejected")
	var legacy := parsed.duplicate(true)
	legacy.erase("rules_version")
	legacy.erase("mode_id")
	assert(Challenge.decode(Challenge.PREFIX + Marshalls.raw_to_base64(var_to_bytes(legacy))).pieces == pieces)
	assert(Challenge.decode("not a challenge").is_empty())
	assert(Challenge.encode([], 5, 1).is_empty())
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.run.challenge_pieces = pieces.duplicate(true)
	board.run.challenge_height = 1234
	board.practice_run = true
	board.start_local_game("infinite", 0, 0, ["native:Cube"])
	assert(board.run.current == pieces[0] and board.run.upcoming == pieces[1])
	board.current_stackable.global_position = Vector3(0,2,0)
	board.current_stackable.sync_manual_transform()
	board._request_drop()
	for i in 480:
		await physics_frame
		if board.run.count == 1 and board.run.current == pieces[1]: break
	assert(board.run.piece_history == [pieces[0]])
	assert(board.run.current == pieces[1])
	var save_path := "user://challenge-validation.run"
	assert(Save.write(board, save_path))
	var saved := Save.read(save_path)
	assert(saved.piece_history == [pieces[0]] and saved.challenge_pieces == pieces and saved.challenge_height == 1234)
	board.queue_free()
	await process_frame
	board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	assert(Save.consume(board, save_path))
	assert(board.run.current == pieces[1] and board.run.piece_history == [pieces[0]] and board.run.challenge_pieces == pieces)
	assert(not board.has_method("_swap_piece"))
	assert(board.run.current == pieces[1], "Challenge pieces cannot be swapped")
	board.current_stackable.global_position = Vector3(0,6,0)
	board.current_stackable.sync_manual_transform()
	board._request_drop()
	for i in 600:
		await physics_frame
		if board.game_over: break
	assert(board.game_over and board.run.piece_history == pieces)
	assert(board.get_node("GameHUD/ResultPanel/Content/Title").text == "Challenge complete")
	board.queue_free()
	await process_frame
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = preload("res://scripts/validate_infinite_live.gd").MemoryArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app._enter_game("")
	app.start_friend_challenge(parsed)
	await process_frame
	await process_frame
	var launched = app.get_node("Main")
	assert(launched.run.challenge_pieces == pieces and launched.run.current == pieces[0] and launched.practice_run)
	app.restart_attempt(launched)
	await process_frame
	await process_frame
	assert(app.get_node("Main").run.challenge_pieces == pieces, "Retry should use the same challenge")
	app.queue_free()
	await process_frame
	print("Friend challenge codec passed")
	quit()
