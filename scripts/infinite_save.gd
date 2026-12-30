extends RefCounted

const SLOT := "user://infinite.run"
const VERSION := 5
const Tower = preload("res://scripts/infinite_tower.gd")


static func slot(variant: int) -> String:
	var path := "user://infinite-rules2-v%d.run" % variant if variant else SLOT
	return path + ".playtesting" if preload("res://scripts/playtest.gd").restricted() else path


static func allowed(game) -> bool:
	return (game.local_mode == "infinite" and not game.multiplayer_active
		and not game.game_over and is_instance_valid(game.current_stackable)
		and (game.run.variant != 0 or (game.run.count == game.dropped_count
			and not game.current_stackable.is_dropped and game.run.settled(game))))


static func write(game, path := "") -> bool:
	if path.is_empty():
		path = slot(game.run.variant)
	if not allowed(game):
		return false
	var run = game.run
	var bodies := []
	for body in game.stackable_objects:
		if body.is_dropped:
			var entry: Dictionary = run.record(body)
			if body.has_meta("glue_targets"):
				entry.glue_targets = []
				for target in body.get_meta("glue_targets"):
					if not is_instance_valid(target):
						continue
					if target == game.get_node("Ground"):
						entry.glue_targets.append(-1)
					else:
						var index: int = game.stackable_objects.find(target)
						if index >= 0:
							entry.glue_targets.append(index)
			bodies.append(entry)
	var panel = game.get_node("GameHUD/PhysicsPanel/Controls")
	var settings := {"Density":game.density_select.selected,"Rough":panel.get_node("Rough").button_pressed}
	for key in ["Friction","Bounce","LinearDamp","AngularDamp"]:
		settings[key] = panel.get_node(key).value
	var data := {"version":VERSION, "released":game.dropped_count, "pending":game.current_stackable.is_dropped, "variant":run.variant, "floor":run.spawn_floor, "count":run.count, "archived":run.archived,
		"bodies":bodies, "origin_y":run.origin_y, "best":game.best_height, "elite_at":run.elite_at,
		"auto_lock":run.auto_lock, "generation":run.settings,"current":run.current,"upcoming":run.upcoming,
		"piece_history":run.piece_history, "history_complete":run.history_complete, "challenge_pieces":run.challenge_pieces, "challenge_height":run.challenge_height,
		"next_piece":game.current_asset, "held":game.current_stackable.global_transform,
		"undo_left":game.undo_left, "lock_left":game.lock_left, "glue_left":game.glue_left, "glue_armed":game.glue_armed,
		"reward_piece_mark":game.reward_piece_mark, "reward_height_mark":game.reward_height_mark,
		"seed":run.rng.seed, "state":run.rng.state, "settings":settings,
		"yaw":game.camera.current_yaw, "pitch":game.camera.pitch,
		"offset":game.camera.focus_offset, "zoom":game.camera.size}
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return false
	var modes = preload("res://game_modes.gd")
	data.merge(modes.legacy_rules(run.variant) if run.legacy_rules else modes.run_rules(run.variant))
	var payload := var_to_bytes(data)
	file.store_buffer(_digest(payload))
	file.store_buffer(payload)
	file.flush()
	file.close()
	if read(tmp).is_empty():
		return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish()


static func read(path := SLOT) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 32 or _digest(bytes.slice(32)) != bytes.slice(0,32):
		return {}
	var data = bytes_to_var(bytes.slice(32))
	if not data is Dictionary or data.get("version") not in [1, 2, 3, 4, VERSION]:
		return {}
	if not preload("res://game_modes.gd").compatible_rules(data):
		return {}
	if not data.has_all(["count","archived","bodies","next_piece","held","settings","best","origin_y","state","seed","yaw","pitch","offset","zoom"]):
		return {}
	if data.get("variant",0) not in [0,1,2]:
		return {}
	var released: int = data.get("released",data.count)
	if data.count < 0 or released != data.count + int(data.get("pending",false)):
		return {}
	if data.archived.size() + data.bodies.size() != released:
		return {}
	return data


