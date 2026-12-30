extends Node3D

signal stack_settled(count: int, height: int)
signal undo_requested
signal tower_lost(reason: String)
signal recreate_requested(path: String)
signal challenge_friend_requested(code: String)
var diagnostic_root := "user://diagnostics"
var diagnostics_enabled := DisplayServer.get_name() != "headless"
var diagnostics
var practice_run := false
var library_first_shape := ""
var run_started_msec := 0
var undo_left := 3
var undo_ready := false
var undo_slot := "user://infinite-undo.tmpdata"
var undo_button: Button
var result_undo: Button
var lock_left := 1
var glue_left := 1
var glue_armed := false
var reward_piece_mark := 0
var reward_height_mark := 0
var lock_button: Button
var glue_button: Button
var reward_label: Label
var reward_confetti: Control
var reward_tween: Tween
var coop_power_pending := false
var placement_checks_enabled := true
var share_challenge: Button
var recreate_row: HBoxContainer
var recreate_choices: OptionButton
var terrain
var flight_recorder
var mouse_controls := false
var best_height := 0
var personal_best := 0
var best_label: Label
var current_caption: Label
var turtle_animation: Node2D
var network_round := false
var competitive := false
var local_turn := false
var loss_piece: RigidBody3D
var round_locked := false
const Solo = preload("res://scripts/solo_infinite.gd")
const Faces = preload("res://scripts/infinite_faces.gd")
const Draw = preload("res://scripts/piece_draw.gd")
var infinite_together := false
var shared_mode_id := "coop_stack_forge"
const InfiniteTower = preload("res://scripts/infinite_tower.gd")
var run = InfiniteTower.new()
var anchored_count := 0
var reported_result := false
var anchored_top := 0.0
signal pause_requested
signal exit_requested
signal restart_requested
# Campaign boards emit these signals on the game instance.
@warning_ignore("unused_signal")
signal next_level_requested
@warning_ignore("unused_signal")
signal campaign_level_completed(level_number: int)
signal sfx_requested(name: String)

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const AssetPreloader = preload("res://asset_preloader.gd")
const PieceFactory = preload("res://native_piece_factory.gd")
const MaterialCatalog = preload("res://physics_material_catalog.gd")
const GameModes = preload("res://game_modes.gd")
const StackTheme = preload("res://frontend/menu/stackem_theme.gd")
const TowerStyle = preload("res://scripts/tower_style.gd")
const AvatarArt = preload("res://frontend/multiplayer/avatar_art.gd")
var cosmic_platform := false
var spectrum_blocks := false
const PRELOAD_AHEAD = 4
const MAX_ASSET_RETRIES = 3
const HUD_UPDATE_INTERVAL = 0.2
const CLEANUP_INTERVAL = 0.75
const SPAWN_OFFSET = 0.15
const SPAWN_CLEARANCE = 1.5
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
var awaiting_spawn := false
var spawn_wait_frames := 0
var spawn_retries := 0
var spawn_stall_reported := false
var last_landed_details := {}
# A released piece only earns credit after staying supported and nearly still,
# so a piece that later walks off the tower cannot lose a game two turns later.
const SETTLE_SPEED := 0.5
const SETTLE_SPIN := 1.2
const SETTLE_WINDOW := 0.35
const SETTLE_TIMEOUT := 2.5
const SETTLE_ASSIST_SLEEP := 0.55
var settle_calm_s := 0.0
var settle_supported_s := 0.0
var stalled_piece_id := 0
var stalled_pose := Transform3D.IDENTITY
var stalled_seconds := 0.0

var replay := preload("res://scripts/run_replay.gd").new()

func _ready():
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory:
		cosmic_platform = inventory.get_equipped("theme") == "cosmic_obsidian"
		spectrum_blocks = inventory.get_equipped("blocks") == "obsidian_spectrum"
	$WorldEnvironment.environment = TowerStyle.environment(cosmic_platform)
	TowerStyle.ground_visuals($Ground/MeshInstance3D, cosmic_platform, TowerStyle.platform_rim(cosmic_platform))
	$DirectionalLight3D.light_color = TowerStyle.WHITE
	$DirectionalLight3D.light_energy = 1.18
	$FillLight.light_color = TowerStyle.TEAL.lerp(TowerStyle.WHITE, 0.63) if cosmic_platform else TowerStyle.TITANIUM.lerp(TowerStyle.WHITE, 0.43)
	$FillLight.light_energy = 0.36
	$RimLight.light_color = TowerStyle.platform_rim(cosmic_platform).lerp(TowerStyle.WHITE, 0.43)
	$RimLight.light_energy = 0.46
	undo_button = Button.new()
	lock_button = Button.new()
	glue_button = Button.new()
	var tools := HBoxContainer.new()
	$GameHUD.add_child(tools)
	tools.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tools.offset_top = -145
	tools.offset_bottom = -100
	tools.offset_left = -365
	tools.offset_right = 365
	tools.add_child(undo_button)
	tools.add_child(lock_button)
	tools.add_child(glue_button)
	tools.add_theme_constant_override("separation", 12)
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	for button in [undo_button, lock_button, glue_button]:
		button.theme = StackTheme.create()
		button.theme_type_variation = &"PrimaryButton"
		button.custom_minimum_size = Vector2(145, 48)
		button.add_theme_font_size_override("font_size", 16)
	lock_button.custom_minimum_size.x = 230
	lock_button.add_theme_font_size_override("font_size", 13)
	undo_button.pressed.connect(_request_undo)
	result_undo = Button.new()
	result_undo.text = "Undo last drop"
	result_undo.hide()
	result_undo.pressed.connect(_request_undo)
	$GameHUD/ResultPanel/Content.add_child(result_undo)
	lock_button.pressed.connect(_lock_tower)
	glue_button.pressed.connect(_toggle_glue)
	lock_button.tooltip_text = "Freeze the tower in place. One use per run."
	glue_button.tooltip_text = "Arm glue for the next piece. It sticks to pieces it touches until the next piece spawns."
	reward_confetti = preload("res://scripts/infinite_celebration.gd").new()
	reward_confetti.name = "MilestoneConfetti"
	$GameHUD.add_child(reward_confetti)
	reward_label = Label.new()
	reward_label.name = "MilestoneReward"
	reward_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	reward_label.offset_left = -300
	reward_label.offset_right = 300
	reward_label.offset_top = 180
	reward_label.offset_bottom = 250
	reward_label.add_theme_color_override("font_color", Color("ffda68"))
	reward_label.add_theme_color_override("font_outline_color", Color("4b2636"))
	reward_label.add_theme_constant_override("outline_size", 5)
	reward_label.add_theme_font_size_override("font_size", 32)
	reward_label.modulate.a = 0.0
	$GameHUD.add_child(reward_label)
	share_challenge = Button.new()
	share_challenge.text = "Challenge friend with same pieces"
	share_challenge.theme_type_variation = &"PrimaryButton"
	share_challenge.hide()
	share_challenge.pressed.connect(_copy_challenge)
	$GameHUD/ResultPanel/Content.add_child(share_challenge)
	recreate_row = HBoxContainer.new()
	recreate_row.name = "RecreateDrop"
	recreate_row.add_theme_constant_override("separation", 8)
	recreate_choices = OptionButton.new()
	recreate_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recreate_row.add_child(recreate_choices)
	var recreate_button := Button.new()
	recreate_button.text = "Recreate drop"
	recreate_button.pressed.connect(func():
		if recreate_choices.selected >= 0:
			recreate_requested.emit(str(recreate_choices.get_item_metadata(recreate_choices.selected)))
	)
	recreate_row.add_child(recreate_button)
	recreate_row.hide()
	$GameHUD/ResultPanel/Content.add_child(recreate_row)
	tools.visible = false

	add_child(replay)
	$GameHUD/ResultPanel.theme = StackTheme.create()
	_initialize_asset_preloader()
	start_button.pressed.connect(start_local_game)
	drop_hud_button.pressed.connect(_request_drop)
	$GameHUD/RestartButton.pressed.connect(func(): restart_requested.emit())
	$GameHUD/ExitButton.pressed.connect(_exit_or_pause)
	$GameHUD/ResultPanel/Content/Restart.pressed.connect(func(): restart_requested.emit())
	$GameHUD/ResultPanel/Content/Menu.pressed.connect(func(): exit_requested.emit())
	_setup_physics_hud()
	if cosmic_platform:
		for layer in [$GameHUD, $DesktopUI, $MobileUI]:
			preload("res://scripts/cosmic_hud.gd").apply(layer)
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
	new_object.spectrum_blocks = spectrum_blocks
	add_child(new_object)
	new_object.infinite_piece = competitive or _is_infinite() or local_mode == "campaign"
	# Collision shapes are built before commit_drop assigns the foundation flag.
	# After V1 compaction, the first restored piece can sit above archived ones.
	if run.variant:
		new_object.live_infinite = true
		new_object.live_foundation = stackable_objects.is_empty() and run.archived.is_empty()
		new_object.inset_stacking_contacts = not new_object.live_foundation
	else:
		new_object.inset_stacking_contacts = competitive or local_mode == "campaign" and terrain and terrain.opening == null
	new_object.solo_experiment = competitive or run.variant != 0 or local_mode == "campaign"
	if new_object.solo_experiment:
		new_object.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC if ProjectSettings.get_setting("physics/3d/physics_engine", "GodotPhysics3D") == "Jolt Physics" else RigidBody3D.FREEZE_MODE_KINEMATIC
		new_object.continuous_cd = not run.variant and not competitive
		new_object.max_contacts_reported = 24
	new_object.mouse_controls = mouse_controls
	new_object.set_camera(camera)
	new_object.set_25d_constraints(mode_25d_enabled, GAMEPLAY_PLANE_DEPTH)
	new_object.set_placement_validator(_constrain_placement)
	new_object.set_server_drop_authority(multiplayer_active)
	new_object.set_input_enabled(not multiplayer_active)
	new_object.drop_blocked.connect(_show_toast)
	if not new_object.solo_experiment:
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
	level_name := "",
	resuming := false
) -> void:
	_initialize_asset_preloader()
	if OS.is_debug_build():
		print(debug_run_header(mode, resuming))
	game_over = false
	awaiting_spawn = false
	spawn_wait_frames = 0
	spawn_retries = 0
	spawn_stall_reported = false
	last_landed_details = {}
	$GameHUD/ResultPanel.visible = false
	local_mode = mode
	run_started_msec = Time.get_ticks_msec()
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
	$GameHUD/ExitButton.text = "PAUSE"
	if mode == "infinite":
		if not resuming:
			piece_queue = [_random_shape()]
	if mode in ["campaign", "race"]:
		start_button.hide()
		_apply_mode_camera_and_world()
		if mode == "campaign":
			terrain = preload("res://scripts/campaign_board.gd").new()
			add_child(terrain)
			terrain.begin(self, preload("res://game_levels.gd").level(level_number - 1))
			_reserve_web_badge_space([$GameHUD/PrecisionMode])
			return
		terrain = preload("res://scripts/terrain_board.gd").new()
		add_child(terrain)
		var zones = [Vector4(0,0,6,6)]
		terrain.setup(self, zones)
		return
	asset_index = clampi(asset_index, 0, piece_queue.size() - 1)
	current_asset = piece_queue[asset_index]
	start_button.hide()
	_apply_mode_camera_and_world()
	if diagnostics_enabled and run.variant and not network_round and mode == "infinite" and not is_instance_valid(diagnostics):
		diagnostics = preload("res://scripts/infinite_diagnostics.gd").new()
		add_child(diagnostics)
		diagnostics.begin(self, diagnostic_root)
	if run.variant and OS.has_feature("editor") and "--physics-flight-recorder" in OS.get_cmdline_user_args() \
			and not preload("res://scripts/playtest.gd").restricted() and not flight_recorder:
		flight_recorder = load("res://scripts/physics_flight_recorder.gd").new()
		add_child(flight_recorder)
	_preload_window(asset_index)
	if not current_stackable:
		current_stackable = create_stackable_object()
		_connect_current_stackable()
	_prepare_current_asset(not resuming)
	if is_instance_valid(diagnostics) and is_instance_valid(current_stackable):
		diagnostics.spawned(current_stackable, run.count + 1)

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
	var top_y := anchored_top
	for index in range(anchored_count, stackable_objects.size()):
		var stackable = stackable_objects[index]
		if is_instance_valid(stackable) and stackable.is_dropped:
			top_y = max(top_y, stackable.get_world_top_y())
	return maxi(0, roundi((top_y + run.origin_y) * 100.0))

