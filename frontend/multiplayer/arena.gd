extends CanvasLayer

signal scores_received(result: Dictionary)
signal unavailable(message: String)
const Modes = preload("res://game_modes.gd")
const Style = preload("res://frontend/menu/stackem_theme.gd")
const PROFILE = "user://arena.cfg"

const Transport = preload("res://frontend/multiplayer/nakama_arena.gd")
const OnlineConfig = preload("res://scripts/online_config.gd")

var app
var transport: Transport
var config = ConfigFile.new()
var endpoint: LineEdit
var check_button: Button
var probe: HTTPRequest
var nickname: LineEdit
var code: LineEdit
var panel: PanelContainer
var lobby: Label
var heading: Label
var host_button: Button
var join_button: Button
var start_button: Button
var ready_button: Button
var capacity: OptionButton
var hud
var preview_elapsed := 0.0
var preview_pose := Transform3D.IDENTITY
var mode := ""
var pid := ""
var room := ""
var phase := ""
var revision := 0
var responsible := ""
var impacted := {}
var last_frame := []
var game
var recording
var order := []
var retry_at := 0
var background: Control


func _start_match() -> void:
	if mode != "coop":
		send({"action":"start"})
		return
	app.infinite_menu.configure_generation(func():
		if phase == "lobby" and not start_button.disabled:
			send({"action":"start","generation":app.infinite_menu.generation})
	,true)


func _ready() -> void:
	app = get_parent()
	layer = 45
	transport = Transport.new()
	add_child(transport)
	transport.received.connect(_receive)
	transport.offline.connect(_offline)
	config.load(PROFILE)
	if not config.has_section_key("user", "token"):
		config.set_value("user", "token", Crypto.new().generate_random_bytes(24).hex_encode())
		config.save(PROFILE)
	transport.device_id = config.get_value("user", "token")
	background = Control.new()
	background.set_script(preload("res://frontend/menu/stacked_backdrop.gd"))
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	background.hide()
	panel = PanelContainer.new()
	panel.visibility_changed.connect(func(): background.visible = panel.visible)
	panel.theme = Style.create()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var body = VBoxContainer.new()
	body.custom_minimum_size.x = 740
	body.add_theme_constant_override("separation", 16)
	panel.add_child(body)
	heading = _label(body, "Multiplayer", 34)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby = _label(body, "", 18)
	lobby.custom_minimum_size.y = 100
	lobby.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settings = app.menu.main_content.get_node("Options")
	_label(settings, "Player name", 15)
	nickname = _field(settings, "Player name", config.get_value("user", "name", "Player" + str(config.get_value("user","token")).left(4)))
	nickname.max_length = 18
	_label(settings, "Room and leaderboard server", 15)
	endpoint = _field(settings, "Nakama address", config.get_value("user", "nakama_url", OnlineConfig.default_url(OS.has_feature("editor"))))
	check_button = _button(settings, "Test connection", _check_connection)
	probe = HTTPRequest.new()
	probe.timeout = 5
	probe.max_redirects = 0
	probe.body_size_limit = 4096
	add_child(probe)
	probe.request_completed.connect(_checked)
	endpoint.text_changed.connect(func(_value):
		probe.cancel_request()
		_check_status("Test connection")
	)
	nickname.text_changed.connect(_save)
	endpoint.text_changed.connect(_save)
	capacity = OptionButton.new()
	body.add_child(capacity)
	host_button = _button(body, "Create room", func(): send({"action":"create", "mode":mode, "capacity":capacity.get_selected_id()}))
	code = _field(body, "Enter a friend's room code", "")
	code.max_length = 8
	join_button = _button(body, "Join room", func(): send({"action":"join","code":code.text.strip_edges()}))
	ready_button = _button(body, "Ready", func(): send({"action":"ready","ready":ready_button.text=="Ready"}))
	start_button = _button(body, "Start match", _start_match)
	_button(body, "Return to menu", leave)
	panel.hide()
	retry_at = Time.get_ticks_msec() + 30000


func _field(parent, placeholder, value) -> LineEdit:
	var field = LineEdit.new()
	field.placeholder_text = placeholder
	field.text = value
	field.context_menu_enabled = true
	field.tooltip_text = placeholder
	parent.add_child(field)
	return field


func _label(parent, caption, size) -> Label:
	var label = Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",size)
	parent.add_child(label)
	return label


func _button(parent, caption, callback) -> Button:
	var button = Button.new()
	button.text = caption
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func health_url(value: String) -> String:
	var base := value.strip_edges().trim_suffix("/")
	if not (base.begins_with("http://") or base.begins_with("https://")):
		return ""
	if base.get_slice("://", 1).get_slice("/", 0).is_empty():
		return ""
	return base + "/healthcheck"


