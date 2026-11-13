extends Node3D

signal exit_requested
signal restart_requested
signal campaign_level_completed(level_number: int)
signal sfx_requested(name: String)

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const AssetPreloader = preload("res://asset_preloader.gd")
const NativePieceFactory = preload("res://native_piece_factory.gd")
const MaterialCatalog = preload("res://physics_material_catalog.gd")
const GameModes = preload("res://game_modes.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")
const PRELOAD_AHEAD = 4
const MAX_ASSET_RETRIES = 3
const HUD_UPDATE_INTERVAL = 0.2
const CLEANUP_INTERVAL = 0.75
const HANDOFF_COUNTDOWN_SECONDS = 3.0
const PLACEMENT_HEIGHT_MARGIN = 0.2
const GAMEPLAY_PLANE_DEPTH = 0.0
const BARRIER_HALF_WIDTH = 12.0
const BARRIER_HEIGHT = 32.0
const BARRIER_THICKNESS = 0.6
var asset_index = 0
var piece_queue: Array = AVAILABLE_OBJECTS.OBJECTS.duplicate()
var current_asset = ""

var current_stackable = null
var stackable_scene = preload("res://obj_x.tscn")
@onready var drop_button = $MobileUI/DropButton 
@onready var start_button = $StartButton
@onready var camera = $CameraPivot/Camera3D
@onready var controls_label = $DesktopUI/ControlsLabel
@onready var loading_label: Label = $GameHUD/LoadingLabel
@onready var toast_label: Label = $GameHUD/Toast
@onready var stats_label: Label = $GameHUD/Stats
@onready var drop_hud_button: Button = $GameHUD/DropButton
@onready var piece_name_label: Label = $GameHUD/PieceName
@onready var density_select: OptionButton = $GameHUD/PhysicsPanel/Controls/Density
const FALL_CLEANUP_Y = -30.0

var stackable_objects: Array[RigidBody3D] = []
var multiplayer_controller = null
var multiplayer_active = false
var multiplayer_sequence_index = 0
var asset_preloader
var dropped_count = 0
var awaiting_camera_handoff = false
var handoff_countdown = -1.0
var loading_elapsed = 0.0
var local_mode = GameModes.FREE_STACK
var campaign_target_cm = 0
var campaign_level_number = 0
var campaign_level_name = ""
var campaign_completed = false
var mode_25d_enabled = false
var barriers_25d: Node3D
var asset_retry_counts: Dictionary = {}
var hud_update_elapsed = HUD_UPDATE_INTERVAL
var cleanup_elapsed = 0.0
var cached_height_cm = 0
var game_over = false

func _ready():
	$GameHUD/ResultPanel.theme = StackTheme.create()
	_initialize_asset_preloader()
	start_button.pressed.connect(start_local_game)
	drop_hud_button.pressed.connect(_request_drop)
	$GameHUD/RestartButton.pressed.connect(func(): restart_requested.emit())
	$GameHUD/ExitButton.pressed.connect(func(): exit_requested.emit())
	$GameHUD/ResultPanel/Content/Restart.pressed.connect(func(): restart_requested.emit())
	$GameHUD/ResultPanel/Content/Menu.pressed.connect(func(): exit_requested.emit())
	_setup_physics_hud()
	if piece_queue.is_empty():
		push_error("No objects configured in the queue.")
		set_process(false)
		return
	current_asset = piece_queue[asset_index]
	if !OS.has_feature("mobile"):
		$MobileUI.visible = false
	else:
		$DesktopUI.visible = false


func _initialize_asset_preloader() -> void:
	if asset_preloader != null:
		return
	asset_preloader = AssetPreloader.new()
	asset_preloader.name = "AssetPreloader"
	add_child(asset_preloader)
	asset_preloader.asset_ready.connect(_on_asset_ready)
	asset_preloader.asset_failed.connect(_on_asset_failed)