func is_tower_settled(tolerance := 0.05) -> bool:
	for index in range(anchored_count, stackable_objects.size()):
		var stackable = stackable_objects[index]
		if not is_instance_valid(stackable) or not stackable.is_dropped:
			continue
		if (
			not stackable.sleeping
			and (
				stackable.linear_velocity.length_squared() > tolerance * tolerance
				or stackable.angular_velocity.length_squared() > tolerance * tolerance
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

func _transform_to_dictionary(pose: Transform3D) -> Dictionary:
	var orientation = pose.basis.get_rotation_quaternion()
	return {
		"origin": [pose.origin.x, pose.origin.y, pose.origin.z],
		"quaternion": [orientation.x, orientation.y, orientation.z, orientation.w],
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

func _clear_loaded_rest() -> void:
	for i in range(anchored_count, stackable_objects.size() - 1):
		stackable_objects[i].restore_until = -1


func _capture_drop() -> void:
	if is_instance_valid(diagnostics):
		diagnostics.capture_drop(current_stackable)
	if run.variant == 2 and undo_left > 0:
		undo_ready = preload("res://scripts/infinite_save.gd").write(self, undo_slot)


func _request_undo() -> void:
	if infinite_together and network_round:
		if not local_turn or round_locked or coop_power_pending or undo_left <= 0 or not undo_ready:
			return
		coop_power_pending = true
		multiplayer_controller.request_coop_power("undo")
		_update_tools()
	elif undo_ready and undo_left > 0:
		undo_requested.emit()


func _lock_tower() -> bool:
	if network_round and not GameModes.supports_power(shared_mode_id, "lock"):
		return false
	if infinite_together and network_round:
		if not local_turn or round_locked or coop_power_pending or lock_left <= 0 or run.count == 0:
			return false
		coop_power_pending = true
		multiplayer_controller.request_coop_power("lock")
		_update_tools()
		return true
	if run.variant != 2 or network_round or game_over or lock_left <= 0 or local_mode != "infinite":
		return false
	var locked := 0
	for piece in stackable_objects:
		if piece.is_dropped:
			_freeze_power_piece(piece)
			locked += 1
	if locked == 0:
		return false
	lock_left -= 1
	if is_instance_valid(diagnostics):
		diagnostics.write_event("tower_lock", {"pieces":locked, "remaining":lock_left})
	sfx_requested.emit("power")
	_show_toast("Tower locked in place!", 2.0)
	_update_tools()
	return true


func _paint_locked_piece(piece: RigidBody3D) -> void:
	var was_glue: bool = piece.downloaded_model.get_meta("glue_visual", false)
	if was_glue:
		_set_glue_visual(piece, false)
	# This field is also read from existing Stack Forge save files.
	piece.set_meta("tower_gray", true)
	TowerStyle.locked(piece.downloaded_model)
	if was_glue:
		_set_glue_visual(piece, true)


func _freeze_power_piece(piece: RigidBody3D) -> void:
	_paint_locked_piece(piece)
	piece.set_meta("power_locked", true)
	piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	piece.freeze = true
	piece.linear_velocity = Vector3.ZERO
	piece.angular_velocity = Vector3.ZERO
	piece.sleeping = true


func _attach_glue(piece: RigidBody3D, contacts: Array) -> bool:
	if not is_instance_valid(piece):
		return false
	var targets: Array = piece.get_meta("glue_targets", []).duplicate()
	var added := false
	for other in contacts:
		if not is_instance_valid(other) or other == piece or other in targets:
			continue
		if other != $Ground and (not other is RigidBody3D or not other.get("is_dropped")):
			continue
		targets.append(other)
		added = true
		var joint := Generic6DOFJoint3D.new()
		joint.name = "GlueJoint"
		joint.exclude_nodes_from_collision = false
		piece.add_child(joint)
		joint.global_transform = piece.global_transform
		joint.node_a = joint.get_path_to(piece)
		joint.node_b = joint.get_path_to(other)
	if added:
		piece.set_meta("glue_targets", targets)
		piece.sleeping = false
	return added


func _glue_visual(node: Node, enabled: bool, material: Material = null) -> void:
	if node is MeshInstance3D:
		if enabled and not node.has_meta("glue_original_material"):
			node.set_meta("glue_original_material", node.material_override if node.material_override else false)
			node.material_override = material
		elif not enabled and node.has_meta("glue_original_material"):
			var original = node.get_meta("glue_original_material")
			node.material_override = original if original is Material else null
			node.remove_meta("glue_original_material")
	for child in node.get_children():
		_glue_visual(child, enabled, material)


func _set_glue_visual(piece, enabled: bool) -> void:
	if not is_instance_valid(piece) or not is_instance_valid(piece.downloaded_model):
		return
	var model = piece.downloaded_model
	if enabled:
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/glue_slime.gdshader")
		_glue_visual(model, true, material)
		model.set_meta("glue_visual", true)
	else:
		_glue_visual(model, false)
		model.remove_meta("glue_visual")


func _toggle_glue() -> bool:
	if network_round and not GameModes.supports_power(shared_mode_id, "glue"):
		return false
	if infinite_together and network_round:
		if not local_turn or round_locked or coop_power_pending or glue_left <= 0:
			return false
		coop_power_pending = true
		multiplayer_controller.request_coop_power("glue")
		_update_tools()
		return true
	if run.variant != 2 or network_round or game_over or glue_left <= 0 or not is_instance_valid(current_stackable) or current_stackable.is_dropped:
		return false
	glue_armed = not glue_armed
	_set_glue_visual(current_stackable, glue_armed)
	if is_instance_valid(diagnostics):
		diagnostics.write_event("glue", {"armed":glue_armed, "remaining":glue_left})
	if glue_armed:
		sfx_requested.emit("power")
		_show_toast("Glue ready for your next drop!", 2.0)
	else:
		_show_toast("Glue saved for later", 2.0)
	_update_tools()
	return true


func _update_tools() -> void:
	if not is_instance_valid(lock_button):
		return
	var solo: bool = run.variant == 2 and not network_round and local_mode == "infinite"
	var coop: bool = infinite_together and network_round and GameModes.supports_power(shared_mode_id, "glue")
	lock_button.get_parent().visible = (solo or coop) and not game_over
	undo_button.text = "Undo  %d" % undo_left
	result_undo.visible = solo and game_over and undo_ready and undo_left > 0 and best_height < InfiniteTower.CAP_CM
	lock_button.text = "Lock-in entire tower  %d" % lock_left
	glue_button.text = ("Glue Piece ON  %d" if glue_armed else "Glue Piece  %d") % glue_left
	var held: bool = is_instance_valid(current_stackable) and not current_stackable.is_dropped
	var power_unavailable: bool = not held or (coop and (not local_turn or round_locked or coop_power_pending))
	undo_button.disabled = undo_left <= 0 or not undo_ready or power_unavailable
	lock_button.disabled = lock_left <= 0 or power_unavailable or run.count == 0
	glue_button.disabled = glue_left <= 0 or power_unavailable
	glue_button.modulate = Color("ffe08a") if glue_armed else Color.WHITE


func _connect_current_stackable() -> void:
	if run.variant != 0 and not network_round:
		current_stackable.before_drop.connect(_capture_drop)
	if _is_infinite():
		current_stackable.dropped.connect(_clear_loaded_rest)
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


func _random_shape(previous_band := -1) -> String:
	if not run.challenge_pieces.is_empty():
		var index: int = run.piece_history.size()
		run.current = run.challenge_pieces[index].duplicate(true)
		run.upcoming = run.challenge_pieces[index + 1].duplicate(true) if index + 1 < run.challenge_pieces.size() else {}
		return "native:" + str(run.current.shape)
	if run.variant == 1 and not network_round and local_mode == "infinite" and library_first_shape.is_empty():
		run.current = {}
		run.upcoming = {}
		var recent := []
		for piece in stackable_objects.slice(-3):
			recent.append(piece.piece_name)
		return "native:" + Solo.pick(run.count, Faces.available(self), recent, run.rng)
	if not library_first_shape.is_empty():
		run.current = Draw.roll(library_first_shape, run.rng, run.settings, true)
		library_first_shape = ""
	else:
		run.current = run.upcoming if not run.upcoming.is_empty() else Draw.draw(run.rng,run.settings,run.count==0,previous_band)
	var current_band := Draw.band_of(run.current,run.settings)
	# Solo Forge sizes are checked against the structure when spawned, not
	# against the size of the preceding draw. Shared modes keep their protocol.
	var draw_band := -1 if run.variant == 2 and not network_round and local_mode == "infinite" else current_band
	run.upcoming = Draw.draw(run.rng,run.settings,false,draw_band)
	return "native:" + str(run.current.get("shape",""))


func _recipe_details(spec) -> Dictionary:
	if not spec is Dictionary or spec.is_empty():
		return {}
	var details := {"shape":str(spec.get("shape","")), "size":snappedf(float(spec.get("size",0.0)),0.001),
		"band":Draw.band_of(spec,run.settings), "scale":spec.get("scale",Vector3.ONE),
		"angle":snappedf(float(spec.get("angle",0.0)),0.1)}
	return details


func _piece_details(piece, extra := {}) -> Dictionary:
	var details: Dictionary = extra.duplicate(true)
	if not is_instance_valid(piece):
		details["shape"] = "missing"
		return details
	details["shape"] = piece.piece_name
	details["asset"] = current_asset if piece == current_stackable else "native:" + str(piece.piece_name)
	details["loaded"] = piece.asset_loaded
	details["dropped"] = piece.is_dropped
	details["position"] = piece.global_position
	details["orientation"] = piece.global_basis.get_rotation_quaternion()
	details["linear_velocity"] = piece.linear_velocity
	details["angular_velocity"] = piece.angular_velocity
	details["sleeping"] = piece.sleeping
	var local_bounds: AABB = piece.get_world_bounds(Transform3D.IDENTITY)
	details["dims_m"] = local_bounds.size
	details["size"] = 1.0  # Native pieces use their original dimensions.
	if piece.downloaded_model and piece.downloaded_model.has_meta("recipe"):
		var recipe: Dictionary = piece.downloaded_model.get_meta("recipe")
		details["size"] = snappedf(float(recipe.get("size",0.0)),0.001)
		details["band"] = Draw.band_of(recipe,run.settings)
		details["scale"] = recipe.get("scale",Vector3.ONE)
		details["angle"] = snappedf(float(recipe.get("angle",0.0)),0.1)
	return details


func debug_run_header(mode: String, resuming: bool) -> String:
	return "\n========== STACK'EM | %s | %s ==========\n" % [
		"GAME RESUMED" if resuming else "GAME START", mode.to_upper()
	]


func debug_event_line(event: String, details: Dictionary) -> String:
	return "[Stack'em] --- PIECE %d | %s | %s ---\n  %s" % [
		int(details.get("piece_number", 0)), event.to_upper(),
		str(details.get("shape", "unknown")), details
	]


func debug_piece(event: String, piece, extra := {}) -> void:
	if not OS.is_debug_build():
		return
	var details := _piece_details(piece,extra)
	print(debug_event_line(event, details))


func _spawn_snapshot() -> Dictionary:
	return {"variant":run.variant, "count":run.count, "dropped_count":dropped_count,
		"best_cm":best_height, "current_asset":current_asset, "stack_count":stackable_objects.size(),
		"current":_piece_details(current_stackable) if is_instance_valid(current_stackable) else {"shape":"missing"},
		"last_landed":last_landed_details, "current_recipe":_recipe_details(run.current),
		"upcoming_recipe":_recipe_details(run.upcoming), "awaiting_spawn":awaiting_spawn,
		"spawn_retries":spawn_retries, "game_over":game_over, "paused":get_tree().paused}


func _current_piece_ready() -> bool:
	return is_instance_valid(current_stackable) and current_stackable.asset_loaded \
		and not current_stackable.is_dropped and is_instance_valid(current_stackable.downloaded_model) \
		and current_stackable.global_position.is_finite()


func _report_spawn_issue(reason: String) -> void:
	if spawn_stall_reported:
		return
	spawn_stall_reported = true
	push_error("[Stack'em] Infinite next piece issue: %s | %s" % [reason, _spawn_snapshot()])


func _fallback_piece() -> String:
	var band := Draw.MEDIUM
	run.current = {"shape":"Cube", "scale":Vector3.ONE, "size":1.0, "angle":0.0,
		"basis":Draw.orientation(run.rng), "band":band}
	run.upcoming = {"shape":"Rectangular slab", "scale":Vector3.ONE, "size":1.0, "angle":0.0,
		"basis":Draw.orientation(run.rng), "band":band}
	return "native:Cube"


func _spawn_next_piece(force_fallback := false) -> void:
	if force_fallback and not run.challenge_pieces.is_empty():
		_fail_local_game("The challenge piece could not be loaded.")
		return
	if not run.challenge_pieces.is_empty() and run.piece_history.size() >= run.challenge_pieces.size():
		_fail_local_game("Challenge finished!" if best_height > run.challenge_height else "Challenge finished. Try again to beat the target.")
		$GameHUD/ResultPanel/Content/Title.text = "Challenge complete"
		return
	var previous = current_stackable
	if is_instance_valid(previous):
		var old := Callable(previous, "_on_drop_button_pressed")
		if drop_button.is_connected("pressed", old):
			drop_button.disconnect("pressed", old)
	sfx_requested.emit("contact")
	var previous_asset = current_asset
	var next_asset = _fallback_piece() if force_fallback else _random_shape()
	if placement_checks_enabled and run.variant == 2 and not network_round and not force_fallback and run.count > 0 and run.challenge_pieces.is_empty():
		_apply_structure_size_guard()
		next_asset = "native:" + str(run.current.shape)
	if not next_asset is String or not next_asset.begins_with("native:"):
		current_asset = previous_asset
		_report_spawn_issue("draw returned no asset")
		return
	current_asset = next_asset
	var piece = create_stackable_object(false)
	if not is_instance_valid(piece):
		_report_spawn_issue("create_stackable_object returned null")
		return
	current_stackable = piece
	settle_calm_s = 0.0
	settle_supported_s = 0.0
	_connect_current_stackable()
	_prepare_current_asset(not force_fallback)
	if not _current_piece_ready():
		_report_spawn_issue("prepared piece is not ready")
		return
	if is_instance_valid(previous) and not network_round:
		previous.remove_meta("glue_pending")
		_set_glue_visual(previous, false)
	_refresh_solo_piece_name()
	awaiting_spawn = false
	spawn_wait_frames = 0
	spawn_retries = 0
	spawn_stall_reported = false
	debug_piece("spawned",current_stackable,{"piece_number":run.count+1, "upcoming":_recipe_details(run.upcoming)})
	if is_instance_valid(diagnostics):
		diagnostics.spawned(current_stackable, run.count + 1)
	camera.transition_to_target(current_stackable)


func _check_spawn_health() -> void:
	if not run.variant or game_over or network_round or not _is_infinite() or not awaiting_spawn:
		return
	spawn_wait_frames += 1
	if spawn_wait_frames < 2:
		if OS.is_debug_build():
			print("[Stack'em] Next piece pending ",_spawn_snapshot())
		return
	spawn_wait_frames = 0
	if spawn_retries >= 2:
		_report_spawn_issue("next piece still missing after retries")
		return
	spawn_retries += 1
	var snapshot := _spawn_snapshot()
	if OS.is_debug_build():
		print("[Stack'em] Recovering next piece attempt ",spawn_retries," ",snapshot)
	if is_instance_valid(current_stackable) and not current_stackable.is_dropped:
		stackable_objects.erase(current_stackable)
		current_stackable.queue_free()
		current_stackable = null
	spawn_stall_reported = false
	_spawn_next_piece(spawn_retries >= 2)


func _preview_draw(_screen_next := false) -> void:
	# The next recipe stays private until it is placed in the player's hand.
	pass


const PlacementProbe = preload("res://scripts/placement_probe.gd")


func _assess_piece(spec: Dictionary) -> Dictionary:
	return PlacementProbe.assess(self, spec)


func _risky_preview(spec: Dictionary) -> bool:
	return not _assess_piece(spec).passed


func _apply_structure_size_guard() -> void:
	# An intentionally generous envelope: all credited live bodies count,
	# including frozen branches. It can overestimate accessible support, but
	# must not reject a shape because an approximate placement probe missed it.
	var structure := AABB()
	var have_support := false
	for body in stackable_objects:
		if not is_instance_valid(body) or not body.is_dropped or not body.credited:
			continue
		var bounds: AABB = body.get_world_bounds(body.global_transform)
		structure = structure.merge(bounds) if have_support else bounds
		have_support = true
	if not have_support:
		return
	var support_span := maxf(structure.size.x, structure.size.z)
	var raw: Array = PlacementProbe.Samples.data.get(run.current.shape, [])
	if raw.is_empty() or support_span <= 0.0:
		return
	var candidate := AABB()
	for i in raw.size():
		var row: Array = raw[i]
		var point := Vector3(row[0], row[1], row[2])
		point.y += point.x * tan(deg_to_rad(float(run.current.angle)))
		point *= Vector3(run.current.scale)
		candidate = candidate.expand(point) if i > 0 else AABB(point, Vector3.ZERO)
	# A player can rotate the piece. The middle dimension is a generous
	# approximation of its smallest possible two-dimensional footprint.
	var dimensions := [candidate.size.x, candidate.size.y, candidate.size.z]
	dimensions.sort()
	var footprint: float = dimensions[1]
	var limit := support_span * 4.0
	if footprint <= limit or footprint <= 0.0:
		return
	var factor := limit / footprint
	var original := _recipe_details(run.current)
	run.current.scale *= factor
	run.current.size *= factor
	var without_band: Dictionary = run.current.duplicate()
	without_band.erase("band")
	run.current.band = Draw.TINY if run.current.size < float(run.settings.sizes[Draw.TINY][1]) else Draw.band_of(without_band, run.settings)
	print("[Stack'em] Structure size guard ", {"original":original, "result":_recipe_details(run.current), "support_span_m":support_span})
	if is_instance_valid(diagnostics):
		diagnostics.write_event("structure_size_guard", {"original":original, "result":_recipe_details(run.current), "support_span_m":support_span})


func _drop_progress() -> float:
	return Solo.progress(run.count) if run.variant == 1 or run.settings.drop < 0 else run.settings.drop/100.0


func _drop_gap() -> float:
	return lerpf(Solo.START_GAP,Solo.MAX_GAP,_drop_progress())


func _is_infinite() -> bool:
	return local_mode == "infinite" or infinite_together


func _infinite_difficulty() -> float:
	# A tall build advances faster, but even short pieces count toward practice.
	return clampf(0.5 * (run.count / 100.0 + get_tower_height_cm() / 16000.0), 0.0, 1.0)


func _infinite_spawn_basis() -> Basis:
	# Legacy saves and shared fixtures have no stored recipe.
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/%s" % [run.count,current_asset]).hash()
	return Draw.orientation(rng)


func secure_settled_layers(count: int) -> void:
	run.settle(self, count)


func _infinite_offset(bounds: AABB, difficulty: float) -> Vector3:
	# Derive the same draw on both clients without consuming the shape RNG.
	if run.count == 0:
		return Vector3.ZERO
	var draw := RandomNumberGenerator.new()
	draw.seed = ("%d/%s" % [run.count, current_asset]).hash()
	if run.count > 1 and draw.randf() > lerpf(0.55, 0.68, difficulty):
		return Vector3.ZERO
	var direction := draw.randf_range(0, TAU)
	var span := maxf(bounds.size.x, bounds.size.z)
	var reach := lerpf(1.65, 3.25, difficulty)
	# Leave room for wide pieces. At 6 m/s even the largest offset
	# takes just over half a second to correct.
	var distance := minf(reach, 3.6 - 0.15 * span) * draw.randf_range(0.8, 1.0)
	return Vector3(cos(direction), 0, sin(direction)) * distance


func _on_object_dropped() -> void:
	if competitive:
		sfx_requested.emit("drop")
		terrain.released(current_stackable)
		return
	if local_mode == "campaign":
		dropped_count += 1
		sfx_requested.emit("drop")
		terrain.released(current_stackable)
		return
	if run.variant:
		if not network_round and local_mode == "infinite":
			run.piece_history.append(run.current.duplicate(true))
		dropped_count += 1
		current_stackable.foundation = dropped_count == 1
		if run.variant == 2 and glue_armed and glue_left > 0:
			current_stackable.set_meta("glue_pending", true)
			glue_left -= 1
			glue_armed = false
		if is_instance_valid(diagnostics):
			diagnostics.released(current_stackable)
		if flight_recorder:
			flight_recorder.event("release", current_stackable)
		_refresh_solo_piece_name()
		sfx_requested.emit("drop")
		debug_piece("released",current_stackable,{"piece_number":dropped_count})
		return
	if terrain:
		terrain.busy = true
		if local_mode == "race" and dropped_count > 0:
			current_stackable.body_entered.connect(_race_contact)
	sfx_requested.emit("drop")
	var dropped_object = current_stackable
	dropped_count += 1
	_cleanup_fallen_objects()
	var previous_drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if drop_button.is_connected("pressed", previous_drop_callable):
		drop_button.disconnect("pressed", previous_drop_callable)
	await dropped_object.first_contact
	# Install the next collision shapes outside the physics contact callback.
	await get_tree().process_frame
	sfx_requested.emit("contact")
	if game_over or not is_instance_valid(dropped_object) or piece_queue.is_empty():
		return
	if terrain:
		terrain.landed()
		return
	if local_mode == "infinite":
		await _record_settled_height(dropped_count)
		if game_over:
			return
		piece_queue = [_random_shape()]
	asset_index = (asset_index + 1) % piece_queue.size()
	current_asset = piece_queue[asset_index]
	current_stackable = create_stackable_object(false)
	_connect_current_stackable()
	_preload_window(asset_index)
	_prepare_current_asset()
	camera.transition_to_target(current_stackable)



# Godot checks CCD against each individual shape. The 8 mm face samples
# can trigger velocity rewrites even in slow, loaded contacts. Sweep only
# fast free flight, using travel relative to the solids (slabs are ~0.55 m).
const SOLO_CCD_STEP := 0.08


# A held body that overlaps the floor cannot sweep or rotate out of it.
# Lift it to a clear pose before accepting input.
func _recover_held_clearance(piece, spawning := false) -> void:
	if not is_instance_valid(piece) or piece.is_dropped:
		return
	var pose: Transform3D = piece.global_transform
	if not pose.is_finite():
		pose = Transform3D(Basis.IDENTITY, Vector3.UP * (-run.origin_y + 3.0))
	var floor_y: float = $Ground.global_position.y
	var bounds: AABB = piece.get_world_bounds(pose)
	var lift := floor_y + 0.05 - bounds.position.y
	if lift > 0:
		pose.origin.y += lift
	elif not spawning:
		return
	var hit := KinematicCollision3D.new()
	if piece.test_move(pose, Vector3.UP * 0.001, hit, 0.001, true):
		# Clear the whole tower if the floor correction still overlaps a body.
		var top := floor_y
		for other in stackable_objects:
			if other != piece and other.is_dropped:
				top = maxf(top, other.get_world_top_y())
		pose.origin.y += maxf(0.0, top + _drop_gap() - piece.get_world_bounds(pose).position.y)
	if pose != piece.global_transform:
		print("[Stack'em] Held piece clearance recovered ", piece.piece_name, " ", piece.global_position, " -> ", pose.origin)
		piece.global_transform = pose
		piece.sync_manual_transform()


func _physics_process(delta: float) -> void:
	_update_tools()
	if run.variant and not network_round and not game_over and is_instance_valid(current_stackable):
		_recover_held_clearance(current_stackable)
	if not run.variant or game_over or not is_instance_valid(current_stackable) or (network_round and (not infinite_together or not local_turn)):
		return
	# Decide losses from this physics step before crediting or spawning.
	var ground: StaticBody3D = $Ground
	var ground_rid := ground.get_rid()
	for piece in stackable_objects:
		if not piece.is_dropped or piece.freeze:
			continue
		if not network_round and piece.has_meta("glue_pending"):
			var contacts: Array = piece.get_colliding_bodies().filter(func(other): return other == ground or (other is RigidBody3D and other.get("is_dropped") == true))
			if not contacts.is_empty() and _attach_glue(piece, contacts):
				sfx_requested.emit("power")
				_show_toast("Glued!", 2.0)
		var fast: bool = piece.linear_velocity.length_squared() * delta * delta > SOLO_CCD_STEP * SOLO_CCD_STEP
		var sweep: bool = fast and piece.get_colliding_bodies().is_empty()
		if piece.continuous_cd != sweep:
			piece.continuous_cd = sweep
		var pos: Vector3 = piece.global_position
		if pos.y + run.origin_y < FALL_CLEANUP_Y or maxf(absf(pos.x), absf(pos.z)) > 30.0:
			_fail_local_game("A piece left the play area.", piece)
			return
		if piece.foundation or piece.live_foundation or ground in piece.get_meta("glue_targets", []) or not piece.get_colliding_bodies().has(ground):
			continue
		# Confirm the monitor's candidate against the actual contact manifold.
		# Foundation bodies, locked pieces and other static bodies have their own RID.
		var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
		if state == null:
			continue
		for contact in state.get_contact_count():
			if state.get_contact_collider(contact) == ground_rid:
				_fail_local_game(
					"A piece touched the platform.", piece, ground,
					state.get_contact_collider_position(contact)
				)
				return
	# The turn owner detects ground loss. Only the match advances the tower.
	if network_round:
		return
	var supported := _supported_solids()
	if is_instance_valid(diagnostics):
		diagnostics.observe_support(supported)
	var landed := false
	if current_stackable.is_dropped and not current_stackable.credited and supported.has(current_stackable):
		settle_supported_s += delta
		var speed: float = current_stackable.linear_velocity.length()
		var spin: float = current_stackable.angular_velocity.length()
		var calm: bool = speed < SETTLE_SPEED and spin < SETTLE_SPIN
		settle_calm_s = settle_calm_s + delta if calm else 0.0
		landed = current_stackable.freeze or current_stackable.sleeping or settle_calm_s >= SETTLE_WINDOW or settle_supported_s >= SETTLE_TIMEOUT
	else:
		settle_calm_s = 0.0
		settle_supported_s = 0.0
	if not landed and _check_uncredited_stall(delta):
		_fail_local_game("The released piece stopped outside the tower.", current_stackable)
		return
	# An airborne pair can collide, but will only count once the pair
	# reconnects to the foundation. The held piece never provides credit.
	if landed:
		current_stackable.credited = true
		run.count += 1
		if flight_recorder:
			flight_recorder.event("supported", current_stackable)
	var height := best_height
	for piece in supported:
		var upper_bound: float = piece.position.y + piece.hull_radius + run.origin_y
		if piece.credited and piece.linear_velocity.y < 0.25 and upper_bound * 100.0 > height:
			height = maxi(height, roundi((piece.get_world_top_y() + run.origin_y) * 100.0))
	if landed or height > best_height:
		_confirm_solo_height(height)
	if game_over:
		return
	if landed:
		if is_instance_valid(diagnostics):
			diagnostics.landed(current_stackable)
		last_landed_details = _piece_details(current_stackable,{"piece_number":run.count, "height_cm":best_height})
		debug_piece("landed",current_stackable,{"piece_number":run.count, "height_cm":best_height,
			"settle_s":snappedf(settle_supported_s, 0.01),
			"credit_speed":snappedf(current_stackable.linear_velocity.length(), 0.01)})
		awaiting_spawn = true
		spawn_wait_frames = 0
		spawn_retries = 0
		spawn_stall_reported = false
		_spawn_next_piece()
	if is_instance_valid(current_stackable) and not current_stackable.is_dropped:
		run.compact_live(self, supported)


func _check_uncredited_stall(delta: float) -> bool:
	var piece = current_stackable
	if network_round or not piece.is_dropped or piece.credited or piece.gravity_scale <= 0.0:
		stalled_piece_id = 0
		stalled_seconds = 0.0
		return false
	var pose: Transform3D = piece.global_transform
	if stalled_piece_id != piece.get_instance_id() or pose.origin.distance_to(stalled_pose.origin) > 0.025 or pose.basis.get_rotation_quaternion().angle_to(stalled_pose.basis.get_rotation_quaternion()) > 0.03:
		stalled_piece_id = piece.get_instance_id()
		stalled_pose = pose
		stalled_seconds = 0.0
		return false
	stalled_seconds += delta
	if stalled_seconds < 3.0:
		return false
	var server_state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	var probe := PhysicsTestMotionParameters3D.new()
	probe.from = piece.global_transform
	probe.motion = Vector3.DOWN * 0.025
	probe.margin = 0.002
	probe.max_collisions = 16
	var probe_result := PhysicsTestMotionResult3D.new()
	var probe_hit := PhysicsServer3D.body_test_motion(piece.get_rid(), probe, probe_result)
	print("[Stack'em] Released piece stalled ", {"piece":_piece_details(piece), "seconds":stalled_seconds,
		"sleeping":piece.sleeping, "velocity":piece.linear_velocity, "contacts":piece.get_colliding_bodies().size(),
		"freeze":piece.freeze, "gravity_scale":piece.gravity_scale, "ccd":piece.continuous_cd,
		"server_origin":server_state.get("transform").origin if server_state else null,
		"server_velocity":server_state.get("linear_velocity") if server_state else null,
		"server_sleeping":server_state.get("sleeping") if server_state else null,
		"in_space":server_state != null,
		"probe_hit":probe_hit, "probe_count":probe_result.get_collision_count() if probe_hit else 0})
	return true


func _supported_solids(pads := []) -> Dictionary:
	var neighbors := {}
	var supported := {}
	var queue := []
	for piece in stackable_objects:
		if not piece.is_dropped:
			continue
		for other in piece.get_colliding_bodies():
			if piece.foundation and (other == $Ground if pads.is_empty() else pads.has(other)):
				supported[piece] = true
				queue.append(piece)
			elif other != $Ground and other.get("is_dropped") == true:
				if not neighbors.has(piece):
					neighbors[piece] = []
				if not neighbors.has(other):
					neighbors[other] = []
				neighbors[piece].append(other)
				neighbors[other].append(piece)
		for other in piece.get_meta("glue_targets", []):
			if not is_instance_valid(other):
				continue
			if other == $Ground and pads.is_empty():
				supported[piece] = true
				queue.append(piece)
			elif other in stackable_objects:
				if not neighbors.has(piece):
					neighbors[piece] = []
				if not neighbors.has(other):
					neighbors[other] = []
				neighbors[piece].append(other)
				neighbors[other].append(piece)
		if piece.freeze and pads.is_empty():
			supported[piece] = true
			queue.append(piece)
	var index := 0
	while index < queue.size():
		for next in neighbors.get(queue[index], []):
			if not supported.has(next):
				supported[next] = true
				queue.append(next)
		index += 1
	# Contact reports can be empty when a compound body is resting on a
	# surface. Confirm support with a short downward sweep before leaving
	# a released piece waiting indefinitely for a contact report.
	if pads.is_empty() and is_instance_valid(current_stackable) and current_stackable.is_dropped and not supported.has(current_stackable):
		var changed := true
		while changed:
			changed = false
			for piece in stackable_objects:
				if not piece.is_dropped or supported.has(piece) or piece.linear_velocity.length() > 1.0:
					continue
				var parameters := PhysicsTestMotionParameters3D.new()
				parameters.from = piece.global_transform
				parameters.motion = Vector3.DOWN * 0.025
				parameters.margin = 0.002
				parameters.max_collisions = 16
				var result := PhysicsTestMotionResult3D.new()
				if not PhysicsServer3D.body_test_motion(piece.get_rid(), parameters, result):
					continue
				for i in result.get_collision_count():
					var other = result.get_collider(i)
					if result.get_collision_normal(i).y <= 0.15:
						continue
					if (piece.foundation and other == $Ground) or supported.has(other):
						supported[piece] = true
						changed = true
						break
	return supported


func _record_settled_height(count: int) -> void:
	var frames := 0
	while frames < 15 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if get_tree().paused:
			continue
		frames += 1
		if game_over or count != dropped_count:
			return
		if run.settled(self):
			secure_settled_layers(count)
			_confirm_solo_height(get_tower_height_cm())
			return
	_fail_local_game("The tower did not settle.")


func _cleanup_fallen_objects() -> void:
	var fall_limit := maxf(FALL_CLEANUP_Y, anchored_top - 16.0) if _is_infinite() else FALL_CLEANUP_Y
	for stackable in stackable_objects.duplicate():
		if not is_instance_valid(stackable):
			stackable_objects.erase(stackable)
		elif stackable.is_dropped and stackable.global_position.y < fall_limit:
			if _is_infinite() and stackable.freeze:
				continue
			if (network_round or not multiplayer_active) and not game_over:
				_fail_local_game("The piece missed the platform.", stackable)
			stackable_objects.erase(stackable)
			stackable.queue_free()


func _notification(what: int) -> void:
	if is_node_ready() and what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		$GameHUD/PrecisionMode.hide()


func _process(delta: float) -> void:
	var turtle := is_instance_valid(current_stackable) and bool(current_stackable.precision_active())
	var boost: bool = (run.variant != 0 or network_round) and not turtle and is_instance_valid(current_stackable) and not current_stackable.is_dropped and (not network_round or current_stackable.input_enabled) and Input.is_action_pressed("caffeinated_mode")
	$GameHUD/PrecisionMode.visible = turtle or boost
	$GameHUD/PrecisionMode.text = "TURTLE TIME" if turtle else "CAFFEINATED MODE"
	loading_elapsed += delta
	hud_update_elapsed += delta
	cleanup_elapsed += delta
	if network_round:
		_refresh_solo_piece_name()
		drop_hud_button.disabled = round_locked or not is_instance_valid(current_stackable) or current_stackable.is_dropped or not current_stackable.input_enabled
		if competitive:
			return
	if local_mode == "campaign":
		return
	if run.variant and not network_round:
		_check_spawn_health()
	if not run.variant and cleanup_elapsed >= CLEANUP_INTERVAL:
		cleanup_elapsed = 0.0
		_cleanup_fallen_objects()
	if current_stackable and is_instance_valid(current_stackable):
		var loading = not current_stackable.asset_loaded
		loading_label.visible = loading
		loading_label.text = "Loading next piece%s" % ".".repeat(
			1 + int(loading_elapsed * 2.0) % 3
		)
		drop_hud_button.disabled = round_locked or loading or current_stackable.is_dropped or game_over or campaign_completed
	if network_round or _is_infinite() or hud_update_elapsed < HUD_UPDATE_INTERVAL:
		return
	hud_update_elapsed = 0.0
	cached_height_cm = get_tower_height_cm()
	var height_cm = maxi(0, cached_height_cm - 32) if terrain else cached_height_cm
	if local_mode != "campaign" and dropped_count != last_debug_count:
		debug_score(local_mode,dropped_count,height_cm)
	if local_mode == GameModes.NATIVE_SANDBOX:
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
	if terrain and not round_locked and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		terrain.pick(event.position)
	if event.is_action_pressed("ui_cancel") and $GameHUD/HelpPanel.visible:
		$GameHUD/PhysicsPanel/Controls/Help.button_pressed = false
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_exit_or_pause()
		return


func _exit_or_pause() -> void:
	if not game_over and pause_requested.has_connections():
		pause_requested.emit()
	else:
		exit_requested.emit()


func _request_drop() -> void:
	if not round_locked and current_stackable and is_instance_valid(current_stackable):
		current_stackable._on_drop_button_pressed()


func _preload_window(start_index: int) -> void:
	var names: Array[String] = []
	for offset in range(PRELOAD_AHEAD):
		var asset_name = piece_queue[
			posmod(start_index + offset, piece_queue.size())
		]
		if not asset_name.begins_with("native:"):
			names.append(asset_name)
	asset_preloader.preload_assets(names)


func _shared_high_rise() -> bool:
	return infinite_together and shared_mode_id == "coop_high_rise"


func _native_model() -> Node3D:
	var shape: String = current_asset.trim_prefix("native:")
	if _shared_high_rise():
		return PieceFactory.create_infinite(shape)
	if _is_infinite() and run.current.get("shape","") == shape:
		# Legacy challenges may contain custom geometry even under variant 1.
		if run.variant != 1 or not run.challenge_pieces.is_empty() or run.current.scale != Vector3.ONE or run.current.angle != 0.0:
			return Draw.Parts.build(run.current)
	return PieceFactory.create_infinite(shape) if competitive or _is_infinite() or local_mode == "campaign" else PieceFactory.create(shape)


func _prepare_current_asset(screen_next := false) -> void:
	loading_elapsed = 0.0
	piece_name_label.text = "" if _is_infinite() else _display_name_for_asset(current_asset)
	if current_asset.begins_with("native:"):
		current_stackable.set_downloaded_model(_native_model())
		# Infinite and shared modes detect losses by ground RID and absolute Y.
		# Paint the landing area on that same plane with room for the starting
		# offset on each side. Use local bounds so a tilted tower restores cleanly.
		var ground_material = $Ground/MeshInstance3D.material_override
		if ground_material.get_shader_parameter("inner_size") == Vector2.ZERO:
			var first := stackable_objects.front() as RigidBody3D
			var extent: Vector3 = first.get_world_bounds(Transform3D.IDENTITY).size
			var side := maxf(maxf(extent.x, extent.z), extent.y) + 2.0 * Solo.MAX_SPAWN_OFFSET
			ground_material.set_shader_parameter("inner_size", Vector2.ONE * side)
		if not network_round and (glue_armed or current_stackable.has_meta("glue_pending")):
			_set_glue_visual(current_stackable, true)
		var spawn = current_stackable.global_transform
		if _is_infinite():
			if not run.current.is_empty():
				spawn.basis = run.current.basis
				if _shared_high_rise():
					var face := Faces.preferred_axis(current_stackable)
					spawn.basis *= Basis(Quaternion(face, Vector3.UP))
				_preview_draw(screen_next and run.variant != 0 and not network_round)
			else:
				if run.variant == 1:
					spawn.basis = Solo.orientation(current_stackable, run.rng)
					run.current = {"shape":current_asset.trim_prefix("native:"), "basis":spawn.basis,
						"scale":Vector3.ONE, "size":1.0, "angle":0.0, "band":Draw.MEDIUM}
				else:
					spawn.basis = Draw.orientation(run.rng) if run.variant else _infinite_spawn_basis()
			$GameHUD/PhysicsPanel/Controls/FaceSnap.hide()
		# A perfectly centred vertical drop can sleep on the narrow edge of a tip.
		if not _is_infinite() and current_asset.to_lower() in ["native:star prism", "native:hexagrammic prism"]:
			spawn.basis = Basis(Vector3.BACK, deg_to_rad(1.0))
		# Start over the last placement, then apply the mode-specific offset.
		var previous_count = 0
		for previous in stackable_objects:
			if is_instance_valid(previous) and previous.is_dropped:
				previous_count += 1
				spawn.origin.x = previous.global_position.x
				spawn.origin.z = previous.global_position.z
		var height := get_tower_height_cm()
		if run.variant and not network_round:
			# Include moving, uncredited, and locked branches: none should be
			# intersected when the new frozen body first enters the world.
			height = maxi(height, ceili(($Ground.global_position.y + run.origin_y) * 100.0))
		var bounds: AABB = current_stackable.get_world_bounds(spawn)
		var clearance := SPAWN_CLEARANCE
		if run.variant or (infinite_together and not run.current.is_empty()):
			if infinite_together and run.current.has("offset"):
				spawn.origin += run.current.offset
			elif run.variant:
				spawn.origin += Solo.offset(run.rng)
			run.spawn_floor = height / 100.0 - run.origin_y
			spawn.origin.y = run.spawn_floor + _drop_gap() - current_stackable.bottom_offset(spawn.basis)
			var intrusion := KinematicCollision3D.new()
			# An uncredited moving body can be above the supported stack.
			# Give each spawn clearance above that local obstruction.
			if current_stackable.test_move(spawn, Vector3.UP * 0.001, intrusion, 0.001, true):
				spawn.origin.y = maxf(spawn.origin.y, get_tower_height_cm() / 100.0 - run.origin_y + _drop_gap() - current_stackable.bottom_offset(spawn.basis))
			current_stackable.global_transform = spawn
			current_stackable.sync_manual_transform()
			_recover_held_clearance(current_stackable, true)
			_apply_active_piece_physics()
			if flight_recorder:
				flight_recorder.watch(current_stackable)
			_refresh_solo_piece_name()
			return
		if _is_infinite():
			spawn.origin += _infinite_offset(bounds, _infinite_difficulty())
			clearance = lerpf(1.4, 1.75, smoothstep(0, 1500, height))
		elif previous_count > 0:
			spawn.origin.x += SPAWN_OFFSET if previous_count % 2 else -SPAWN_OFFSET
		spawn.origin.y += height / 100.0 - run.origin_y + clearance - bounds.position.y
		current_stackable.apply_manual_transform(spawn)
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
		current_stackable.set_downloaded_model(PieceFactory.create("Cube"))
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


const PHYSICS_HELP = {
	"Density": ["Material and density", "Denser materials make the same shape heavier. They change its mass without changing the other settings."],
	"Bounce": ["Bounce", "How much the piece rebounds on impact. A straight bounce can land on the same tip again."],
	"Friction": ["Friction", "Both surfaces affect sliding. Godot combines their friction using the Rough setting."],
	"AngularDamp": ["Angular damping", "Slows spinning and rocking. At 0.45, rotation fades faster than at 0.05. It cannot start a tip on its own."],
	"LinearDamp": ["Linear damping", "Slows movement over time. At 1.5 m, changing 0.05 to 1 adds about 0.05 seconds to a cube drop. Try a longer fall."],
	"Rough": ["Rough", "Both surfaces matter. If only one is rough, use its friction. If both are rough, use the higher value. Otherwise use the lower one."],
	"FaceSnap": ["Face snapping", "At release, round each rotation angle to the nearest 90 degrees. This can put a star back on its tip. The piece can still turn after release."],
}


func _setup_physics_hud() -> void:
	if preload("res://scripts/playtest.gd").restricted():
		$GameHUD/PhysicsPanel.hide()
		return
	$GameHUD/PhysicsPanel/Controls/Title.text = "DEVELOPER · ACTIVE PIECE PHYSICS"
	for material in MaterialCatalog.MATERIALS:
		density_select.add_item("%s (%d kg/m3)" % [
			material.name,
			roundi(material.density),
		])
	density_select.select(23) # ABS plastic
	density_select.item_selected.connect(_apply_active_piece_physics)
	var controls = $GameHUD/PhysicsPanel/Controls
	var panel = $GameHUD/HelpPanel
	panel.theme = StackTheme.create()
	for key in PHYSICS_HELP:
		var help = PHYSICS_HELP[key]
		controls.get_node(key).tooltip_text = help[1]
		if controls.has_node(key + "Label"):
			controls.get_node(key + "Label").tooltip_text = help[1]
		var title = Label.new()
		title.name = key + "Title"
		title.theme_type_variation = &"Eyebrow"
		title.text = help[0].to_upper()
		panel.get_node("Guide").add_child(title)
		var detail = Label.new()
		detail.name = key + "Detail"
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.theme_type_variation = &"MutedLabel"
		detail.text = help[1]
		panel.get_node("Guide").add_child(detail)
	controls.get_node("Help").toggled.connect(func(enabled):
		panel.visible = enabled
		controls.get_node("Help").text = "Hide explanations" if enabled else "Explain physics settings"
	)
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


func _apply_infinite_defaults(piece) -> void:
	piece.apply_physics_settings(0, run.FRICTION, false, false, run.ANGULAR, run.LINEAR)


func _apply_active_piece_physics(_unused = 0) -> void:
	if not is_instance_valid(current_stackable) or (current_stackable.infinite_piece and current_stackable.is_dropped):
		return
	var controls = $GameHUD/PhysicsPanel/Controls
	if preload("res://scripts/playtest.gd").restricted():
		var tower := _is_infinite() or local_mode == "campaign"
		var friction: float = Solo.FRICTION if run.variant or local_mode == "campaign" else run.FRICTION
		if local_mode == "campaign" and terrain.level.type == preload("res://game_levels.gd").CATCH:
			friction = terrain.level.piece_friction
		preload("res://scripts/playtest.gd").apply_defaults(current_stackable, friction if tower else 0.9, tower)
		return
	current_stackable.set_face_snapping(not current_stackable.infinite_piece and controls.get_node("FaceSnap").button_pressed)
	current_stackable.apply_physics_settings(
		controls.get_node("Bounce").value,
		controls.get_node("Friction").value,
		controls.get_node("Rough").button_pressed,
		false,
		controls.get_node("AngularDamp").value,
		controls.get_node("LinearDamp").value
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
	if competitive:
		proposed_transform.origin.x = clampf(proposed_transform.origin.x, -17.5, 17.5)
		proposed_transform.origin.z = clampf(proposed_transform.origin.z, -17.5, 17.5)
	if (stackable.solo_experiment or (infinite_together and not run.current.is_empty())) and not stackable.is_dropped:
		var current: Transform3D = stackable.global_transform
		if local_mode == "campaign":
			proposed_transform = terrain.restrict_pose(current, proposed_transform)
		if proposed_transform.origin.y >= current.origin.y:
			return proposed_transform
		var progress := _drop_progress()
		if progress >= 1.0:
			proposed_transform.origin.y = current.origin.y
			return proposed_transform
		var probe := proposed_transform
		probe.origin.y = current.origin.y
		# Sweep the whole compound down at the requested horizontal pose.
		# If the local limit rises, stop lowering at the current height.
		var down := Vector3.DOWN * maxf(0.0, current.origin.y + run.origin_y + 8.0)
		var hit := KinematicCollision3D.new()
		if stackable.test_move(probe, down, hit, 0.001):
			var gap: float = terrain.level.clearance if local_mode == "campaign" else lerpf(PLACEMENT_HEIGHT_MARGIN, _drop_gap(), progress)
			var floor_y := probe.origin.y + hit.get_travel().y + gap
			proposed_transform.origin.y = maxf(proposed_transform.origin.y, minf(current.origin.y, floor_y))
		else:
			proposed_transform.origin.y = maxf(proposed_transform.origin.y, -run.origin_y - stackable.bottom_offset(probe.basis))
		return proposed_transform
	var proposed_bounds = stackable.get_world_bounds(proposed_transform)
	var support_y = PLACEMENT_HEIGHT_MARGIN - run.origin_y + (0.32 if terrain else 0.0)
	# Above the fixed portion, only test pieces that are still moving.
	var start := anchored_count if proposed_bounds.position.y >= anchored_top + PLACEMENT_HEIGHT_MARGIN else 0
	for index in range(start, stackable_objects.size()):
		var other = stackable_objects[index]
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


func set_library_hint() -> void:
	$DesktopUI/CameraGuide.text = $DesktopUI/CameraGuide.text.replace("Return to menu", "Return to library")


func _refresh_infinite_score() -> void:
	stats_label.text = "HEIGHT  %.2f m" % (best_height / 100.0)
	$GameHUD/InfiniteCount.text = "1 piece" if run.count == 1 else "%d pieces" % run.count
	if best_label:
		best_label.text = "Personal best   %.2f m" % (maxi(personal_best, best_height) / 100.0)
	$GameHUD/Elite.visible = best_height == InfiniteTower.ELITE_CM and run.elite_at > 0 and run.elite_at == run.count


func _refresh_solo_piece_name() -> void:
	var label: Label = $GameHUD/InfinitePieceName
	label.visible = (
		(run.variant != 0 or local_mode == "campaign" or network_round) and not game_over and is_instance_valid(current_stackable)
		and current_stackable.asset_loaded and not current_stackable.is_dropped
		and (not network_round or current_stackable.input_enabled)
	)
	label.text = current_stackable.piece_name if label.visible else ""
	if current_caption:
		current_caption.visible = label.visible


var last_debug_count := -1
var last_debug_height := -1


func debug_score(mode: String, count: int, height_cm: int) -> void:
	if not OS.is_debug_build() or (count == last_debug_count and height_cm == last_debug_height):
		return
	last_debug_count = count
	last_debug_height = height_cm
	print("[Stack'em] %s | Pieces %d | Height %.2f m" % [mode,count,height_cm/100.0])


func _confirm_solo_height(height_cm: int) -> void:
	best_height = maxi(best_height, height_cm)
	if run.variant and not network_round and local_mode == "infinite":
		_check_milestones()
	if best_height == InfiniteTower.ELITE_CM and run.elite_at == 0:
		run.elite_at = run.count
	_refresh_infinite_score()
	debug_score("Infinite V%d" % run.variant,run.count,height_cm)
	stack_settled.emit(run.count, best_height)
	if best_height >= InfiniteTower.CAP_CM:
		game_over = true
		if is_instance_valid(diagnostics):
			diagnostics.completed()
		if flight_recorder:
			flight_recorder.event("complete", current_stackable)
		_refresh_solo_piece_name()
		drop_hud_button.disabled = true
		current_stackable.set_input_enabled(false)
		$GameHUD/ResultPanel/Content/Title.text = "9,999 m · Tower complete!"
		$GameHUD/ResultPanel/Content/Message.text = "You reached the summit! Final height %.2f m" % (best_height / 100.0)
		share_challenge.visible = not network_round and not run.piece_history.is_empty() and run.history_complete
		_populate_recreate_choices()
		replay.finish($GameHUD/ResultPanel/Content, true)
		$GameHUD/ResultPanel.show()
		$GameHUD/ResultPanel/Content/Restart.grab_focus()


func _check_milestones() -> void:
	var pieces := floori(run.count / 10.0)
	var height := floori(best_height / 1000.0)
	if pieces <= reward_piece_mark and height <= reward_height_mark:
		return
	var messages := PackedStringArray()
	if pieces > reward_piece_mark:
		messages.append("%d PIECES!" % (pieces * 10))
	if height > reward_height_mark:
		messages.append("%d METERS!" % (height * 10))
	reward_piece_mark = maxi(reward_piece_mark, pieces)
	reward_height_mark = maxi(reward_height_mark, height)
	reward_label.text = " ✦ ".join(messages)
	reward_confetti.burst()
	if reward_tween and reward_tween.is_running():
		reward_tween.kill()
	reward_label.pivot_offset = reward_label.size / 2.0
	reward_label.scale = Vector2(0.6, 0.6)
	reward_label.modulate.a = 1.0
	reward_tween = create_tween()
	reward_tween.tween_property(reward_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	reward_tween.tween_interval(1.25)
	reward_tween.tween_property(reward_label, "modulate:a", 0.0, 0.5)
	sfx_requested.emit("milestone")


func _apply_mode_camera_and_world() -> void:
	if not turtle_animation and (run.variant or local_mode == "campaign" or network_round or multiplayer_active):
		turtle_animation = preload("res://scripts/caffeinated_turtle.gd").new(self)
		$GameHUD.add_child(turtle_animation)
	if _is_infinite() or local_mode == "campaign":
		run.configure(self)
		if run.variant or local_mode == "campaign":
			camera.mouse_orbit_scale = Solo.MOUSE_ORBIT_SCALE
			camera.trackpad_orbit_gain = Solo.TRACKPAD_ORBIT_GAIN
			camera.trackpad_pan_gain = Solo.TRACKPAD_PAN_GAIN
		var controls = $GameHUD/PhysicsPanel/Controls
		controls.get_node("Friction").value = Solo.FRICTION if run.variant or local_mode == "campaign" else run.FRICTION
		controls.get_node("Rough").button_pressed = false
		controls.get_node("AngularDamp").value = run.ANGULAR
		controls.get_node("LinearDamp").value = run.LINEAR
		piece_name_label.hide()
		if not preload("res://scripts/playtest.gd").restricted():
			$GameHUD/HelpPanel/Guide/FaceSnapTitle.hide()
			$GameHUD/HelpPanel/Guide/FaceSnapDetail.hide()
		if _is_infinite():
			$GameHUD/InfiniteCount.show()
			stats_label.position = Vector2(24, 14)
			stats_label.size = Vector2(460, 48)
			stats_label.add_theme_font_size_override("font_size", 34)
			stats_label.add_theme_color_override("font_outline_color", Color("071219"))
			stats_label.add_theme_constant_override("outline_size", 6)
			controls_label.position.y = 106
			_refresh_infinite_score()
	camera.set_25d_mode(mode_25d_enabled)
	controls_label.text = (
		"A / D   Move left or right        R / F   Raise or lower\nLeft / Right arrows   Rotate        Space   Drop"
		if mode_25d_enabled
		else "A / D   Left or right       W / S   Away or closer       R / F   Raise or lower\nUp / Down   Tilt       Left / Right   Roll       Shift + Left / Right   Turn\nShift + Up / Down   Raise or lower       Space   Drop"
	)
	controls_label.text += "       Command — Caffeinated Mode       %s — Turtle Time" % precision_key_label()
	$DesktopUI/CameraGuide.text = (
		"Wheel or pinch   Zoom"
		if mode_25d_enabled
		else "Q / E   Turn camera       Wheel or pinch   Zoom\nMiddle drag or two fingers   Orbit       Hold Shift to pan"
	)
	if not multiplayer_active:
		$DesktopUI/CameraGuide.text += "\nP / Esc   Pause       Enter   Restart       F11   Full screen"
	if run.variant and not network_round and not best_label:
		_setup_solo_hud()
	if mode_25d_enabled:
		_create_25d_barriers()
	elif barriers_25d and is_instance_valid(barriers_25d):
		barriers_25d.queue_free()
		barriers_25d = null


func apple_keys() -> bool:
	return OS.get_name() == "macOS" or (OS.has_feature("web") and JavaScriptBridge.eval("/Mac|iPad|iPhone/.test(navigator.platform)"))


func precision_key_label() -> String:
	return "Option" if apple_keys() else "Alt"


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
	barrier_position: Vector3,
	material: Material
) -> void:
	var body = StaticBody3D.new()
	body.name = barrier_name
	body.position = barrier_position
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


func _race_contact(body: Node) -> void:
	if body.is_in_group("start_pad") and not game_over:
		_fail_local_game("A later piece fell back to the base.")


func _on_piece_ground_contact(piece: RigidBody3D) -> void:
	if infinite_together:
		if not local_turn:
			return
		if piece.foundation or piece.has_meta("glue_pending") or piece.has_meta("glue_targets") and $Ground in piece.get_meta("glue_targets"):
			return
	elif not terrain and (dropped_count <= 1 or (piece == stackable_objects.front() and piece.is_dropped)):
		return
	if (multiplayer_active and not network_round) or game_over or campaign_completed:
		return
	_fail_local_game("A piece touched the platform." if _is_infinite() else "%s touched the platform." % piece.piece_name, piece)


func _on_coop_glue_contact(other: Node, piece: RigidBody3D) -> void:
	if not is_instance_valid(piece) or not piece.has_meta("glue_pending"):
		return
	if other == $Ground or (other is RigidBody3D and other.get("is_dropped") == true):
		_finish_coop_glue.call_deferred(piece, other)


func _finish_coop_glue(piece: RigidBody3D, other: Node) -> void:
	if not is_instance_valid(piece) or not piece.has_meta("glue_pending"):
		return
	if not _attach_glue(piece, [other]):
		return
	piece.remove_meta("glue_pending")
	sfx_requested.emit("power")
	_show_toast("Stuck!", 2.0)


func _populate_recreate_choices(piece = null) -> void:
	recreate_choices.clear()
	if not OS.has_feature("editor") or not OS.get_cmdline_user_args().has("--drop-diagnostics") or not is_instance_valid(diagnostics):
		recreate_row.hide()
		return
	var selected := -1
	for entry in diagnostics.entries:
		recreate_choices.add_item("Piece %d · %s" % [entry.piece_number, entry.shape])
		recreate_choices.set_item_metadata(recreate_choices.item_count - 1, entry.path)
		if is_instance_valid(piece) and piece.get_meta("diagnostic_number", -1) == entry.piece_number:
			selected = recreate_choices.item_count - 1
	if recreate_choices.item_count > 0:
		recreate_choices.select(selected if selected >= 0 else recreate_choices.item_count - 1)
		recreate_row.show()
	else:
		recreate_row.hide()


func _fail_local_game(reason: String, piece: RigidBody3D = null, collider: Node3D = null, contact_position = null) -> void:
	if game_over:
		return
	game_over = true
	if run.variant:
		if is_instance_valid(diagnostics):
			diagnostics.lost(piece, reason, collider, contact_position)
		_refresh_solo_piece_name()
		var details := {"version": run.variant, "reason": reason, "piece_count": run.count,
			"current_asset": current_asset, "last_landed": last_landed_details,
			"current_recipe": _recipe_details(run.current), "upcoming_recipe": _recipe_details(run.upcoming),
			"current_piece": _piece_details(current_stackable) if is_instance_valid(current_stackable) else {"shape":"missing"}}
		if is_instance_valid(piece):
			details["piece_id"] = piece.get_instance_id()
			details["shape"] = piece.piece_name
			details["position"] = piece.global_position
			details.merge(_piece_details(piece),false)
		if is_instance_valid(collider):
			details["collider"] = str(collider.get_path())
			details["collider_type"] = collider.get_class()
			details["contact_position"] = contact_position
		if flight_recorder:
			flight_recorder.event("loss", piece, details)
		print("\n========== STACK'EM | GAME OVER ==========\n  ", details, "\n==========================================\n")
		awaiting_spawn = false
	drop_hud_button.disabled = true
	if current_stackable and is_instance_valid(current_stackable):
		current_stackable.set_input_enabled(false)
	toast_label.visible = false
	$GameHUD/ResultPanel/Content/Title.text = "Tower lost"
	var rule = "Use the glowing base. The surrounding floor is out of bounds." if terrain else "Only the first piece may touch the platform."
	$GameHUD/ResultPanel/Content/Message.text = reason + "\n" + rule
	if local_mode == "infinite":
		$GameHUD/ResultPanel/Content/Message.text += "\nFinal height %.2f m" % (best_height / 100.0)
		if not run.challenge_pieces.is_empty():
			$GameHUD/ResultPanel/Content/Message.text += "\nTarget: %.2f m" % (run.challenge_height / 100.0)
	share_challenge.visible = local_mode == "infinite" and run.variant != 0 and not network_round and not run.piece_history.is_empty() and run.history_complete
	loss_piece = piece
	_populate_recreate_choices(piece)
	tower_lost.emit(reason)
	if network_round:
		return
	replay.finish($GameHUD/ResultPanel/Content, false)
	$GameHUD/ResultPanel.visible = true
	_focus_result_restart.call_deferred()

func _copy_challenge() -> void:
	var code: String = preload("res://scripts/friend_challenge.gd").encode(run.piece_history, best_height, run.variant)
	if code.is_empty():
		share_challenge.text = "Could not create challenge"
		return
	challenge_friend_requested.emit(code)


func _focus_result_restart() -> void:
	if is_inside_tree() and $GameHUD/ResultPanel/Content/Restart.is_visible_in_tree():
		$GameHUD/ResultPanel/Content/Restart.grab_focus()


func set_ground_avatar(avatar: String) -> void:
	$Ground/MeshInstance3D.material_override.set_shader_parameter("accent", AvatarArt.accent(AvatarArt.normalize(avatar)))


func begin_shared(tower: Array, next_piece: String, active: bool, controller, coop := false, total := -1, origin := 0, confirmed_cm := 0, elite_at := 0) -> void:
	infinite_together = coop
	run.origin_y = origin
	$Ground.position.y = -origin
	multiplayer_active = true
	multiplayer_controller = controller
	local_turn = active
	round_locked = not active
	start_button.hide()
	_apply_mode_camera_and_world()
	var draw_index := total - tower.size()
	for body in tower:
		current_asset = body.piece
		var placed = create_stackable_object(false)
		if coop:
			placed.foundation = draw_index == 0
			placed.live_foundation = placed.foundation
		if coop and not run.current.is_empty() and not _shared_high_rise():
			var previous_band := int(body.get("previous_band",-1))
			var spec: Dictionary = body.spec if body.has("spec") else Draw.shared(body.piece,run.match_seed,draw_index,run.settings,previous_band)
			placed.set_downloaded_model(Draw.Parts.build(spec))
		else:
			placed.set_downloaded_model(_native_model())
		draw_index += 1
		placed.global_transform = _dictionary_to_transform(body.pose)
		if not coop:
			placed.multiplayer_piece_index = int(body.id)
			if body.pose.has("basis"):
				var b = body.pose.basis
				placed.global_basis = Basis(Vector3(b[0],b[1],b[2]),Vector3(b[3],b[4],b[5]),Vector3(b[6],b[7],b[8]))
			preload("res://scripts/playtest.gd").apply_defaults(placed, Solo.FRICTION)
		placed.sync_manual_transform()
		if coop:
			if body.pose.has("physics"):
				run.apply_physics(placed, body.pose.physics)
			else:
				_apply_infinite_defaults(placed)
		placed.commit_drop()
		if coop and body.has("glue_target"):
			# The server keeps absolute piece numbers across origin shifts.
			var target := int(body.glue_target)
			var local_index := target - (total - tower.size()) - 1
			if target == 0:
				_attach_glue(placed, [$Ground])
			elif local_index >= 0 and local_index < stackable_objects.size()-1:
				_attach_glue(placed, [stackable_objects[local_index]])
		if coop:
			if body.get("power_locked", false):
				_freeze_power_piece(placed)
			placed.sleeping = true
		elif active:
			placed.linear_velocity = Vector3(body.pose.linear[0],body.pose.linear[1],body.pose.linear[2])
			placed.angular_velocity = Vector3(body.pose.angular[0],body.pose.angular[1],body.pose.angular[2])
			placed.sleeping = body.pose.sleeping
			if placed.sleeping:
				placed.load_pose = placed.global_transform
				placed.restore_until = Engine.get_physics_frames() + 2
		else:
			# Only the turn owner simulates. Other clients follow its live frames.
			placed.freeze = true
	dropped_count = total if coop and total >= 0 else tower.size()
	if infinite_together:
		run.settle(self, dropped_count)
		run.restore_sleep(self)
		best_height = confirmed_cm
		run.elite_at = elite_at
		_refresh_infinite_score()
	current_asset = next_piece
	current_stackable = create_stackable_object()
	settle_calm_s = 0.0
	settle_supported_s = 0.0
	_connect_current_stackable()
	if coop:
		current_stackable.foundation = dropped_count == 0
		current_stackable.body_entered.connect(_on_coop_glue_contact.bind(current_stackable))
	_prepare_current_asset()
	if infinite_together and OS.is_debug_build():
		debug_piece("spawned",current_stackable,{"shared":true, "piece_number":run.count+1, "upcoming":_recipe_details(run.upcoming)})
	current_stackable.set_input_enabled(active)
	if not coop:
		preload("res://scripts/playtest.gd").apply_defaults(current_stackable, Solo.FRICTION)
		# Reuse swept manipulation and impulse reporting for the held piece.
		current_stackable.solo_experiment = true
		current_stackable.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC if ProjectSettings.get_setting("physics/3d/physics_engine", "GodotPhysics3D") == "Jolt Physics" else RigidBody3D.FREEZE_MODE_KINEMATIC
		current_stackable.dropped.connect(_clear_loaded_rest)
	current_stackable.dropped.connect(func(): dropped_count += 1)


func setup_control_guides(hud: CanvasLayer, objectives: VBoxContainer, lower: bool) -> void:
	var piece: Label = controls_label
	var camera_guide: Label = get_node("DesktopUI/CameraGuide")
	var vertical := "R / F — Raise or lower" if lower else "R — Raise"
	var shifted := "Shift + Up / Down — Raise or lower" if lower else "Shift + Up — Raise"
	piece.text = "\n".join([
		"A / D — Left or right     W / S — Away or closer",
		vertical + "     Up / Down — Tilt",
		"Left / Right — Roll     Shift + Left / Right — Turn",
		shifted + "     Space — Drop",
		"%s — Caffeinated Mode" % ("Command" if apple_keys() else "Meta"),
		"%s — Turtle Time" % precision_key_label(),
	])
	camera_guide.text = "\n".join([
		"Q / E — Turn camera     Wheel or pinch — Zoom",
		"Middle drag or two fingers — Orbit",
		"Hold Shift — Pan",
		"P / Esc — Pause     Enter — Restart     F11 — Full screen",
	])
	if network_round:
		camera_guide.text = camera_guide.text.replace("P / Esc — Pause     Enter — Restart", "P / Esc   Menu     Enter   Leave…")
	if OS.has_feature("web"):
		camera_guide.text = camera_guide.text.replace("     F11 — Full screen", "\nSettings — Full screen")
	for guide in [piece, camera_guide]:
		guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layout := _layout_hud.bind(hud, objectives, piece, camera_guide)
	# The round HUD can replace the solo objectives on the same board.
	for changed in [get_viewport().size_changed, piece.resized, camera_guide.resized]:
		if changed.is_connected(_layout_hud):
			changed.disconnect(_layout_hud)
		changed.connect(layout)
	layout.call()


func _layout_hud(hud: CanvasLayer, objectives: VBoxContainer, piece: Label, camera_guide: Label) -> void:
	const CLEARANCE := 14.0
	const MARGIN := 24.0
	if not is_inside_tree():
		return
	var viewport_width := get_viewport().get_visible_rect().size.x
	var restart: Button = hud.get_node("RestartButton")
	var pause_button: Button = hud.get_node("ExitButton")
	var column_width := minf(530.0, maxf(1.0, viewport_width * 0.5 - 130.0 - MARGIN - CLEARANCE))
	piece.offset_right = MARGIN + column_width
	camera_guide.offset_left = -MARGIN - column_width
	var objective_half_width := minf(380.0, viewport_width * 0.5 - MARGIN)
	objectives.offset_left = -objective_half_width
	objectives.offset_right = objective_half_width
	var top := maxf(restart.get_rect().end.y, pause_button.get_rect().end.y) + CLEARANCE
	if piece.visible and MARGIN + column_width + CLEARANCE > viewport_width * 0.5 - objective_half_width:
		top = maxf(top, maxf(piece.get_rect().end.y, camera_guide.get_rect().end.y) + CLEARANCE)
	objectives.offset_top = top
	if run.variant:
		loading_label.offset_top = top + 145
		loading_label.offset_bottom = top + 195
		$GameHUD/Elite.offset_top = top + 88
		$GameHUD/Elite.offset_bottom = top + 138
		$GameHUD/PhysicsPanel.position.y = maxf(220, piece.get_rect().end.y + CLEARANCE)


func objective_line(parent: VBoxContainer, caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.08))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _setup_solo_hud() -> void:
	var hud := $GameHUD
	$GameHUD/ResultPanel/Content/Menu.text = "Main Menu"
	var title := VBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	objective_line(title, ["High Rise","Stack Forge"][run.variant-1], 32)
	objective_line(title, "Stack as high as possible.", 20)
	controls_label.position.y = 20
	setup_control_guides(hud, title, true)
	setup_piece_hud()
	corner(stats_label, 40, -151, true)
	corner($GameHUD/InfiniteCount, 20, -88, true)
	best_label = objective_line_at_corner("", 19, -55, true)
	corner($GameHUD/PrecisionMode, 18, -190, true)
	_reserve_web_badge_space([stats_label, $GameHUD/InfiniteCount, best_label, $GameHUD/PrecisionMode])
	_refresh_infinite_score()


func setup_piece_hud() -> void:
	# Reserve the bottom centre for the drop action, leaving both corners clear.
	drop_hud_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	drop_hud_button.offset_left = -93
	drop_hud_button.offset_right = 93
	drop_hud_button.offset_top = -92
	drop_hud_button.offset_bottom = -28
	var catalog: Label = $GameHUD/InfinitePieceName
	current_caption = objective_line_at_corner("CURRENT PIECE", 16, -99, false)
	corner(catalog, 26, -70, false)
	_refresh_solo_piece_name()


func objective_line_at_corner(caption: String, font_size: int, y: int, right: bool) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	$GameHUD.add_child(label)
	corner(label, font_size, y, right)
	return label


func corner(label: Label, font_size: int, y: int, right: bool) -> void:
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT)
	label.offset_left = -724 if right else 24
	label.offset_right = -24 if right else 724
	label.offset_top = y
	label.offset_bottom = y + font_size * 1.5
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color("071219"))
	label.add_theme_constant_override("outline_size", 5)


func _reserve_web_badge_space(labels: Array[Label]) -> void:
	if not OS.has_feature("web"):
		return
	var offsets: Array[Vector2] = []
	var lowest := -INF
	for label in labels:
		offsets.append(Vector2(label.offset_top, label.offset_bottom))
		lowest = maxf(lowest, label.offset_bottom)
	var layout := _layout_web_badge_space.bind(labels, offsets, lowest)
	get_viewport().size_changed.connect(layout, CONNECT_DEFERRED)
	layout.call()


func _layout_web_badge_space(labels: Array[Label], offsets: Array[Vector2], lowest: float) -> void:
	var canvas_height = JavaScriptBridge.eval("document.getElementById('canvas').getBoundingClientRect().height")
	if canvas_height == null or canvas_height <= 0:
		return
	# Convert CSS pixels to HUD units independently of the canvas backing size.
	var clearance := 70.0 * get_viewport().get_visible_rect().size.y / float(canvas_height)
	var shift := maxf(0.0, clearance + lowest)
	for index in labels.size():
		labels[index].offset_top = offsets[index].x - shift
		labels[index].offset_bottom = offsets[index].y - shift
