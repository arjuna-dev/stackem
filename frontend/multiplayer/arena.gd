extends CanvasLayer

signal scores_received(result: Dictionary)
signal unavailable(message: String)
const Modes = preload("res://game_modes.gd")
const Style = preload("res://frontend/menu/stackem_theme.gd")
const PROFILE = "user://arena.cfg"

const Transport = preload("res://frontend/multiplayer/nakama_arena.gd")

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
var hud: Label
var mode := ""
var pid := ""
var room := ""
var phase := ""
var revision := 0
var attempt := 0
var game
var recording
var order := []
var retry_at := 0
var background: Control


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
	endpoint = _field(settings, "Nakama address", config.get_value("user", "nakama_url", Transport.LOCAL))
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
	host_button = _button(body, "Create room", func(): send({"action":"create", "mode":mode}))
	code = _field(body, "Enter a friend's room code", "")
	code.max_length = 8
	join_button = _button(body, "Join room", func(): send({"action":"join","code":code.text.strip_edges()}))
	start_button = _button(body, "Start match", func(): send({"action":"start"}))
	_button(body, "Return to menu", leave)
	hud = Label.new()
	hud.theme = panel.theme
	hud.add_theme_color_override("font_outline_color",Color.BLACK)
	hud.add_theme_constant_override("outline_size",5)
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.anchor_right = 1
	hud.offset_left = 200
	hud.offset_right = -200
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.anchor_top = 1
	hud.anchor_bottom = 1
	hud.offset_top = -88
	hud.offset_bottom = -5
	hud.hide()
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


func _clear_recording() -> void:
	if is_instance_valid(recording):
		if is_instance_valid(recording.actions):
			recording.actions.queue_free()
		recording.queue_free()
		recording = null


func leave() -> void:
	_clear_recording()
	transport.reset()
	room = ""
	phase = ""
	panel.hide()
	hud.hide()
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
		_clear_recording()
		room = ""
		phase = ""
		if is_instance_valid(game):
			game.queue_free()
			game = null
		panel.show()
		hud.hide()
		host_button.show()
		code.show()
		join_button.show()
		start_button.hide()
	lobby.text = message


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= retry_at:
		_retry_score()


func _receive(data: Dictionary) -> void:
	match data.get("event",""):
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
			join_button.hide()
			code.hide()
			heading.text = Modes.online_mode_name(Modes.online_mode_ids().find(mode)) + "   /   " + room
		"state":
			if not room.is_empty():
				_state(data)