func create_stackable_object(focus_camera := true):
	var new_object = stackable_scene.instantiate()
	add_child(new_object)
	new_object.set_camera(camera)
	new_object.set_25d_constraints(mode_25d_enabled, GAMEPLAY_PLANE_DEPTH)
	new_object.set_placement_validator(_constrain_placement)
	new_object.set_server_drop_authority(multiplayer_active)
	new_object.set_input_enabled(not multiplayer_active)
	new_object.drop_blocked.connect(_show_toast)
	new_object.ground_contact.connect(_on_piece_ground_contact.bind(new_object))
	new_object.multiplayer_piece_index = multiplayer_sequence_index
	new_object.set_piece_identity(_display_name_for_asset(current_asset))
	stackable_objects.append(new_object)
	if focus_camera:
		camera.set_focus_target(new_object)
	return new_object

func find_node_by_type(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for child in node.get_children():
		var found = find_node_by_type(child, type)
		if found:
			return found
	return null

func start_local_game(
	mode := GameModes.FREE_STACK,
	target_height_cm := 0,
	level_number := 0,
	configured_pieces: Array = [],
	level_name := ""
) -> void:
	_initialize_asset_preloader()
	game_over = false
	$GameHUD/ResultPanel.visible = false
	local_mode = mode
	mode_25d_enabled = GameModes.is_25d_mode(mode)
	campaign_target_cm = target_height_cm
	campaign_level_number = level_number
	campaign_level_name = level_name
	if not configured_pieces.is_empty():
		piece_queue = configured_pieces.duplicate()
		asset_index = 0
	if piece_queue.is_empty():
		_fail_local_game("This level has no pieces configured.")
		return
	asset_index = clampi(asset_index, 0, piece_queue.size() - 1)
	current_asset = piece_queue[asset_index]
	start_button.hide()
	_apply_mode_camera_and_world()
	_preload_window(asset_index)
	if not current_stackable:
		current_stackable = create_stackable_object()
		_connect_current_stackable()
	_prepare_current_asset()

func set_multiplayer_controller(controller) -> void:
	multiplayer_controller = controller
	multiplayer_active = controller != null
	mode_25d_enabled = false
	_apply_mode_camera_and_world()
	start_button.hide()
	$GameHUD/RestartButton.visible = not multiplayer_active
	_preload_window(asset_index)
	if not current_stackable:
		current_stackable = create_stackable_object()
		_connect_current_stackable()
		_prepare_current_asset()

func set_multiplayer_piece_index(index: int) -> void:
	if piece_queue.is_empty():
		return
	multiplayer_sequence_index = index
	asset_index = posmod(index, piece_queue.size())
	current_asset = piece_queue[asset_index]

func set_multiplayer_asset(selected_asset_index: int, sequence_index: int) -> void:
	if piece_queue.is_empty():
		return
	multiplayer_sequence_index = sequence_index
	asset_index = posmod(selected_asset_index, piece_queue.size())
	current_asset = piece_queue[asset_index]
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
	_preload_window(asset_index)
	_prepare_current_asset()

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
		posmod(int(payload.get("piece_index", 0)), piece_queue.size())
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
	_preload_window(asset_index)
	_prepare_current_asset()

func _on_object_dropped() -> void:
	sfx_requested.emit("drop")
	var dropped_object = current_stackable
	dropped_count += 1
	_cleanup_fallen_objects()
	var previous_drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if drop_button.is_connected("pressed", previous_drop_callable):
		drop_button.disconnect("pressed", previous_drop_callable)
	_show_toast("Watch the piece fall...", 0.0)
	await dropped_object.first_contact
	sfx_requested.emit("contact")
	if game_over or not is_instance_valid(dropped_object) or piece_queue.is_empty():
		return
	asset_index = (asset_index + 1) % piece_queue.size()
	current_asset = piece_queue[asset_index]
	current_stackable = create_stackable_object(false)
	current_stackable.set_input_enabled(false)
	_connect_current_stackable()
	awaiting_camera_handoff = true
	handoff_countdown = HANDOFF_COUNTDOWN_SECONDS
	_preload_window(asset_index)
	_prepare_current_asset()
	_check_campaign_completion.call_deferred()

func _cleanup_fallen_objects() -> void:
	for stackable in stackable_objects.duplicate():
		if not is_instance_valid(stackable):
			stackable_objects.erase(stackable)
		elif stackable.is_dropped and stackable.global_position.y < FALL_CLEANUP_Y:
			stackable_objects.erase(stackable)
			stackable.queue_free()
			if not multiplayer_active and not game_over:
				_fail_local_game("The piece missed the platform.")


func _process(delta: float) -> void:
	loading_elapsed += delta
	hud_update_elapsed += delta
	cleanup_elapsed += delta
	if cleanup_elapsed >= CLEANUP_INTERVAL:
		cleanup_elapsed = 0.0
		_cleanup_fallen_objects()
	if awaiting_camera_handoff:
		handoff_countdown = maxf(0.0, handoff_countdown - delta)
		toast_label.visible = true
		toast_label.text = "Next piece in %.1f s - press Enter now" % handoff_countdown
		if handoff_countdown <= 0.0:
			_advance_camera_to_current_piece()
	if current_stackable and is_instance_valid(current_stackable):
		var loading = not current_stackable.asset_loaded
		loading_label.visible = loading
		loading_label.text = "Loading next piece%s" % ".".repeat(
			1 + int(loading_elapsed * 2.0) % 3
		)
		drop_hud_button.disabled = loading or awaiting_camera_handoff or game_over
	if hud_update_elapsed < HUD_UPDATE_INTERVAL:
		return
	hud_update_elapsed = 0.0
	cached_height_cm = get_tower_height_cm()
	var height_cm = cached_height_cm
	if local_mode == GameModes.CAMPAIGN:
		stats_label.text = "%s  |  TARGET %.0f m\nPIECES %d  |  HEIGHT %.2f m" % [
			campaign_level_name,
			campaign_target_cm / 100.0,
			dropped_count,
			height_cm / 100.0,
		]
	elif local_mode == GameModes.NATIVE_SANDBOX:
		stats_label.text = "%s\nPIECES %d / %d  |  HEIGHT %.2f m" % [
			campaign_level_name,
			dropped_count,
			piece_queue.size(),
			height_cm / 100.0,
		]
	elif mode_25d_enabled:
		stats_label.text = "2.5D STACK\nPIECES  %d\nHEIGHT  %.2f m" % [
			dropped_count,
			height_cm / 100.0,
		]
	else:
		stats_label.text = "PIECES  %d\nHEIGHT  %.2f m" % [
			dropped_count,
			height_cm / 100.0,
		]


func _unhandled_input(event: InputEvent) -> void:
	if (
		awaiting_camera_handoff
		and event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode in [KEY_ENTER, KEY_KP_ENTER]
	):
		_advance_camera_to_current_piece()
		get_viewport().set_input_as_handled()


func _request_drop() -> void:
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable._on_drop_button_pressed()


func _advance_camera_to_current_piece() -> void:
	if (
		not awaiting_camera_handoff
		or not current_stackable
		or not is_instance_valid(current_stackable)
	):
		return
	awaiting_camera_handoff = false
	handoff_countdown = -1.0
	camera.transition_to_target(current_stackable)
	current_stackable.set_input_enabled(not multiplayer_active)
	toast_label.visible = false


func _preload_window(start_index: int) -> void:
	var names: Array[String] = []
	for offset in range(PRELOAD_AHEAD):
		var asset_name = piece_queue[
			posmod(start_index + offset, piece_queue.size())
		]
		if not asset_name.begins_with("native:"):
			names.append(asset_name)
	asset_preloader.preload_assets(names)


func _prepare_current_asset() -> void:
	loading_elapsed = 0.0
	piece_name_label.text = _display_name_for_asset(current_asset)
	if current_asset.begins_with("native:"):
		current_stackable.set_downloaded_model(
			NativePieceFactory.create(current_asset.trim_prefix("native:"))
		)
		_apply_active_piece_physics()
		return
	if asset_preloader.has_asset(current_asset):
		_attach_asset(current_asset)
	else:
		asset_preloader.preload_asset(current_asset)


func _on_asset_ready(asset_name: String) -> void:
	asset_retry_counts.erase(asset_name)
	if asset_name == current_asset:
		_attach_asset(asset_name)


func _on_asset_failed(asset_name: String, message: String) -> void:
	push_error("Asset preload failed for %s: %s" % [asset_name, message])
	if asset_name != current_asset or game_over:
		return
	var retry_count = int(asset_retry_counts.get(asset_name, 0)) + 1
	asset_retry_counts[asset_name] = retry_count
	if retry_count >= MAX_ASSET_RETRIES:
		_show_toast("%s is unavailable. Using an offline piece." % _display_name_for_asset(asset_name))
		current_stackable.set_piece_identity("Cube (offline)")
		piece_name_label.text = "Cube · offline fallback"
		current_stackable.set_downloaded_model(NativePieceFactory.create("Cube"))
		_apply_active_piece_physics()
		return
	var delay = pow(2.0, retry_count - 1)
	_show_toast(
		"Could not load %s. Retrying in %.0f s..." % [
			_display_name_for_asset(asset_name),
			delay,
		]
	)
	await get_tree().create_timer(delay).timeout
	if (
		asset_name == current_asset
		and current_stackable
		and is_instance_valid(current_stackable)
		and not current_stackable.asset_loaded
	):
		asset_preloader.preload_asset(asset_name)


func _display_name_for_asset(asset_name: String) -> String:
	return (
		asset_name.trim_prefix("native:")
		if asset_name.begins_with("native:")
		else asset_name.get_basename()
	)


func _setup_physics_hud() -> void:
	for material in MaterialCatalog.MATERIALS:
		density_select.add_item("%s (%d kg/m3)" % [
			material.name,
			roundi(material.density),
		])
	density_select.select(23) # ABS plastic
	density_select.item_selected.connect(_apply_active_piece_physics)
	var controls = $GameHUD/PhysicsPanel/Controls
	for control_name in ["Bounce", "Friction", "AngularDamp", "LinearDamp"]:
		controls.get_node(control_name).value_changed.connect(
			func(_value): _apply_active_piece_physics()
		)
	controls.get_node("Rough").toggled.connect(
		func(_enabled): _apply_active_piece_physics()
	)
	controls.get_node("FaceSnap").toggled.connect(
		func(_enabled): _apply_active_piece_physics()
	)


func _apply_active_piece_physics(_unused = 0) -> void:
	if not current_stackable or not is_instance_valid(current_stackable):
		return
	var controls = $GameHUD/PhysicsPanel/Controls
	current_stackable.apply_physics_settings(
		controls.get_node("Bounce").value,
		controls.get_node("Friction").value,
		controls.get_node("Rough").button_pressed,
		false,
		controls.get_node("AngularDamp").value,
		controls.get_node("LinearDamp").value
	)
	current_stackable.set_face_snapping(
		controls.get_node("FaceSnap").button_pressed
	)
	current_stackable.set_density(
		MaterialCatalog.MATERIALS[density_select.selected].name
	)


func _attach_asset(asset_name: String) -> void:
	if (
		not current_stackable
		or not is_instance_valid(current_stackable)
		or current_stackable.asset_loaded
		or asset_name != current_asset
	):
		return
	var model = asset_preloader.instantiate_asset(asset_name)
	if model == null:
		return
	if model is Node3D:
		model.position = Vector3.ZERO
	current_stackable.set_downloaded_model(model)
	_apply_active_piece_physics()


func _constrain_placement(
	stackable: RigidBody3D,
	proposed_transform: Transform3D
) -> Transform3D:
	if mode_25d_enabled:
		proposed_transform.origin.z = GAMEPLAY_PLANE_DEPTH
	var proposed_bounds = stackable.get_world_bounds(proposed_transform)
	var support_y = PLACEMENT_HEIGHT_MARGIN
	for other in stackable_objects:
		if (
			not is_instance_valid(other)
			or other == stackable
			or not other.is_dropped
		):
			continue
		var other_bounds = other.get_world_bounds(other.global_transform)
		var overlaps_x = (
			proposed_bounds.position.x < other_bounds.end.x
			and proposed_bounds.end.x > other_bounds.position.x
		)
		var overlaps_z = (
			proposed_bounds.position.z < other_bounds.end.z
			and proposed_bounds.end.z > other_bounds.position.z
		)
		if overlaps_x and overlaps_z:
			support_y = max(
				support_y,
				other_bounds.end.y + PLACEMENT_HEIGHT_MARGIN
			)
	if proposed_bounds.position.y < support_y:
		proposed_transform.origin.y += support_y - proposed_bounds.position.y
	if mode_25d_enabled:
		proposed_transform.origin.z = GAMEPLAY_PLANE_DEPTH
	return proposed_transform


func _apply_mode_camera_and_world() -> void:
	camera.set_25d_mode(mode_25d_enabled)
	controls_label.text = (
		"2.5D: A/D move sideways | R/F move up/down | Left/Right rotate in plane | Space drop | Wheel/pinch zoom"
		if mode_25d_enabled
		else "WASD/RF: move | Arrows: rotate | Q/E: camera | Space: drop | Pinch/wheel: zoom | Two fingers/MMB: orbit | Shift+gesture: pan | Drag gizmo: transform"
	)
	if mode_25d_enabled:
		_create_25d_barriers()
	elif barriers_25d and is_instance_valid(barriers_25d):
		barriers_25d.queue_free()
		barriers_25d = null


func _create_25d_barriers() -> void:
	if barriers_25d and is_instance_valid(barriers_25d):
		return
	barriers_25d = Node3D.new()
	barriers_25d.name = "Mode25DBarriers"
	add_child(barriers_25d)
	var material = StandardMaterial3D.new()
	material.albedo_color = Color(0.15, 0.62, 0.95, 0.22)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.65
	_add_25d_barrier(
		"LeftWall",
		Vector3(BARRIER_THICKNESS, BARRIER_HEIGHT, 3.2),
		Vector3(-BARRIER_HALF_WIDTH, BARRIER_HEIGHT * 0.5 - 0.2, GAMEPLAY_PLANE_DEPTH),
		material
	)
	_add_25d_barrier(
		"RightWall",
		Vector3(BARRIER_THICKNESS, BARRIER_HEIGHT, 3.2),
		Vector3(BARRIER_HALF_WIDTH, BARRIER_HEIGHT * 0.5 - 0.2, GAMEPLAY_PLANE_DEPTH),
		material
	)
	_add_25d_barrier(
		"BackPlane",
		Vector3(BARRIER_HALF_WIDTH * 2.0, BARRIER_HEIGHT, BARRIER_THICKNESS),
		Vector3(0.0, BARRIER_HEIGHT * 0.5 - 0.2, GAMEPLAY_PLANE_DEPTH + 1.7),
		material
	)
	_add_25d_barrier(
		"FrontPlane",
		Vector3(BARRIER_HALF_WIDTH * 2.0, BARRIER_HEIGHT, BARRIER_THICKNESS),
		Vector3(0.0, BARRIER_HEIGHT * 0.5 - 0.2, GAMEPLAY_PLANE_DEPTH - 1.7),
		material
	)


func _add_25d_barrier(
	barrier_name: String,
	size: Vector3,
	position: Vector3,
	material: Material
) -> void:
	var body = StaticBody3D.new()
	body.name = barrier_name
	body.position = position
	barriers_25d.add_child(body)

	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

	var visual = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)