func _check_connection() -> void:
	var url := health_url(_url())
	if url.is_empty():
		_check_status("Enter a full http:// or https:// address")
		return
	check_button.disabled = true
	check_button.text = "Checking server..."
	if probe.request(url) != OK:
		_check_status("Check the address and try again")


func _checked(result, status, _headers, body) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and status == 200 and body.get_string_from_utf8().strip_edges() == "{}":
		_check_status("Server reachable. Test again")
	else:
		_check_status("Cannot reach server. Retry")


func _check_status(message: String) -> void:
	check_button.disabled = false
	check_button.text = message


func _save(_value) -> void:
	config.set_value("user","name",nickname.text)
	config.set_value("user","nakama_url",endpoint.text)
	config.save(PROFILE)


func _url() -> String:
	if not OS.get_environment("STACKEM_URL").is_empty():
		return OS.get_environment("STACKEM_URL")
	return endpoint.text.strip_edges()


func open(index: int) -> void:
	mode = Modes.online_mode_id(index)
	heading.text = Modes.online_mode_name(index)
	lobby.text = Modes.ONLINE_MODES[index].description + "\nPlaying as " + nickname.text + ". Change your name or server in Settings."
	panel.show()
	code.text = ""
	code.show()
	join_button.show()
	host_button.show()
	start_button.hide()
	ready_button.hide()
	capacity.show()
	capacity.clear()
	host_button.disabled = true
	send({"action":"limits"})


func _clear_recording() -> void:
	if is_instance_valid(recording):
		if is_instance_valid(recording.actions):
			recording.actions.queue_free()
		recording.queue_free()
		recording = null


func leave() -> void:
	app.infinite_menu.close()
	_clear_recording()
	transport.reset()
	room = ""
	phase = ""
	panel.hide()
	hud = null
	game = null
	app._exit_to_menu()


func send(data: Dictionary) -> void:
	transport.player_name = nickname.text
	data["name"] = nickname.text
	transport.send(_url(), data)


func record_result(scope: String, count: int, height: int) -> void:
	config.set_value(scope, "last_count", count)
	config.set_value(scope, "last_height_cm", height)
	config.set_value(scope, "best_height_cm", maxi(height, config.get_value(scope, "best_height_cm", 0)))
	if config.save(PROFILE) != OK:
		push_warning("Unable to store the final Infinite score.")


func submit(height: int) -> void:
	if height <= 0:
		return
	config.set_value("user","pending",maxi(height,config.get_value("user","pending",0)))
	config.save(PROFILE)
	_retry_score()


func _retry_score() -> void:
	var value = config.get_value("user","pending",0)
	if value > 0:
		send({"action":"score","height":value})
	retry_at = Time.get_ticks_msec() + 30000


func _offline() -> void:
	var message = "Server unavailable. Check the address in Settings. Unsaved scores will retry."
	unavailable.emit(message)
	if room != "":
		app.infinite_menu.close()
		_clear_recording()
		room = ""
		phase = ""
		if is_instance_valid(game):
			game.queue_free()
			game = null
		panel.show()
		hud = null
		ready_button.hide()
		capacity.show()
		host_button.show()
		code.show()
		join_button.show()
		start_button.hide()
	lobby.text = message


func _process(delta: float) -> void:
	if Time.get_ticks_msec() >= retry_at:
		_retry_score()
	if phase != "playing" or not is_instance_valid(game) or not game.local_turn or game.round_locked:
		return
	preview_elapsed += delta
	if mode == "survival":
		if preview_elapsed >= 0.08 and not game.game_over:
			_standing_frame("preview")
		return
	if preview_elapsed >= 0.08 and game.current_stackable.global_transform != preview_pose:
		preview_elapsed = 0
		preview_pose = game.current_stackable.global_transform
		send({"action":"preview","revision":revision,"pose":game._transform_to_dictionary(preview_pose)})


func _receive(data: Dictionary) -> void:
	match data.get("event",""):
		"limits":
			capacity.clear()
			for n in range(int(data.minimum),int(data.maximum)+1):
				capacity.add_item("Capacity · %d players" % n,n)
			capacity.select(capacity.item_count-1)
			host_button.disabled = false
		"motion":
			if phase == "playing" and is_instance_valid(game) and game.competitive and data.owner != pid:
				game.terrain.view.receive(data)
		"preview":
			if phase == "playing" and is_instance_valid(game) and not game.competitive and not game.local_turn and data.revision == revision and not game.current_stackable.is_dropped:
				if mode == "survival":
					_follow_frame(data)
				else:
					game.current_stackable.apply_manual_transform(game._dictionary_to_transform(data.pose))
		"scores":
			scores_received.emit(data)
		"saved":
			if data.height >= config.get_value("user","pending",0):
				config.set_value("user","pending",0)
				config.save(PROFILE)
		"error":
			lobby.text = data.message
		"joined":
			pid = data.id
			room = data.code
			mode = data.mode
			phase = "lobby"
			host_button.hide()
			capacity.hide()
			join_button.hide()
			code.hide()
			heading.text = Modes.online_mode_name(Modes.online_mode_ids().find(mode)) + "   /   " + room
		"state":
			if not room.is_empty():
				_state(data)


