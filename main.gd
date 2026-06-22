extends Node3D

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const BASE_URL = "https://storage.googleapis.com/stackable-objects"
var asset_index = 0
var current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]

var current_stackable = null
var stackable_scene = preload("res://obj_x.tscn")
@onready var drop_button = $MobileUI/DropButton 
@onready var start_button = $StartButton
@onready var camera = $CameraPivot/Camera3D
@onready var controls_label = $DesktopUI/ControlsLabel
const SAVE_PATH_PREFIX = "user://downloaded_model"
const FALL_CLEANUP_Y = -30.0

var asset_scene_cache: Dictionary = {}
var stackable_objects: Array[RigidBody3D] = []
var multiplayer_controller = null
var multiplayer_active = false
var multiplayer_sequence_index = 0

func _ready():
	await get_tree().process_frame 
	start_button.connect("pressed", self._on_start_button_pressed)
	camera.control_mode_changed.connect(_on_control_mode_changed)
	print("Object queue initialized: ", AVAILABLE_OBJECTS.OBJECTS)
	print("Cloud storage base URL: ", BASE_URL)
	if AVAILABLE_OBJECTS.OBJECTS.is_empty():
		push_error("No objects configured in the queue.")
	if !OS.has_feature("mobile"):
		$MobileUI.visible = false
	else:
		$DesktopUI.visible = false

func get_save_path(asset_name: String) -> String:
	return "%s.%s" % [SAVE_PATH_PREFIX, asset_name.get_extension().to_lower()]

func attach_downloaded_model(model: Node) -> void:
	if not current_stackable or not current_stackable.is_inside_tree():
		push_error("Downloaded asset is ready, but the current stackable object is not available")
		if model and model.is_inside_tree():
			model.queue_free()
		return

	if model is Node3D:
		model.position = Vector3.ZERO

	current_stackable.set_downloaded_model(model)
	print("Remote asset attached: asset=%s root=%s children=%d" % [
		current_asset,
		model.get_class(),
		model.get_child_count(),
	])

func load_downloaded_glb(body: PackedByteArray, asset_name: String) -> void:
	var gltf = GLTFDocument.new()
	var gltf_state = GLTFState.new()
	var err = gltf.append_from_buffer(body, "", gltf_state, 8)

	if err != OK:
		push_error("GLB parse failed for %s. Godot error: %s" % [
			asset_name,
			error_string(err),
		])
		return

	var generated_scene = gltf.generate_scene(gltf_state)
	if generated_scene == null:
		push_error("GLB scene generation failed for %s" % asset_name)
		return

	var packed_scene = PackedScene.new()
	if packed_scene.pack(generated_scene) == OK:
		asset_scene_cache[asset_name] = packed_scene
	attach_downloaded_model(generated_scene)

func load_downloaded_scene(save_path: String) -> void:
	var loaded_scene = load(save_path)
	if loaded_scene == null:
		push_error("Godot could not load the downloaded asset as a scene: %s" % save_path)
		return

	var instance = loaded_scene.instantiate()
	attach_downloaded_model(instance)

func create_stackable_object():
	print("create_stackable_object called")
	var new_object = stackable_scene.instantiate()
	new_object.set_camera(camera)
	new_object.set_editor_navigation_enabled(camera.editor_navigation_enabled)
	new_object.set_server_drop_authority(multiplayer_active)
	new_object.set_input_enabled(not multiplayer_active)
	new_object.multiplayer_piece_index = multiplayer_sequence_index
	add_child(new_object)
	stackable_objects.append(new_object)
	return new_object