func _show_toast(message: String, duration := 3.0) -> void:
	toast_label.text = message
	toast_label.visible = true
	if duration <= 0.0:
		return
	var expected_message = message
	await get_tree().create_timer(duration).timeout
	if toast_label.text == expected_message:
		toast_label.visible = false


func _on_piece_ground_contact(piece: RigidBody3D) -> void:
	if multiplayer_active or game_over or dropped_count <= 1:
		return
	_fail_local_game("%s touched the platform." % piece.piece_name)


func _fail_local_game(reason: String) -> void:
	if game_over:
		return
	game_over = true
	awaiting_camera_handoff = false
	handoff_countdown = -1.0
	drop_hud_button.disabled = true
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable.set_input_enabled(false)
	toast_label.visible = false
	$GameHUD/ResultPanel/Content/Title.text = "Tower lost"
	$GameHUD/ResultPanel/Content/Message.text = "%s\nOnly the first piece may touch the platform." % reason
	$GameHUD/ResultPanel.visible = true
	$GameHUD/ResultPanel/Content/Restart.grab_focus.call_deferred()


func _check_campaign_completion() -> void:
	if local_mode != GameModes.CAMPAIGN or campaign_completed or game_over:
		return
	for frame in range(600):
		if game_over:
			return
		if is_tower_settled():
			break
		await get_tree().physics_frame
	if get_tower_height_cm() < campaign_target_cm:
		return
	campaign_completed = true
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable.set_input_enabled(false)
	awaiting_camera_handoff = false
	handoff_countdown = -1.0
	drop_hud_button.disabled = true
	_show_toast(
		"Level %d complete! Returning to level selection..." % campaign_level_number,
		0.0
	)
	campaign_level_completed.emit(campaign_level_number)