func _state(data: Dictionary) -> void:
	phase = data.phase
	var names = PackedStringArray()
	var me = {}
	var active = ""
	var race = mode in ["pieces","height"]
	for p in data.players:
		if p.id == pid:
			me = p
		if p.id == data.turn:
			active = p.name
		var label = p.name + (" (you)" if p.id == pid else "")
		if phase != "lobby" and mode != "coop":
			label += "  %d lives" % int(p.lives)
			if race:
				label += "  %d pcs  %.2f m" % [int(p.count),p.height/100.0]
		names.append(label)
	if me.is_empty():
		return
	if phase == "lobby":
		start_button.visible = data.players[0].id == pid
		lobby.text = "Share the code with friends on this server.\n" + "    /    ".join(names)
		return
	if phase == "finished":
		# Keep the last view for everyone, including ties and shared wins.
		if is_instance_valid(recording):
			recording.finish(heading.get_parent(), true)
		if mode == "coop":
			record_result("coop", int(data.get("settled_count",0)), int(data.best))
		hud.hide()
		panel.show()
		start_button.hide()
		heading.text = data.result
		lobby.text = "\n".join(names)
		if is_instance_valid(game):
			game.queue_free()
			game = null
		return
	panel.hide()
	hud.show()
	revision = int(data.revision)
	if data.has("order"):
		order = data.order
	if race:
		if data.has("start") or attempt != int(me.attempt):
			attempt = int(me.attempt)
			if me.lives > 0:
				_new_game()
				game.start_local_game("race",0,0,order)
				game.terrain.refill_enabled = mode == "height"
				game.stack_settled.connect(_race_settled)
			elif is_instance_valid(game):
				game._fail_local_game("Out of lives")
		hud.text = "%s    %d:%02d\n%s" % ["Most pieces" if mode=="pieces" else "Highest tower", int(data.seconds)/60,int(data.seconds)%60,"    /    ".join(names)]
		if me.lives == 0:
			hud.text += "\nOut of lives. Waiting for results."
		return
	hud.text = "Turn: %s     Best: %.2f m\n%s" % [active,data.best/100.0,"    /    ".join(names)]
	if mode == "coop":
		hud.text = "Turn: %s\n%s" % [active, "    /    ".join(names)]
	if data.has("start") or data.has("tower"):
		_new_game()
		game.begin_shared(data.tower if data.get("tower") is Array else [], order[0], pid == data.turn, self, mode == "coop", int(data.get("settled_count", -1)), int(data.get("origin_y",0)), int(data.best), int(data.get("elite_at",0)))
	elif data.has("drop") and is_instance_valid(game):
		if game.infinite_together and data.drop.has("physics"):
			game.run.apply_physics(game.current_stackable, data.drop.physics)
		game.current_stackable.apply_manual_transform(game._dictionary_to_transform(data.drop))
		game.current_stackable.commit_drop()
		if pid == data.turn:
			_settle_shared(game, revision)


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()


func _new_game() -> void:
	game = app._replace_game(false)
	game.network_round = true
	# The board is replaced on each shared turn and race attempt.
	if not is_instance_valid(recording):
		recording = game.replay
		recording.reparent(self)
	else:
		game.replay.set_process(false)
		recording.board = game
	game.get_node("GameHUD/RestartButton").hide()
	game.get_node("GameHUD/ResultPanel/Content/Restart").hide()
	game.exit_requested.disconnect(app._exit_to_menu)
	game.exit_requested.connect(leave)
	game.tower_lost.connect(_lost)
	app.audio_manager.play_gameplay_music()


func request_local_drop(_index, _asset, transform) -> void:
	if not game.round_locked and game.local_turn:
		game.round_locked = true
		game.current_stackable.set_input_enabled(false)
		var pose = game._transform_to_dictionary(transform)
		if game.infinite_together:
			pose.physics = game.run.physics(game.current_stackable)
		send({"action":"drop","pose":pose,"revision":revision})


func _settle_shared(board, turn: int) -> void:
	var stable = 0
	for frame in (15 * Engine.physics_ticks_per_second if board.infinite_together else 900):
		await get_tree().physics_frame
		if not is_instance_valid(board) or game != board or board.game_over or revision != turn:
			return
		if not board.current_stackable.has_contacted:
			continue
		stable = stable + 1 if board.is_tower_settled(0.22) else 0
		if (board.run.settled(board) if board.infinite_together else stable >= 25):
			if board.infinite_together:
				board.secure_settled_layers(board.dropped_count)
			var poses = []
			for piece in board.stackable_objects:
				var pose = board._transform_to_dictionary(piece.global_transform)
				if board.infinite_together and not piece.freeze:
					pose.physics = board.run.physics(piece)
				poses.append(pose)
			var message = {"action":"settled","revision":turn,"height":board.get_tower_height_cm(),"poses":poses}
			if board.infinite_together:
				message.origin_y = board.run.origin_y
				message.support = board.Faces.available(board)
			send(message)
			return
	_lost("Unstable tower")


func _race_settled(count, height) -> void:
	send({"action":"settled","count":count,"height":height,"attempt":attempt})


func _lost(_reason) -> void:
	if mode in ["height","pieces"] or game.local_turn:
		send({"action":"lost","revision":revision,"attempt":attempt})