func _state(data: Dictionary) -> void:
	if mode == "survival" and phase == "finished":
		return
	if phase == "playing" and mode == "survival":
		if int(data.revision) < revision or (data.has("tower") and int(data.revision) == revision):
			return
	responsible = data.get("responsible","")
	phase = data.phase
	var names = PackedStringArray()
	var me = {}
	var race = mode in ["pieces","height"]
	for p in data.players:
		if p.id == pid:
			me = p
		var label = p.name + (" (you)" if p.id == pid else "")
		if phase == "lobby":
			label += "  ·  Ready" if p.ready else "  ·  Waiting"
		elif race:
			label += "  ·  %d stacked  ·  %.2f m  ·  Peak %.2f m" % [p.count,p.height/100.0,p.peak/100.0]
		names.append(label)
	if me.is_empty():
		return
	if phase == "lobby":
		var countdown := int(data.get("countdown",0))
		heading.text = "Starting in %d" % countdown if countdown else Modes.online_mode_name(Modes.online_mode_ids().find(mode)) + "   /   " + room
		ready_button.disabled = countdown > 0
		start_button.visible = data.players[0].id == pid
		start_button.disabled = not data.can_start
		ready_button.show()
		ready_button.text = "Unready" if me.ready else "Ready"
		lobby.text = "%d / %d connected  ·  Share the room code with friends.\n" % [names.size(),data.capacity] + "\n".join(names)
		return
	ready_button.hide()
	start_button.hide()
	if phase == "finished":
		app.infinite_menu.close()
		if is_instance_valid(recording):
			var collapsed: bool = (mode == "coop" and data.best < 999900) or data.get("collapse",false)
			recording.finish(heading.get_parent(),not collapsed)
		if mode == "coop":
			record_result("coop", int(data.get("settled_count",0)), int(data.best))
		panel.show()
		heading.text = data.result
		lobby.text = "\n".join(names)
		if is_instance_valid(game):
			game.queue_free()
			game = null
		return
	panel.hide()
	revision = int(data.revision)
	if data.has("order"):
		order = data.order
	if data.has("start") or data.has("tower"):
		_new_game()
		if race:
			game.terrain = preload("res://frontend/multiplayer/race_board.gd").new()
			game.add_child(game.terrain)
			game.terrain.begin(game,self,data)
		else:
			var tower_entries: Array = data.tower if data.get("tower") is Array else []
			if mode == "coop" and order.size() > 1:
				game.run.settings = data.get("generation",game.Draw.OPTIONS).duplicate(true)
				game.run.match_seed = int(data.seed)
				var index := int(data.settled_count)
				var previous_band := int(tower_entries.back().get("band",-1)) if not tower_entries.is_empty() else -1
				game.run.current = game.Draw.shared(order[0],game.run.match_seed,index,game.run.settings,previous_band)
				game.run.upcoming = game.Draw.shared(order[1],game.run.match_seed,index+1,game.run.settings,game.Draw.band_of(game.run.current,game.run.settings))
			game.begin_shared(tower_entries, order[0], pid == data.turn, self, mode == "coop", int(data.settled_count), int(data.origin_y), int(data.best), int(data.elite_at))
			preview_pose = Transform3D.IDENTITY
			preview_elapsed = 1
			if mode == "survival":
				impacted.clear()
				last_frame.clear()
				if data.get("held") is Dictionary:
					var held = game._dictionary_to_transform(data.held)
					var piece = game.current_stackable
					if piece.test_move(held,Vector3.UP * 0.001,null,0.001,true):
						held.origin.y = maxf(held.origin.y, piece.position.y)
					piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
					piece.global_transform = held
					piece.sync_manual_transform()
					piece.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
				if game.local_turn:
					game.current_stackable.controlled_impulse.connect(_impact)
					_standing_frame("preview")
		hud = preload("res://frontend/multiplayer/round_hud.gd").new()
		hud.setup(game,self)
	if not is_instance_valid(game):
		return
	if race:
		game.terrain.accept(data,me)
	elif data.has("drop") and mode == "coop":
		game.round_locked = true
		if game.infinite_together and data.drop.has("physics"):
			game.run.apply_physics(game.current_stackable,data.drop.physics)
		game.current_stackable.apply_manual_transform(game._dictionary_to_transform(data.drop))
		game.current_stackable.commit_drop()
		if pid == data.turn:
			_settle_shared(game, revision)
	hud.refresh(data,me)


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()


