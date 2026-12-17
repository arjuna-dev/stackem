extends SceneTree

const Game = preload("res://main.tscn")
const Levels = preload("res://game_levels.gd")
var failed = false


func _initialize() -> void:
	run.call_deferred()


func check(ok, message) -> void:
	if not ok:
		failed = true
		push_error(message)


func run() -> void:
	for index in 5:
		var level = Levels.level(index)
		var game = Game.instantiate()
		root.add_child(game)
		game.start_local_game("campaign", level.target_cm, index + 1, level.pieces, level.name)
		for i in 60:
			await physics_frame
		check(not game.game_over and game.terrain.waiting.size() == level.pieces.size(), "Idle terrain")
		var center = level.zones[0]
		for id in ["Cube","Rectangular slab","Octagonal prism","Cylinder","Hexagonal prism","Brick","Beam"]:
			var piece = null
			for candidate in game.terrain.waiting:
				if candidate.piece_name == id:
					piece = candidate
					break
			if not piece:
				continue
			check(piece.transform_gizmo == null,"Mouse handles must be off")
			var event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = game.camera.unproject_position(piece.position)
			event.pressed = true
			game._unhandled_input(event)
			check(game.current_stackable == piece, "Cannot click " + id)
			if game.current_stackable != piece:
				break
			var tr = piece.global_transform
			tr.origin = Vector3(center.x,0,center.y)
			piece.apply_manual_transform(tr)
			game._request_drop()
			for i in 500:
				await physics_frame
				if not game.terrain.busy or game.game_over:
					break
			if game.campaign_completed or game.game_over:
				break
		print("Level ",index+1,"  cleared ",game.campaign_completed,"  height ",game.get_tower_height_cm()-32)
		check(game.campaign_completed, "Target not reached")
		game.queue_free()
		await process_frame
	var game = Game.instantiate()
	game.mouse_controls = true
	root.add_child(game)
	game.start_local_game("campaign",300,1,Levels.level(0).pieces)
	await physics_frame
	game.terrain.select(game.terrain.waiting.keys()[0])
	check(game.current_stackable.transform_gizmo.visible, "Settings must enable handles")
	game._request_drop()
	for i in 120:
		await physics_frame
	check(game.game_over, "First release outside base must lose")
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
