extends Node

const Save = preload("res://scripts/infinite_save.gd")
const KEEP_CHECKPOINTS := 32
const SAMPLE_INTERVAL := 0.2

var game
var folder := ""
var log_path := ""
var manifest_path := ""
var started_at := ""
var log_file: FileAccess
var entries: Array = []
var elapsed := 0.0
var next_sample := 0.0
var post_end_seconds := -1.0
var support := {}
var previous_velocity := {}
var peaks := {}


func begin(board, root_path: String) -> void:
	game = board
	var stamp := "%d-%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id(), Time.get_ticks_usec()]
	folder = root_path.path_join(stamp)
	manifest_path = root_path.path_join("recent.json")
	started_at = Time.get_datetime_string_from_system()
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		push_warning("Could not create the diagnostics folder.")
		return
	log_path = folder.path_join("events.jsonl")
	log_file = FileAccess.open(log_path, FileAccess.WRITE)
	if not log_file:
		push_warning("Could not open the diagnostics log.")
		return
	for index in game.stackable_objects.size():
		game.stackable_objects[index].set_meta("diagnostic_number", game.run.archived.size() + index + 1)
	var params := {}
	var space: RID = game.get_world_3d().space
	for key in game.run.SOLVER:
		params[str(key)] = PhysicsServer3D.space_get_param(space, key)
	write_event("run_start", {
		"variant": game.run.variant, "seed": str(game.run.rng.seed),
		"started_at":started_at, "practice":game.practice_run,
		"rng_state": str(game.run.rng.state), "physics_hz": Engine.physics_ticks_per_second,
		"physics_backend": ProjectSettings.get_setting("physics/3d/physics_engine", "DEFAULT"),
		"engine": Engine.get_version_info().string, "solver": params,
		"gravity": ProjectSettings.get_setting("physics/3d/default_gravity"),
		"generation": game.run.settings, "archived_count": game.run.archived.size(),
		"contact_point_coordinates": "Godot PhysicsDirectBodyState3D local and collider positions",
		"checkpoint_limit": KEEP_CHECKPOINTS, "sample_interval_s": SAMPLE_INTERVAL
	})
	print("[Stack'em] Diagnostics: ", ProjectSettings.globalize_path(folder))


func _vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _orientation(value: Basis) -> Array:
	var q := value.get_rotation_quaternion()
	return [q.x, q.y, q.z, q.w]


func _json_value(value):
	if value is Vector3:
		return _vector(value)
	if value is Quaternion:
		return [value.x, value.y, value.z, value.w]
	if value is Basis:
		return _orientation(value)
	if value is Transform3D:
		return {"position":_vector(value.origin), "orientation":_orientation(value.basis)}
	if value is Dictionary:
		var converted := {}
		for key in value:
			converted[str(key)] = _json_value(value[key])
		return converted
	if value is Array:
		var converted := []
		for item in value:
			converted.append(_json_value(item))
		return converted
	return value


func _body(piece) -> Dictionary:
	var result := {
		"piece_number": int(piece.get_meta("diagnostic_number", 0)),
		"instance_id": piece.get_instance_id(), "shape": piece.piece_name,
		"position": _vector(piece.global_position), "basis": _orientation(piece.global_basis),
		"linear_velocity": _vector(piece.linear_velocity), "angular_velocity": _vector(piece.angular_velocity),
		"mass": piece.mass, "center_of_mass": _vector(piece.center_of_mass),
		"sleeping": piece.sleeping, "frozen": piece.freeze, "credited": piece.credited,
		"foundation": piece.foundation, "ccd": piece.continuous_cd,
		"supported": support.has(piece.get_instance_id()),
		"linear_damp": piece.linear_damp, "angular_damp": piece.angular_damp,
		"gravity_scale": piece.gravity_scale, "contacts": []
	}
	if piece.physics_material_override:
		result["friction"] = piece.physics_material_override.friction
		result["bounce"] = piece.physics_material_override.bounce
		result["rough"] = piece.physics_material_override.rough
	if piece.downloaded_model and piece.downloaded_model.has_meta("recipe"):
		var recipe: Dictionary = piece.downloaded_model.get_meta("recipe")
		result["recipe"] = {
			"shape": recipe.get("shape", piece.piece_name),
			"size": recipe.get("size", 1.0), "scale": _vector(recipe.get("scale", Vector3.ONE)),
			"angle": recipe.get("angle", 0.0)
		}
	var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	if state and piece.is_dropped:
		for i in state.get_contact_count():
			var collider = instance_from_id(state.get_contact_collider_id(i))
			var label := str(collider.name) if is_instance_valid(collider) else "unknown"
			if is_instance_valid(collider) and collider.get("piece_name") != null:
				label = str(collider.piece_name)
			result.contacts.append({
				"other": label, "other_id": state.get_contact_collider_id(i),
				"self_shape": state.get_contact_local_shape(i),
				"other_shape": state.get_contact_collider_shape(i),
				"local_position": _vector(state.get_contact_local_position(i)),
				"collider_position": _vector(state.get_contact_collider_position(i)),
				"local_normal": _vector(state.get_contact_local_normal(i)),
				"impulse": _vector(state.get_contact_impulse(i))
			})
	return result


