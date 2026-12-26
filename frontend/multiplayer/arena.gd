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
var player_name := "Guest"
var code: LineEdit
var stage
var selector: OptionButton
var actions: HFlowContainer
var navigation: HFlowContainer
var party_state := {}
var avatar := "orange"
var panel: PanelContainer
var lobby: Label
var lobby_name: Label
var heading: Label
var host_button: Button
var public_button: Button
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
var play_again: Button
var result_home: Button
var coop_reward_piece_mark := 0
var coop_reward_height_mark := 0
var match_started_msec := 0


func _start_match() -> void:
	var request := {"action":"start","auto_lock":app.infinite_menu.Prefs.values.get("auto_lock",false)}
	if mode != "coop" or party_state.get("mode_id",mode) == "coop_high_rise":
		send(request)
		return
	app.infinite_menu.configure_generation(func():
		if phase == "lobby" and not start_button.disabled:
			request.generation = app.infinite_menu.generation
			send(request)
	,true)


func _ready() -> void:
	app = get_parent()
	navigation = HFlowContainer.new()
	actions = HFlowContainer.new()
	selector = OptionButton.new()
	stage = preload("res://frontend/multiplayer/party_stage.gd").new()
	layer = 45
	transport = Transport.new()
	add_child(transport)
	transport.received.connect(_receive)
	transport.offline.connect(_offline)
	config.load(PROFILE)
	avatar = config.get_value("user","avatar","orange")
	app.contacts.avatar_changed.connect(set_avatar)
	if not config.has_section_key("user", "token"):
		config.set_value("user", "token", Crypto.new().generate_random_bytes(24).hex_encode())
		config.save(PROFILE)
	transport.device_id = config.get_value("user", "token")
	background = ColorRect.new()
	background.color = Color("091d24")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	background.hide()
	panel = PanelContainer.new()
	panel.theme = Style.create()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	panel.add_child(body)
	body.add_child(navigation)
	_label(navigation, "STACK'EM", 38).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_name = _label(navigation, player_name, 24)
	var bold := FontVariation.new()
	bold.base_font = Style.FONT
	bold.variation_embolden = 0.8
	lobby_name.add_theme_font_override("font", bold)
	_button(navigation,"Avatar",_cycle_avatar)
	_button(navigation,"Friends",app.contacts.open_contacts)
	_button(navigation,"Settings",app.infinite_menu.settings)
	_button(navigation,"Back",leave)
	heading = _label(body, "Multiplayer", 30)
	body.add_child(stage)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.populate([{"id":"","name":player_name,"avatar":avatar,"ready":true}], "")
	stage.invite.connect(_invite)
	stage.customize.connect(_cycle_avatar)
	panel.visibility_changed.connect(func():
		background.visible = panel.visible and phase != "finished"
		for item in [navigation,stage,actions]:
			item.visible = phase != "finished"
	)
	play_again = Button.new()
	play_again.text = "Play again"
	play_again.hide()
	play_again.pressed.connect(_play_again)
	body.add_child(play_again)
	var home := Button.new()
	result_home = home
	home.text = "Main menu"
	home.hide()
	home.name = "ResultHome"
	home.pressed.connect(leave)
	body.add_child(home)
	panel.visibility_changed.connect(func(): home.visible = panel.visible and phase == "finished")
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby = _label(body, "", 18)
	lobby.custom_minimum_size.y = 48
	lobby.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settings = app.menu.main_content.get_node("Options")
	_label(settings, "Player name is set in your profile.", 15)
	nickname = _field(settings, "Player name", player_name)
	nickname.hide()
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
	body.add_child(actions)
	actions.add_theme_constant_override("h_separation",12)
	actions.add_theme_constant_override("v_separation",12)
	actions.add_child(selector)
	for index in Modes.online_mode_ids().size():
		selector.add_item(Modes.online_mode_name(index))
	selector.item_selected.connect(_configure_party)
	capacity = OptionButton.new()
	actions.add_child(capacity)
	capacity.item_selected.connect(_configure_party)
	host_button = _button(actions, "Create room", func(): send({"action":"create", "mode":mode, "capacity":capacity.get_selected_id()}))
	public_button = _button(actions, "PLAY", _public_search)
	public_button.theme_type_variation = &"PrimaryButton"
	public_button.tooltip_text = "Find a public game"
	public_button.custom_minimum_size.x = 210
	code = _field(actions, "Room code", "")
	code.max_length = 8
	code.custom_minimum_size.x = 175
	join_button = _button(actions, "Join room", func(): send({"action":"join","code":code.text.strip_edges()}))
	ready_button = _button(actions, "Ready", func(): send({"action":"ready","ready":ready_button.text=="Ready"}))
	start_button = _button(actions, "PLAY", _start_match)
	start_button.theme_type_variation = &"PrimaryButton"
	start_button.custom_minimum_size.x = 210
	panel.resized.connect(_layout_lobby)
	_layout_lobby()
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