static func consume(game, path := "") -> bool:
	if path.is_empty():
		path = slot(game.run.variant)
	var data := read(path)
	if data.is_empty() or game.multiplayer_active or game.run.variant != data.get("variant",0):
		return false
	# Claim before handing control back. A crash after this point cannot
	# resurrect a used checkpoint. The temporary name is never loaded.
	if DirAccess.rename_absolute(path, path + ".used") != OK:
		return false
	game.undo_left = int(data.get("undo_left", 3))
	game.lock_left = int(data.get("lock_left", 1))
	game.glue_left = int(data.get("glue_left", 1))
	game.glue_armed = game.run.variant == 2 and bool(data.get("glue_armed", false))
	game.reward_piece_mark = int(data.get("reward_piece_mark", floori(data.count / 10.0)))
	game.reward_height_mark = int(data.get("reward_height_mark", floori(data.best / 1000.0)))
	game.local_mode = "infinite"
	game.dropped_count = data.get("released",data.count)
	game.best_height = data.best
	var run = game.run
	run.legacy_rules = preload("res://game_modes.gd").compatible_legacy(data)
	run.archived = data.archived
	run.auto_lock = bool(data.get("auto_lock", false))
	run.settings = data.get("generation",run.settings)
	run.piece_history = data.get("piece_history", [])
	run.history_complete = bool(data.get("history_complete", data.has("piece_history") or int(data.get("released", data.count)) == 0))
	run.challenge_pieces = data.get("challenge_pieces", [])
	run.challenge_height = int(data.get("challenge_height", 0))
	run.current = data.get("current",{})
	run.upcoming = data.get("upcoming",{})
	run.origin_y = data.origin_y
	run.rng.seed = data.seed
	run.rng.state = data.state
	game.get_node("Ground").position.y = -run.origin_y
	for entry in data.bodies:
		if data.version == 1:
			# Legacy slots stored the old hidden damping on every piece.
			entry.angular = Tower.ANGULAR
			entry.linear = Tower.LINEAR
		run.restore_body(game,entry)
	for i in data.bodies.size():
		var targets: Array = []
		for index in data.bodies[i].get("glue_targets", []):
			if index == -1:
				targets.append(game.get_node("Ground"))
			elif index >= 0 and index < game.stackable_objects.size():
				targets.append(game.stackable_objects[index])
		if not targets.is_empty():
			game._attach_glue(game.stackable_objects[i], targets)
	run.elite_at = data.get("elite_at", 0)
	if run.variant and data.version >= 4:
		run.count = data.count
		game.anchored_top = -float(run.origin_y)
		var prefix := true
		for piece in game.stackable_objects:
			if piece.freeze:
				if prefix:
					game.anchored_count += 1
				game.anchored_top = maxf(game.anchored_top, piece.get_world_top_y())
			else:
				prefix = false
				if piece.sleeping:
					piece.load_pose = piece.global_transform
					piece.restore_until = Engine.get_physics_frames() + 2
	else:
		run.settle(game, data.count)
		run.restore_sleep(game)
	game.start_local_game("infinite", 0, 0, [data.next_piece], "", true)
	# Preparing the placeholder samples a new tilt and offset. Resume the
	# original draw stream and the saved movement limit.
	run.rng.state = data.state
	if data.version < 5 and run.variant:
		var previous_band: int = game.Draw.band_of(run.current,run.settings) if not run.current.is_empty() else -1
		run.upcoming = game.Draw.draw(run.rng,run.settings,false,previous_band)
		game._preview_draw()
	run.spawn_floor = data.get("floor", run.spawn_floor)
	var controls = game.get_node("GameHUD/PhysicsPanel/Controls")
	if not preload("res://scripts/playtest.gd").restricted():
		game.density_select.select(data.settings.Density)
		controls.get_node("Rough").button_pressed = data.settings.Rough
		for key in ["Friction","Bounce","LinearDamp","AngularDamp"]:
			controls.get_node(key).value = data.settings[key]
	game._apply_active_piece_physics()
	if data.get("pending",false):
		game.stackable_objects.pop_back().queue_free()
		game.current_stackable = game.stackable_objects.back()
		if game.current_stackable.has_meta("glue_pending"):
			game._set_glue_visual(game.current_stackable, true)
	else:
		game.current_stackable.global_transform = data.held
		game.current_stackable.sync_manual_transform()
	game._refresh_solo_piece_name()
	game.camera.current_yaw = data.yaw
	game.camera.target_yaw = data.yaw
	game.camera.pitch = data.pitch
	game.camera.size = data.zoom
	game.camera.set_focus_target(game.current_stackable)
	game.camera.focus_offset = data.offset
	# Legacy piece-limited saves may already exceed the metre limit.
	if data.best >= Tower.CAP_CM:
		game._confirm_solo_height(data.best)
	DirAccess.remove_absolute(path + ".used")
	return true
