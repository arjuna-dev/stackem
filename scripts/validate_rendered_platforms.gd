extends SceneTree
const Modes = preload("res://game_modes.gd")
const Levels = preload("res://game_levels.gd")
const Game = preload("res://main.tscn")
var failures := 0
var output := OS.get_environment("STACKEM_CAPTURE")

class Room:
	var phase := "loading"
	var pid := "a"
	var mode := ""
	func send(_packet):
		pass

func _initialize():
	seed(1337)
	if OS.get_environment("STACKEM_TEST_PROFILE") != OS.get_user_data_dir().get_file() or output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Requires an isolated rendered profile")
		quit(1)
		return
	create_timer(110).timeout.connect(func(): quit(1))
	run.call_deferred()

func player(id: String, name: String) -> Dictionary:
	return {"id":id,"name":name,"avatar":"orange","height":0,"peak":0,"best_count":0,"count":0,"fallen":0,"lives":3}

func multiplayer(game, mode: String):
	game.network_round = true
	var room := Room.new()
	room.mode = "coop" if mode == "coop_high_rise" else mode
	var me := player("a", "Player 1")
	var state := {"players":[me,player("b","Player 2")],"seed":197,"turn":"a","order":["native:Cube","native:Cylinder","native:Sphere"],"seconds":60,"settled_count":0,"best":0}
	if mode in ["height","pieces"]:
		game.terrain = preload("res://frontend/multiplayer/race_board.gd").new()
		game.add_child(game.terrain)
		game.terrain.begin(game,room,state)
	else:
		game.shared_mode_id = "coop_stack_forge" if mode == "coop" else mode
		game.set_ground_avatar("orange")
		if room.mode == "coop":
			game.run.variant = 1 if mode == "coop_high_rise" else 2
			game.run.current = recipe()
		game.begin_shared([], "native:Cube", true, room, room.mode == "coop", 0)
	var hud = preload("res://frontend/multiplayer/round_hud.gd").new()
	hud.setup(game, room)
	hud.refresh(state, me)
	return room

func recipe():
	return {"shape":"Cube","scale":Vector3.ONE,"size":1.0,"basis":Basis.IDENTITY,"angle":0.0,"band":2}

func capture(game, tag: String, position: Vector3, size: Vector2):
	for i in 5:
		await process_frame
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	assert(image and not image.is_empty())
	assert(image.save_png(output.path_join(tag + ".png")) == OK)
	var points := []
	var remote := tag.ends_with("-overview")
	var camera = game.get_viewport().get_camera_3d()
	if remote:
		var remote_center: Vector3 = game.terrain.view.centers.b + Vector3.UP * 0.32
		print("REMOTE ", tag, " ", camera.unproject_position(remote_center))
	if game.mode_25d_enabled:
		var top: Vector2 = camera.unproject_position(position)
		var half: Vector2 = camera.unproject_position(position + Vector3.RIGHT * size.x * 0.40)
		points.append(Vector2(half.x,top.y+1.0))
		points.append(Vector2(2*top.x-half.x,top.y+9.0))
	else:
		for x in [-0.45,0.45]:
			for z in [-0.45,0.45]:
				points.append(game.get_viewport().get_camera_3d().unproject_position(position + Vector3(x * size.x,0,z * size.y)))
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var visible := bounds.intersection(Rect2(Vector2.ZERO, Vector2(image.get_size())))
	var samples := 0
	var luminance := 0.0
	var bright := 0
	var white := 0
	var clipped := 0
	for x in range(int(visible.position.x), int(visible.end.x),2):
		for y in range(int(visible.position.y), int(visible.end.y),2):
			var color := image.get_pixel(x,y)
			samples += 1
			luminance += color.get_luminance()
			if color.get_luminance() > 0.74:
				bright += 1
			if minf(color.r,minf(color.g,color.b)) > 0.72:
				white += 1
			if minf(color.r,minf(color.g,color.b)) > 0.995:
				clipped += 1
	if samples > 0 and (bright == 0 or clipped == samples):
		push_error("Dark or completely clipped platform in " + tag)
		failures += 1
	print("PAD ",JSON.stringify({"tag":tag,"center":[visible.get_center().x,visible.get_center().y],"size":[visible.size.x,visible.size.y],"bright":bright,"white":white,"clipped":clipped,"samples":samples,"mean":luminance/maxi(1,samples)}))

func run():
	print("RENDERER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_current_rendering_driver_name())
	var inventory = root.get_node("Cosmetics")
	var modes := ["high_rise","stack_forge",Modes.FREE_STACK,Modes.FREE_STACK_25D,Modes.NATIVE_SANDBOX,"legacy"]
	modes.append_array(Modes.online_mode_ids())
	for level in Levels.LEVELS:
		modes.append(level.id)
	for theme in ["default","cosmic_obsidian"]:
		inventory.equipped.theme = theme
		for mode in modes:
			var game = Game.instantiate()
			root.add_child(game)
			var room
			var center := Vector3.ZERO
			var size := Vector2.ZERO
			if mode in Modes.online_mode_ids():
				room = multiplayer(game,mode)
			elif mode in ["high_rise","stack_forge","legacy"]:
				game.run.variant = ["legacy","high_rise","stack_forge"].find(mode)
				game.run.rng.seed = 1337
				game.run.current = recipe()
				game.run.challenge_pieces.append(recipe())
				game.start_local_game("infinite",0,0,["native:Cube"],"", true)
			elif mode in [Modes.FREE_STACK,Modes.FREE_STACK_25D,Modes.NATIVE_SANDBOX]:
				game.start_local_game(mode,0,0,["native:Cube","native:Cylinder"])
			else:
				var index := Levels.LEVELS.find_custom(func(item): return item.id == mode)
				var level = Levels.level(index)
				game.start_local_game("campaign",0,index+1,level.pieces,level.name)
			if game.terrain:
				if game.terrain.pads.size():
					var pad = game.terrain.pads[0]
					center = pad.global_position + Vector3.UP * 0.16
					var box: Vector3 = pad.get_child(0).shape.size
					size = Vector2(box.x,box.z)
			else:
				size = game.get_node("Ground/MeshInstance3D").material_override.get_shader_parameter("inner_size")
				if size.x <= 0:
					push_error("Missing stacking area: " + mode)
			await capture(game, theme + "-" + mode, center, size)
			if mode in ["pieces","height"]:
				game.terrain.view.toggle()
				await capture(game, theme + "-" + mode + "-overview", center, size)
			if mode == "stack_forge":
				game.camera.pitch = -20
				game.camera.size = 52
				game.camera.current_yaw = 20
				game.camera.target_yaw = 20
				game.camera._update_camera()
				await capture(game,theme + "-rim-before",center,size)
				await create_timer(1.5).timeout
				await capture(game,theme + "-rim-after",center,size)
			game.queue_free()
			await process_frame
	if failures:
		quit(1)
		return
	print("PLATFORM RENDERS COMPLETE")
	quit()