func _play_again() -> void:
	send({"action":"return"})


func open(index: int) -> void:
	play_again.hide()
	result_home.hide()
	coop_reward_piece_mark = 0
	coop_reward_height_mark = 0
	mode = Modes.online_mode_id(index)
	selector.select(index)
	_reset_party()
	heading.text = Modes.online_mode_name(index)
	lobby.text = Modes.ONLINE_MODES[index].description + "\nFind a public game or create a private room."
	panel.show()
	code.text = ""
	code.show()
	join_button.show()
	host_button.show()
	public_button.show()
	start_button.hide()
	ready_button.hide()
	capacity.show()
	capacity.clear()
	host_button.disabled = true
	public_button.disabled = true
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
	data["avatar"] = avatar
	transport.send(_url(), data)


func set_player_name(new_name: String) -> void:
	player_name = new_name
	if new_name == "Guest":
		set_avatar(config.get_value("user","avatar","orange"))
	if is_instance_valid(nickname):
		nickname.text = new_name
	if is_instance_valid(lobby_name):
		lobby_name.text = new_name


func record_result(scope: String, count: int, height: int, details: Dictionary = {}) -> void:
	var history: Array = config.get_value(scope, "history", [])
	var entry := details.duplicate(true)
	entry.merge({"count":count, "score":height, "date":Time.get_datetime_string_from_system()}, true)
	history.append(entry)
	history.sort_custom(func(a, b): return int(a.score) > int(b.score))
	if history.size() > 100:
		history.resize(100)
	config.set_value(scope, "history", history)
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
		public_button.show()
		code.show()
		join_button.show()
		start_button.hide()
	_reset_party()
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
			if capacity.item_count > 0:
				capacity.select(0)
			host_button.disabled = false
			public_button.disabled = false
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
			public_button.hide()
			capacity.hide()
			join_button.hide()
			code.hide()
			heading.text = Modes.online_mode_name(Modes.online_mode_ids().find(mode)) + "   /   " + room
		"state":
			if not room.is_empty():
				_state(data)


var countdown_label: Label