func find_node_by_type(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for child in node.get_children():
		var found = find_node_by_type(child, type)
		if found:
			return found
	return null

func download_remote_asset():
	if asset_scene_cache.has(current_asset):
		print("Using cached queue asset: ", current_asset)
		attach_downloaded_model(asset_scene_cache[current_asset].instantiate())
		return

	var requested_asset = current_asset
	var asset_url = BASE_URL + "/" + current_asset
	print("Downloading queue item %d/%d: %s" % [
		asset_index + 1,
		AVAILABLE_OBJECTS.OBJECTS.size(),
		asset_url,
	])
	var http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(
		_on_download_complete.bind(http_request, requested_asset)
	)
	
	var error = http_request.request(asset_url)
	if error != OK:
		push_error("Could not start download for %s. Godot error: %s" % [
			asset_url,
			error_string(error),
		])
		http_request.queue_free()

func _on_download_complete(
	result,
	response_code,
	headers,
	body,
	http_request: HTTPRequest,
	asset_name: String
):
	http_request.queue_free()
	var asset_url = BASE_URL + "/" + asset_name
	var save_path = get_save_path(asset_name)
	print("Download completed: url=%s result=%s status=%d bytes=%d" % [
		asset_url,
		error_string(result),
		response_code,
		body.size(),
	])

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var response_text = body.get_string_from_utf8()
		push_error("Asset download failed: url=%s result=%s status=%d response=%s" % [
			asset_url,
			error_string(result),
			response_code,
			response_text,
		])
		return

	# Save file locally
	var file = FileAccess.open(save_path, FileAccess.WRITE)
	if not file:
		print("Failed to open file for writing!")
		return
	
	file.store_buffer(body)
	file.close()

	# Confirm file exists
	if not FileAccess.file_exists(save_path):
		print("File was not saved correctly!")
		return

	print("Asset saved successfully: path=%s bytes=%d" % [save_path, body.size()])

	match asset_name.get_extension().to_lower():
		"tscn":
			load_downloaded_scene(save_path)
		"glb":
			load_downloaded_glb(body, asset_name)
		_:
			push_error("Unsupported asset format for queue item: %s" % asset_name)

func _on_start_button_pressed() -> void:
	print("_on_start_button_pressed invoked")
	start_button.hide()
	if not current_stackable:
		current_stackable = create_stackable_object()
		var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
		if not drop_button.is_connected("pressed", drop_callable):
			drop_button.connect("pressed", drop_callable)
		# Use Callable correctly to connect the dropped signal.
		current_stackable.connect("dropped", Callable(self, "_on_object_dropped"))
	download_remote_asset()

func set_multiplayer_controller(controller) -> void:
	multiplayer_controller = controller
	multiplayer_active = controller != null
	start_button.hide()
	if not current_stackable:
		current_stackable = create_stackable_object()
		_connect_current_stackable()
		download_remote_asset()

func set_multiplayer_piece_index(index: int) -> void:
	multiplayer_sequence_index = index
	asset_index = posmod(index, AVAILABLE_OBJECTS.OBJECTS.size())
	current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]

func set_multiplayer_asset(selected_asset_index: int, sequence_index: int) -> void:
	multiplayer_sequence_index = sequence_index
	asset_index = posmod(selected_asset_index, AVAILABLE_OBJECTS.OBJECTS.size())
	current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]
	if (
		current_stackable
		and is_instance_valid(current_stackable)
		and not current_stackable.is_dropped
	):
		var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
		if drop_button.is_connected("pressed", drop_callable):
			drop_button.disconnect("pressed", drop_callable)
		stackable_objects.erase(current_stackable)
		current_stackable.queue_free()
	current_stackable = create_stackable_object()
	_connect_current_stackable()
	download_remote_asset()

func set_multiplayer_turn_enabled(enabled: bool) -> void:
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable.set_input_enabled(enabled)

func request_local_drop() -> void:
	if multiplayer_controller and current_stackable:
		multiplayer_controller.request_local_drop(
			current_stackable.multiplayer_piece_index,
			asset_index,
			current_stackable.global_transform
		)

func apply_authoritative_drop(payload: Dictionary) -> void:
	if payload.get("timed_out", false):
		if current_stackable and is_instance_valid(current_stackable):
			stackable_objects.erase(current_stackable)
			current_stackable.queue_free()
		await _advance_to_multiplayer_piece(
			int(payload.get("piece_index", multiplayer_sequence_index)) + 1
		)
		return
	var accepted_asset_index = int(payload.get(
		"asset_index",
		posmod(int(payload.get("piece_index", 0)), AVAILABLE_OBJECTS.OBJECTS.size())
	))
	if asset_index != accepted_asset_index:
		set_multiplayer_asset(
			accepted_asset_index,
			int(payload.get("piece_index", multiplayer_sequence_index))
		)
		for _frame in range(600):
			await get_tree().process_frame
			if (
				current_stackable
				and is_instance_valid(current_stackable)
				and current_stackable.downloaded_model != null
			):
				break
	if (
		not current_stackable
		or int(payload.get("piece_index", -1))
			!= current_stackable.multiplayer_piece_index
	):
		return
	var transform_data: Dictionary = payload.get("transform", {})
	current_stackable.apply_manual_transform(_dictionary_to_transform(transform_data))
	current_stackable.commit_drop()

func capture_tower_snapshot(after_piece_index: int) -> Dictionary:
	var bodies: Array = []
	for stackable in stackable_objects:
		if (
			is_instance_valid(stackable)
			and stackable.is_dropped
			and stackable.multiplayer_piece_index >= 0
		):
			bodies.append({
				"piece_index": stackable.multiplayer_piece_index,
				"transform": _transform_to_dictionary(stackable.global_transform),
			})
	bodies.sort_custom(
		func(a: Dictionary, b: Dictionary):
			return int(a.piece_index) < int(b.piece_index)
	)
	return {
		"after_piece_index": after_piece_index,
		"bodies": bodies,
		"tower_height_cm": get_tower_height_cm(),
	}

func get_tower_height_cm() -> int:
	var top_y = 0.0
	for stackable in stackable_objects:
		if is_instance_valid(stackable) and stackable.is_dropped:
			top_y = max(top_y, stackable.get_world_top_y())
	return maxi(0, roundi(top_y * 100.0))