func capture_drop(piece) -> void:
	if not log_file:
		return
	var number: int = game.dropped_count + 1
	piece.set_meta("diagnostic_number", number)
	var path := folder.path_join("drop-%06d.run" % number)
	var captured := Save.write(game, path)
	var details := _body(piece)
	details["phase"] = "before_release"
	details["checkpoint"] = path if captured else ""
	write_event("release", details)
	if not captured:
		return
	var entry := {"piece_number": number, "shape":piece.piece_name, "path":path, "started_at":started_at}
	entries.append(entry)
	if entries.size() > KEEP_CHECKPOINTS:
		var old: Dictionary = entries.pop_front()
		DirAccess.remove_absolute(str(old.path))
	var history: Array = recent(manifest_path.get_base_dir()).get("entries", [])
	var kept := []
	for previous in history:
		if previous is Dictionary and previous.get("path", "") != path and FileAccess.file_exists(str(previous.get("path", ""))):
			kept.append(previous)
	kept.append(entry)
	while kept.size() > 64:
		kept.pop_front()
	var temporary := manifest_path + ".tmp"
	var manifest := FileAccess.open(temporary, FileAccess.WRITE)
	if manifest:
		manifest.store_string(JSON.stringify({"version":1, "folder":folder, "log_path":log_path, "entries":kept}))
		manifest.flush()
		manifest.close()
		if DirAccess.rename_absolute(temporary, manifest_path) != OK:
			push_warning("Could not update the recent drop list.")


func spawned(piece, number: int) -> void:
	piece.set_meta("diagnostic_number", number)
	write_event("spawn", _body(piece))


func released(piece) -> void:
	write_event("release_committed", _body(piece))


func write_event(event_name: String, values: Dictionary) -> void:
	if not log_file:
		return
	log_file.store_line(JSON.stringify({"event":event_name, "time_s":snappedf(elapsed, 0.001),
		"physics_frame":Engine.get_physics_frames(), "data":_json_value(values)}))
	log_file.flush()


func landed(piece) -> void:
	write_event("landed", _body(piece))


func lost(piece, reason: String, collider = null, contact_position = null) -> void:
	write_event("loss", {"reason":reason, "piece":_body(piece) if is_instance_valid(piece) else {},
		"collider":str(collider.get_path()) if is_instance_valid(collider) else "",
		"contact_position":contact_position, "height_cm":game.best_height, "pieces":game.run.count})
	post_end_seconds = 5.0


func completed() -> void:
	write_event("complete", {"height_cm":game.best_height, "pieces":game.run.count})
	post_end_seconds = 5.0


func observe_support(supported: Dictionary) -> void:
	support.clear()
	for piece in supported:
		if is_instance_valid(piece):
			support[piece.get_instance_id()] = true


func _observe_tick(piece, delta: float) -> void:
	var id: int = piece.get_instance_id()
	var velocity: Vector3 = piece.linear_velocity
	var prior: Vector3 = previous_velocity.get(id, velocity)
	var interval: Dictionary = peaks.get(id, {"max_speed":0.0, "max_spin":0.0,
		"max_acceleration":0.0, "vertical_reversals":0, "max_contact_impulse":0.0,
		"contact_ticks":0, "supported_ticks":0, "ticks":0})
	interval.max_speed = maxf(interval.max_speed, velocity.length())
	interval.max_spin = maxf(interval.max_spin, piece.angular_velocity.length())
	interval.max_acceleration = maxf(interval.max_acceleration, (velocity - prior).length() / maxf(delta, 0.000001))
	if (prior.y < -0.05 and velocity.y > 0.05) or (prior.y > 0.05 and velocity.y < -0.05):
		interval.vertical_reversals += 1
	interval.ticks += 1
	if support.has(id):
		interval.supported_ticks += 1
	var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	if state and state.get_contact_count() > 0:
		interval.contact_ticks += 1
		for i in state.get_contact_count():
			interval.max_contact_impulse = maxf(interval.max_contact_impulse, state.get_contact_impulse(i).length())
	previous_velocity[id] = velocity
	peaks[id] = interval


func _physics_process(delta: float) -> void:
	if not log_file or not is_instance_valid(game) or get_tree().paused:
		return
	if post_end_seconds >= 0.0:
		post_end_seconds -= delta
		if post_end_seconds <= 0.0:
			log_file.close()
			log_file = null
			return
	elapsed += delta
	for piece in game.stackable_objects:
		if is_instance_valid(piece) and piece.is_dropped and not piece.freeze and not piece.sleeping:
			_observe_tick(piece, delta)
	if elapsed < next_sample:
		return
	next_sample = elapsed + SAMPLE_INTERVAL
	var bodies := []
	# Include every moving body, plus the last 24 stationary bodies.
	var first: int = maxi(0, game.stackable_objects.size() - 24)
	for index in game.stackable_objects.size():
		var piece = game.stackable_objects[index]
		if not is_instance_valid(piece) or not piece.is_dropped:
			continue
		if index < first and (piece.freeze or piece.sleeping):
			continue
		var row := _body(piece)
		row["interval"] = peaks.get(piece.get_instance_id(), {})
		bodies.append(row)
	peaks.clear()
	for id in previous_velocity.keys():
		if not is_instance_id_valid(id):
			previous_velocity.erase(id)
	if not bodies.is_empty():
		write_event("sample", {"pieces":game.run.count, "height_cm":game.get_tower_height_cm(), "origin_y":game.run.origin_y,
			"total_bodies":game.stackable_objects.size(), "bodies":bodies})


func flush() -> void:
	if log_file:
		log_file.flush()


static func recent(root_path := "user://diagnostics") -> Dictionary:
	var path := root_path.path_join("recent.json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary and parsed.get("entries") is Array else {}