func _confirm_loaded(board, epoch: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if phase == "loading" and is_instance_valid(board) and board == game:
		send({"action":"loaded","epoch":epoch})


func apply_shared_rules(data: Dictionary, run) -> void:
	run.variant = 1 if data.rules_id == "coop_high_rise" else 2
	run.auto_lock = data.get("auto_lock", false)


func decode_shared_draws(run, assets: Array, draws: Array, count: int) -> bool:
	# High Rise chooses its next piece from the settled support surface.
	var required := 1 if run.variant == 1 else 2
	if draws.size() != required or assets.size() != required:
		return false
	var decoded := []
	for i in required:
		var spec := preload("res://scripts/piece_draw.gd").from_wire(draws[i],count+i+1)
		if spec.is_empty() or assets[i] != "native:" + spec.shape:
			return false
		decoded.append(spec)
	run.current = decoded[0]
	run.upcoming = decoded[1] if required == 2 else {}
	return true


func _state(data: Dictionary) -> void:
	mode = data.get("mode",mode)
	if mode == "coop_high_rise":
		mode = "coop"
	if mode == "survival" and phase == "finished" and data.phase == "finished":
		return
	if phase == "playing" and mode == "survival" and data.phase == "playing":
		if int(data.revision) < revision or (data.has("tower") and int(data.revision) == revision):
			return
	responsible = data.get("responsible","")
	if phase != "playing" and data.phase == "playing":
		match_started_msec = Time.get_ticks_msec()
		if is_instance_valid(game) and is_instance_valid(countdown_label):
			game.process_mode = Node.PROCESS_MODE_INHERIT
			countdown_label.text = "GO!"
			get_tree().create_timer(0.65).timeout.connect(countdown_label.queue_free)
	var began_play: bool = phase == "loading" and data.phase == "playing"
	phase = data.phase
	if began_play and is_instance_valid(game) and game.competitive:
		game.terrain.start_play()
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
		if is_instance_valid(game):
			app.infinite_menu.close()
			_clear_recording()
			game.queue_free()
			game = null
			hud = null
			panel.show()
			play_again.hide()
			result_home.hide()
		if is_instance_valid(countdown_label):
			countdown_label.queue_free()
		var countdown := int(data.get("countdown",0))
		heading.text = "Starting in %d" % countdown if countdown else Modes.online_mode_name(Modes.online_mode_ids().find(mode)) + "   /   " + room
		ready_button.disabled = countdown > 0
		start_button.visible = data.players[0].id == pid
		start_button.disabled = not data.can_start
		ready_button.visible = not data.get("public", false)
		if data.get("public", false):
			start_button.hide()
		ready_button.text = "Unready" if me.ready else "Ready"
		lobby.text = ("%d / %d connected · Starting when full.\n" if data.get("public", false) else "%d / %d connected · Share the room code with friends.\n") % [names.size(),data.capacity] + "\n".join(names)
		room = data.get("code",room)
		render_party(data)
		return
	ready_button.hide()
	start_button.hide()
	if phase == "finished":
		app.infinite_menu.close()
		if is_instance_valid(recording):
			var collapsed: bool = (mode == "coop" and data.best < 999900) or data.get("collapse",false)
			recording.finish(heading.get_parent(),not collapsed)
		var powers: Dictionary = data.get("powers", {})
		var count := int(data.get("settled_count",0)) if mode == "coop" else int(me.get("best_count",me.get("count",0)))
		var details := {"pieces":count,"elapsed_ms":maxi(0,Time.get_ticks_msec()-match_started_msec),
			"powers":{"swap":0,"undo":0,"lock":1-int(powers.get("lock_left",1)),"glue":1-int(powers.get("glue_left",1))}}
		record_result(Modes.board_scope(data.rules_id), count, int(data.best) if mode == "coop" else int(me.get("peak",0)), details)
		panel.show()
		background.hide()
		play_again.show()
		result_home.show()
		heading.text = data.result
		lobby.text = "\n".join(names)
		return
	panel.hide()
	revision = int(data.revision)
	if data.has("order"):
		order = data.order
	if phase == "loading" and not data.has("order"):
		if is_instance_valid(countdown_label) and data.has("countdown"):
			countdown_label.text = str(int(data.countdown))
		return
	if phase == "loading" or data.has("tower"):
		_new_game()
		if race:
			game.terrain = preload("res://frontend/multiplayer/race_board.gd").new()
			game.add_child(game.terrain)
			game.terrain.begin(game,self,data)
		else:
			var tower_entries: Array = data.tower if data.get("tower") is Array else []
			if mode == "coop":
				apply_shared_rules(data, game.run)
				game.run.settings = data.get("generation",game.Draw.OPTIONS).duplicate(true)
				game.run.match_seed = int(data.seed)
				var index := int(data.settled_count)
				var draws: Array = data.recipes if data.get("recipes") is Array else []
				if not decode_shared_draws(game.run, order, draws, index):
					leave()
					return
				for i in tower_entries.size():
					var entry = tower_entries[i]
					entry.spec = game.Draw.from_wire(entry.get("recipe"),index-tower_entries.size()+i+1)
					if entry.spec.is_empty() or entry.piece != "native:" + entry.spec.shape:
						leave()
						return
			game.shared_mode_id = str(data.rules_id)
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
		if phase == "loading":
			game.process_mode = Node.PROCESS_MODE_DISABLED
			countdown_label = Label.new()
			countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			countdown_label.text = "Waiting for players…"
			countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			countdown_label.add_theme_font_size_override("font_size",64)
			countdown_label.add_theme_constant_override("outline_size",10)
			add_child(countdown_label)
			countdown_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_confirm_loaded(game,int(data.epoch))
	if not is_instance_valid(game):
		return
	if mode == "coop":
		var powers: Dictionary = data.get("powers", {})
		var was_armed: bool = game.glue_armed
		game.lock_left = int(powers.get("lock_left", 1))
		game.glue_left = int(powers.get("glue_left", 1))
		game.glue_armed = bool(powers.get("glue_armed", false))
		game.coop_power_pending = false
		if game.glue_armed and not was_armed:
			game.sfx_requested.emit("power")
			game._show_toast("Glue ready for the next drop!", 2.0)
		if data.get("power_poses") is Array:
			var poses: Array = data.power_poses
			if poses.size() == game.stackable_objects.size() - 1:
				for i in poses.size():
					var piece = game.stackable_objects[i]
					piece.global_transform = game._dictionary_to_transform(poses[i].pose)
					piece.sync_manual_transform()
					game._freeze_power_piece(piece)
				game.sfx_requested.emit("power")
				game._show_toast("Tower locked in place!", 2.0)
		game.reward_piece_mark = coop_reward_piece_mark
		game.reward_height_mark = coop_reward_height_mark
		game.run.count = int(data.get("settled_count", game.run.count))
		game.best_height = int(data.get("best", game.best_height))
		game._check_milestones()
		coop_reward_piece_mark = game.reward_piece_mark
		coop_reward_height_mark = game.reward_height_mark
		game._update_tools()
	if race:
		game.terrain.accept(data,me)
	elif data.has("drop") and mode == "coop":
		game.round_locked = true
		if data.get("drop_glue", false):
			game.current_stackable.set_meta("glue_pending", true)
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


func request_coop_power(power: String) -> void:
	if mode != "coop" or not is_instance_valid(game) or not game.local_turn or game.round_locked:
		return
	var message := {"action":"power", "power":power, "revision":revision}
	if power == "lock":
		var poses := []
		for piece in game.stackable_objects:
			if piece.is_dropped:
				var value = game._transform_to_dictionary(piece.global_transform)
				value.physics = game.run.physics(piece)
				poses.append(value)
		message.poses = poses
	send(message)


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
		if board.current_stackable.has_meta("glue_pending"):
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
				if board.run.variant == 1:
					message.support = clampf(board.Faces.available(board),0.0,1.0)
				var contacts: Array = board.current_stackable.get_meta("glue_targets", [])
				if not contacts.is_empty():
					var target = contacts[0]
					if target == board.get_node("Ground"):
						message.glue_target = 0
					else:
						var slot: int = board.stackable_objects.find(target)
						if slot < 0:
							_lost("Missing glue contact")
							return
						message.glue_target = board.dropped_count - poses.size() + slot + 1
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


func _reset_party():
	party_state.clear()
	selector.disabled = false
	capacity.disabled = false
	for index in capacity.item_count:
		capacity.set_item_disabled(index,false)
	public_button.text = "PLAY"
	stage.populate([{"name":player_name,"id":"","ready":true,"avatar":avatar}], "")


func _configure_party(_index: int):
	var selected_mode = Modes.online_mode_id(selector.selected)
	if room.is_empty():
		mode = selected_mode
		heading.text = Modes.online_mode_name(selector.selected)
		lobby.text = Modes.ONLINE_MODES[selector.selected].description
	else:
		send({"action":"configure","mode":selected_mode,"capacity":capacity.get_selected_id()})


func _public_search():
	lobby.text = "Searching for a public game..."
	if room.is_empty():
		send({"action":"public","mode":mode,"capacity":capacity.get_selected_id()})
	else:
		send({"action":"cancel" if party_state.get("queued",false) else "queue"})


func _invite():
	if room.is_empty():
		if not host_button.disabled:
			host_button.pressed.emit()
	else:
		DisplayServer.clipboard_set(room)
		lobby.text = "Room code copied. Share " + room + " with a friend."


func _cycle_avatar():
	var choices = stage.COLORS.keys()
	var next = choices[(choices.find(avatar)+1) % choices.size()]
	if app.contacts.token.is_empty():
		config.set_value("user","avatar",next)
		config.save(PROFILE)
		set_avatar(next)
	else:
		var result = await app.contacts.call_social("avatar",{"avatar":next})
		if result.get("ok",false):
			set_avatar(next)
		else:
			lobby.text = result.get("error","Could not save avatar.")


func set_avatar(value: String):
	avatar = value if preload("res://frontend/multiplayer/party_stage.gd").COLORS.has(value) else "orange"
	if not is_instance_valid(stage) or not stage.is_node_ready():
		return
	if room.is_empty():
		_reset_party()
	elif phase == "lobby":
		send({"action":"avatar"})


func render_party(data: Dictionary):
	party_state = data
	capacity.show()
	stage.populate(data.players,pid)
	var leader = data.players[0].id == pid
	var queued = data.get("queued",false)
	var locked = not leader or queued or data.get("public",false) or data.get("countdown",0) > 0
	selector.disabled = locked
	capacity.disabled = locked
	var selected_id = "coop_high_rise" if data.get("mode_id") == "coop_high_rise" else mode
	selector.select(Modes.online_mode_ids().find(selected_id))
	if not data.get("countdown",0):
		heading.text = Modes.online_mode_name(selector.selected)
	capacity.select(capacity.get_item_index(int(data.capacity)))
	for index in capacity.item_count:
		capacity.set_item_disabled(index,capacity.get_item_id(index) < data.players.size())
	public_button.visible = leader and not data.get("public",false) and not data.get("countdown",0)
	public_button.text = "Cancel search" if queued else "Find public game"
	if data.get("public",false):
		lobby.text = "Starting when full."
	elif queued:
		lobby.text = "Searching for a public game..."
	else:
		lobby.text = "Room code  ·  " + room + "     /     Share this code with friends."


func _layout_lobby():
	var portrait = panel.size.y > panel.size.x
	for row in [navigation,actions]:
		for control in row.get_children():
			if control is BaseButton or control is LineEdit:
				control.add_theme_font_size_override("font_size",46 if portrait else 22)
			elif control is Label:
				control.add_theme_font_size_override("font_size",54 if portrait else 30)
	heading.add_theme_font_size_override("font_size",54 if portrait else 30)
	lobby.add_theme_font_size_override("font_size",42 if portrait else 20)
	code.custom_minimum_size.x = 380 if portrait else 175