func is_tower_settled() -> bool:
	for stackable in stackable_objects:
		if not is_instance_valid(stackable) or not stackable.is_dropped:
			continue
		if (
			not stackable.sleeping
			and (
				stackable.linear_velocity.length_squared() > 0.0025
				or stackable.angular_velocity.length_squared() > 0.0025
			)
		):
			return false
	return true

func apply_tower_snapshot(payload: Dictionary) -> void:
	if payload.get("snapshot_timeout", false):
		await _ensure_multiplayer_piece(int(payload.get("after_piece_index", multiplayer_sequence_index)))
		return
	var bodies_by_index: Dictionary = {}
	for body in payload.get("bodies", []):
		bodies_by_index[int(body.get("piece_index", -1))] = body
	for stackable in stackable_objects:
		if not is_instance_valid(stackable) or not stackable.is_dropped:
			continue
		var body = bodies_by_index.get(stackable.multiplayer_piece_index)
		if body:
			stackable.apply_manual_transform(_dictionary_to_transform(body.transform))
			stackable.sleeping = true
	var after_piece_index = int(payload.get("after_piece_index", multiplayer_sequence_index))
	await _ensure_multiplayer_piece(after_piece_index)

func _ensure_multiplayer_piece(next_index: int) -> void:
	if (
		current_stackable
		and is_instance_valid(current_stackable)
		and not current_stackable.is_dropped
		and current_stackable.multiplayer_piece_index == next_index
	):
		return
	await _advance_to_multiplayer_piece(next_index)

func _transform_to_dictionary(transform: Transform3D) -> Dictionary:
	var quaternion = transform.basis.get_rotation_quaternion()
	return {
		"origin": [transform.origin.x, transform.origin.y, transform.origin.z],
		"quaternion": [quaternion.x, quaternion.y, quaternion.z, quaternion.w],
	}

func _dictionary_to_transform(data: Dictionary) -> Transform3D:
	var origin_data: Array = data.get("origin", [0.0, 6.0, 0.0])
	var quaternion_data: Array = data.get("quaternion", [0.0, 0.0, 0.0, 1.0])
	return Transform3D(
		Basis(Quaternion(
			float(quaternion_data[0]),
			float(quaternion_data[1]),
			float(quaternion_data[2]),
			float(quaternion_data[3])
		)),
		Vector3(
			float(origin_data[0]),
			float(origin_data[1]),
			float(origin_data[2])
		)
	)

func _connect_current_stackable() -> void:
	if multiplayer_active:
		current_stackable.drop_requested.connect(request_local_drop)
	else:
		current_stackable.dropped.connect(_on_object_dropped)
	var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if not drop_button.is_connected("pressed", drop_callable):
		drop_button.connect("pressed", drop_callable)

func _advance_to_multiplayer_piece(next_index: int) -> void:
	var previous_drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if drop_button.is_connected("pressed", previous_drop_callable):
		drop_button.disconnect("pressed", previous_drop_callable)
	await get_tree().create_timer(0.5).timeout
	set_multiplayer_piece_index(next_index)
	current_stackable = create_stackable_object()
	_connect_current_stackable()
	download_remote_asset()

func _on_object_dropped() -> void:
	print("_on_object_dropped invoked")
	_cleanup_fallen_objects()
	var previous_drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if drop_button.is_connected("pressed", previous_drop_callable):
		drop_button.disconnect("pressed", previous_drop_callable)
	await get_tree().create_timer(0.5).timeout
	asset_index = (asset_index + 1) % AVAILABLE_OBJECTS.OBJECTS.size()
	current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]
	current_stackable = null
	current_stackable = create_stackable_object()
	var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if not drop_button.is_connected("pressed", drop_callable):
		drop_button.connect("pressed", drop_callable)
	current_stackable.connect("dropped", Callable(self, "_on_object_dropped"))
	download_remote_asset()

func _cleanup_fallen_objects() -> void:
	for stackable in stackable_objects.duplicate():
		if not is_instance_valid(stackable):
			stackable_objects.erase(stackable)
		elif stackable != current_stackable and stackable.global_position.y < FALL_CLEANUP_Y:
			stackable_objects.erase(stackable)
			stackable.queue_free()

func _on_control_mode_changed(editor_navigation_enabled: bool) -> void:
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable.set_editor_navigation_enabled(editor_navigation_enabled)
	if editor_navigation_enabled:
		controls_label.text = "Editor navigation | Pinch/wheel: zoom | Two fingers/MMB: orbit | Shift+gesture: pan | Drag gizmo: transform | Tab: keyboard"
	else:
		controls_label.text = "Keyboard mode | Tab: mouse navigation | WASD/RF: move | Arrows: rotate | Q/E: camera | Space: drop"