func _new_game() -> void:
	game = app._replace_game(false)
	game.network_round = true
	# Keep the collapse recorder alive when the turn board is replaced.
	if not is_instance_valid(recording):
		recording = game.replay
		recording.reparent(self)
	else:
		game.replay.set_process(false)
		recording.film.attach(game)
	game.get_node("GameHUD/RestartButton").hide()
	game.get_node("GameHUD/ResultPanel/Content/Restart").hide()
	game.exit_requested.disconnect(app._exit_to_menu)
	game.exit_requested.connect(leave)
	game.tower_lost.connect(_lost)
	app.audio_manager.play_gameplay_music()


func request_local_drop(_index, _asset, drop_pose) -> void:
	if not game.round_locked and game.local_turn:
		game.round_locked = true
		game.current_stackable.set_input_enabled(false)
		if mode == "survival":
			_standing_frame("drop")
			return
		var pose = game._transform_to_dictionary(drop_pose)
		if game.infinite_together:
			pose.physics = game.run.physics(game.current_stackable)
		send({"action":"drop","pose":pose,"revision":revision})


func _settle_shared(board, turn: int) -> void:
	var frames := 0
	while true:
		frames += 1
		await get_tree().physics_frame
		if not is_instance_valid(board) or game != board or board.game_over or revision != turn:
			return
		if board.infinite_together and frames > 15 * Engine.physics_ticks_per_second:
			_lost("Unstable tower")
			return
		if not board.current_stackable.has_contacted:
			continue
		if board.run.settled(board):
			if board.infinite_together:
				board.secure_settled_layers(board.dropped_count)
			var poses = []
			for piece in board.stackable_objects:
				var pose = board._transform_to_dictionary(piece.global_transform)
				if board.infinite_together and not piece.freeze:
					pose.physics = board.run.physics(piece)
				if not board.infinite_together:
					var b = piece.global_basis
					pose.basis = [b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z]
				poses.append(pose)
			var message = {"action":"settled","revision":turn,"height":board.get_tower_height_cm(),"poses":poses}
			if board.infinite_together:
				message.origin_y = board.run.origin_y
				message.band = int(board.run.current.get("band",-1))
			send(message)
			return


func _standing_frame(action: String) -> void:
	var poses := []
	for body in game.stackable_objects:
		if not body.is_dropped:
			continue
		var value = game._transform_to_dictionary(body.global_transform)
		var b = body.global_basis
		value.basis = [b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z]
		value.id = body.multiplayer_piece_index
		var v = body.linear_velocity
		var w = body.angular_velocity
		value.linear = [v.x,v.y,v.z]
		value.angular = [w.x,w.y,w.z]
		value.sleeping = body.sleeping
		poses.append(value)
	preview_elapsed = 0
	var held = game.current_stackable.global_transform
	if action == "preview" and held == preview_pose and poses == last_frame:
		return
	last_frame = poses
	preview_pose = held
	send({"action":action,"revision":revision,"pose":game._transform_to_dictionary(held),
		"height":game.get_tower_height_cm(),"poses":poses})


func _follow_frame(data: Dictionary) -> void:
	if data.get("frame") is Array:
		for i in data.frame.size():
			var body = game.stackable_objects[i]
			if body.multiplayer_piece_index != int(data.frame[i].id):
				return
			body.global_transform = game._dictionary_to_transform(data.frame[i].pose)
	game.current_stackable.global_transform = game._dictionary_to_transform(data.pose)


func _impact(body, impulse: Vector3, _point: Vector3) -> void:
	if impacted.has(body) or impulse.is_zero_approx() or game.round_locked:
		return
	impacted[body] = body.multiplayer_piece_index
	send({"action":"impact","revision":revision,"id":body.multiplayer_piece_index,
		"impulse":[impulse.x,impulse.y,impulse.z]})


func _physics_process(_delta: float) -> void:
	if mode != "survival" or phase != "playing" or not is_instance_valid(game) or not game.local_turn:
		return
	# Follow momentum through actual contacts. A stationary touch or a
	# distant piece falling independently does not implicate the holder.
	for body in impacted.keys():
		if not is_instance_valid(body) or body.sleeping:
			impacted.erase(body)
			continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state:
			continue
		for i in state.get_contact_count():
			var other = state.get_contact_collider_object(i)
			if other is RigidBody3D and other.is_dropped and not other.sleeping:
				var impulse := state.get_contact_impulse(i)
				if impulse.length() > 0.05 * other.mass:
					impacted[other] = impacted[body]


func _lost(_reason) -> void:
	if not game.local_turn:
		return
	var message := {"action":"lost","revision":revision}
	if mode == "survival":
		message["affected"] = impacted.get(game.loss_piece,0)
		message["held"] = game._transform_to_dictionary(game.current_stackable.global_transform)
	send(message)
