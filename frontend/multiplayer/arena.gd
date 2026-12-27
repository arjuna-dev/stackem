extends CanvasLayer

signal scores_received(result: Dictionary)
signal unavailable(message: String)
const Modes = preload("res://game_modes.gd")
const Style = preload("res://frontend/menu/stackem_theme.gd")
const Portrait = preload("res://frontend/multiplayer/avatar_art.gd")
const AvatarPicker = preload("res://frontend/multiplayer/avatar_picker.gd")
const ModePicker = preload("res://frontend/multiplayer/mode_picker.gd")
const PartyCapacity = preload("res://frontend/multiplayer/party_capacity.gd")
const JoinDialog = preload("res://frontend/multiplayer/room_join.gd")
const PROFILE = "user://arena.cfg"

const Transport = preload("res://frontend/multiplayer/nakama_arena.gd")
const OnlineConfig = preload("res://scripts/online_config.gd")

var app
var transport: Transport
var config = ConfigFile.new()

var nickname: LineEdit
var player_name := "Guest"
var code: LineEdit
var stage
var selector: ModePicker.Card
var mode_picker: ModePicker
var join_dialog: JoinDialog
var join_room_button: Button
var actions: VBoxContainer
var navigation: HFlowContainer
var party_state := {}
var avatar := "orange"
var avatar_picker
var next_invite := ""
var avatar_revision := 0
var invite_epoch := 0
var invite_hint := ""
var is_creating := false
var panel: PanelContainer
var lobby: Label
var lobby_name: Label
var collection
var heading: Label
var host_button: Button
var public_button: Button
var join_button: Button
var start_button: Button
var ready_button: Button
var capacity: PartyCapacity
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
var follow_targets: Array = []
var follow_tower: Array = []
var last_tower_frame: Array = []
var tower_elapsed := 0.0
var follow_preview: Variant = null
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
var round_epoch := 0
var rematch_ready := false
var requested_vote: Variant = null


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
	actions = VBoxContainer.new()
	selector = ModePicker.Card.new()
	stage = preload("res://frontend/multiplayer/party_stage.gd").new()
	layer = 45
	transport = Transport.new()
	add_child(transport)
	transport.received.connect(_receive)
	transport.offline.connect(_offline)
	transport.invitations_changed.connect(app.contacts.refresh_invites)
	config.load(PROFILE)
	avatar = Portrait.normalize(config.get_value("user","avatar","orange"))
	if avatar not in Portrait.IDS:
		avatar = "orange"
	if not config.has_section_key("user", "token"):
		config.set_value("user", "token", Crypto.new().generate_random_bytes(24).hex_encode())
		config.save(PROFILE)
	transport.device_id = config.get_value("user", "token")
	background = preload("res://frontend/menu/stacked_backdrop.gd").new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	background.hide()
	panel = PanelContainer.new()
	panel.theme = Style.create()
	var outer = Style._box(Color(Style.INK_DEEP,0.56), Color.TRANSPARENT,0,0,46,32)
	panel.add_theme_stylebox_override("panel",outer)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	panel.add_child(body)
	body.add_theme_constant_override("separation",21)
	navigation.add_theme_constant_override("h_separation",14)
	navigation.add_theme_constant_override("v_separation",10)
	body.add_child(navigation)
	var wordmark = _label(navigation, "STACK'EM", 38)
	wordmark.theme_type_variation = &"Eyebrow"
	wordmark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_name = _label(navigation, player_name, 24)
	var bold := FontVariation.new()
	bold.base_font = Style.FONT
	bold.variation_embolden = 0.8
	lobby_name.add_theme_font_override("font", bold)
	_button(navigation,"Avatar",open_avatar_picker)
	collection = preload("res://frontend/menu/collection.gd").new()
	add_child(collection)
	collection.add_navigation(navigation, lobby_name)
	_button(navigation,"Friends",app.contacts.open_contacts)
	if app.contacts.has_method("bind_invites"):
		app.contacts.bind_invites(navigation)
	_button(navigation,"Settings",app.infinite_menu.settings)
	_button(navigation,"Back",leave)
	heading = _label(body, "Multiplayer", 30)
	body.add_child(stage)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.populate([{"id":"","name":player_name,"avatar":avatar,"ready":true}], "")
	stage.invite.connect(_invite)
	stage.customize.connect(open_avatar_picker)
	avatar_picker = AvatarPicker.new()
	add_child(avatar_picker)
	avatar_picker.chosen.connect(_choose_avatar)
	heading.theme_type_variation = &"H2"
	lobby_name.add_theme_color_override("font_color",Style.PAPER_MUTED)
	play_again = Button.new()
	play_again.text = "Play Again"
	play_again.theme_type_variation = &"PrimaryButton"
	play_again.custom_minimum_size.y = 68
	play_again.hide()
	play_again.pressed.connect(_play_again)
	body.add_child(play_again)
	result_home = Button.new()
	result_home.text = "Return to Lobby"
	result_home.name = "ResultHome"
	result_home.pressed.connect(_return_to_lobby)
	body.add_child(result_home)
	panel.visibility_changed.connect(_sync_panel_visibility)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby = _label(body, "", 18)
	lobby.theme_type_variation = &"MutedLabel"
	lobby.custom_minimum_size.y = 52
	lobby.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settings = app.menu.main_content.get_node("Options")
	_label(settings, "Player name is set in your profile.", 15)
	nickname = _field(settings, "Player name", player_name)
	nickname.hide()
	nickname.max_length = 18
	nickname.text_changed.connect(_save)
	body.add_child(actions)
	actions.add_theme_constant_override("separation",18)
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation",18)
	actions.add_child(options)
	selector.name = "PartyMode"
	options.add_child(selector)
	selector.size_flags_stretch_ratio = 1.62
	selector.select(0)
	mode_picker = ModePicker.new()
	add_child(mode_picker)
	selector.pressed.connect(func():
		if not selector.disabled:
			mode_picker.present(selector.selected)
	)
	mode_picker.picked.connect(func(index: int):
		if not selector.disabled and index!=selector.selected:
			selector.select(index)
			_configure_party(index)
	)
	capacity = PartyCapacity.new()
	capacity.name = "PartySize"
	capacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_child(capacity)
	capacity.capacity_changed.connect(func(): _configure_party(selector.selected))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	actions.add_child(row)
	host_button = _button(row,"Create Room",func(): send({"action":"create","mode":mode,"capacity":capacity.get_selected_id()}))
	join_dialog = JoinDialog.new()
	add_child(join_dialog)
	code = join_dialog.code
	join_button = join_dialog.join
	join_room_button = _button(row,"Join Room",join_dialog.present)
	join_dialog.submit.connect(func(value):
		if room.is_empty():
			send({"action":"join","code":value})
	)
	public_button = _button(row, "PLAY", _public_search)
	public_button.tooltip_text = "Find a public game"
	ready_button = _button(row, "Ready", func(): send({"action":"ready","ready":ready_button.text=="Ready"}))
	start_button = _button(row, "PLAY", _start_match)
	for button in [host_button,join_room_button,public_button,ready_button,start_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if button in [start_button,public_button]:
			button.theme_type_variation = &"PrimaryButton"
			button.size_flags_stretch_ratio = 1.62
		else:
			button.theme_type_variation = &"ModeButton"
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


func _save(_value) -> void:
	config.set_value("user","name",nickname.text)
	config.save(PROFILE)


func _url() -> String:
	return OnlineConfig.gameplay_url()


func _sync_panel_visibility() -> void:
	var showing_result := panel.visible and phase == "finished"
	if collection.visible and (not panel.visible or showing_result):
		collection.close()
	background.visible = panel.visible and not showing_result
	for item in [navigation, stage, actions]:
		item.visible = not showing_result
	play_again.visible = showing_result
	result_home.visible = showing_result


func _play_again() -> void:
	if phase != "finished" or play_again.disabled:
		return
	play_again.disabled = true
	requested_vote = not rematch_ready
	send({"action":"rematch", "epoch":round_epoch, "ready":requested_vote})


func _return_to_lobby() -> void:
	if phase != "finished" or result_home.disabled:
		return
	result_home.disabled = true
	play_again.disabled = true
	send({"action":"return", "epoch":round_epoch})


func _show_results(data: Dictionary) -> void:
	var votes := 0
	var lines := PackedStringArray()
	var available := bool(data.get("quick_restart",false))
	var mode_name: String = Modes.online_mode_name(Modes.online_mode_ids().find(data.get("mode_id", mode)))
	var seconds := int(data.get("elapsed_ms",0)) / 1000
	var summary := "%s   ·   %d:%02d" % [mode_name,seconds / 60,seconds % 60]
	if mode in ["survival","coop"]:
		var count := int(data.get("settled_count",0))
		summary += "   ·   " + ("1 piece" if count == 1 else "%d pieces" % count)
		if mode == "survival":
			summary += "   ·   %.2f m" % (data.get("best",0) / 100.0)
	lines.append(summary)
	for p in data.players:
		var ready := bool(p.get("rematch",false))
		if ready:
			votes += 1
		if p.id == pid:
			rematch_ready = ready
			if requested_vote == ready:
				requested_vote = null
		var label: String = p.name + (" (you)" if p.id == pid else "")
		if mode in ["pieces","height"]:
			var count := int(p.count)
			label += "   ·   %s   ·   %.2f m   ·   Peak %.2f m" % [
				"1 piece" if count == 1 else "%d pieces" % count,p.height/100.0,p.peak/100.0]
		elif mode == "survival":
			label += "   ·   " + ("Standing" if p.get("lives",0) else "Out")
		label += "   ·   " + ("Left" if p.get("left",false) else ("Ready" if ready else "Waiting"))
		lines.append(label)
	if available:
		lines.append("%d / %d ready to play again" % [votes,data.players.size()])
	elif data.has("quick_restart"):
		lines.append("A player left. Return to the lobby to start another match.")
	else:
		lines.append("Return to the lobby to start another match on this server.")
	heading.text = data.result
	lobby.text = "\n".join(lines)
	play_again.text = "Cancel Ready" if rematch_ready else "Play Again"
	play_again.disabled = result_home.disabled or not available or requested_vote != null


func open(index: int) -> void:
	play_again.hide()
	result_home.hide()
	coop_reward_piece_mark = 0
	coop_reward_height_mark = 0
	mode = Modes.online_mode_id(index)
	selector.select(index)
	_reset_party()
	heading.text = Modes.online_mode_name(index)
	lobby.text = Modes.ONLINE_MODES[index].description
	panel.show()
	code.text = ""
	join_room_button.show()
	join_room_button.disabled = false
	host_button.show()
	public_button.show()
	start_button.hide()
	ready_button.hide()
	capacity.show()
	# Local selection is available while room creation waits for server limits.
	capacity.disabled = false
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
	_cancel_invite()
	avatar_picker.close()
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
	if phase == "playing":
		data.epoch = round_epoch
	transport.player_name = nickname.text
	data["name"] = nickname.text
	data["avatar"] = avatar
	transport.send(_url(), data)


func set_player_name(new_name: String) -> void:
	player_name = new_name
	if not is_instance_valid(app):
		return
	if app.contacts.token.is_empty():
		var inventory = get_node_or_null("/root/Cosmetics")
		if inventory and not inventory.user_id.is_empty():
			set_avatar(inventory.get_equipped("avatar"))
		else:
			var local_choice := Portrait.normalize(config.get_value("user","avatar","orange"))
			set_avatar(local_choice if local_choice in Portrait.IDS else "orange")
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


func _cancel_invite() -> void:
	invite_epoch += 1
	next_invite = ""
	invite_hint = ""
	is_creating = false


func _offline() -> void:
	_cancel_invite()
	var message = "Server unavailable. Check your connection. Unsaved scores will retry."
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
		_sync_panel_visibility()
		hud = null
		ready_button.hide()
		capacity.show()
		host_button.show()
		public_button.show()
		join_room_button.show()
		join_room_button.disabled = false
		start_button.hide()
	_reset_party()
	lobby.text = message


func _process(delta: float) -> void:
	if Time.get_ticks_msec() >= retry_at:
		_retry_score()
	if phase == "playing" and mode == "coop" and is_instance_valid(game) and not game.local_turn and not follow_targets.is_empty():
		if follow_targets.size() == game.stackable_objects.size():
			for i in follow_targets.size():
				var body = game.stackable_objects[i]
				body.global_transform = body.global_transform.interpolate_with(follow_targets[i], minf(delta * 14.0, 1.0))
				body.sync_manual_transform()
	if phase == "playing" and mode == "coop" and is_instance_valid(game) and not game.local_turn and not game.current_stackable.is_dropped and follow_tower.size() == game.stackable_objects.size() - 1:
		for i in follow_tower.size():
			var body = game.stackable_objects[i]
			body.global_transform = body.global_transform.interpolate_with(follow_tower[i], minf(delta * 14.0, 1.0))
			body.sync_manual_transform()
	if phase == "playing" and mode == "coop" and is_instance_valid(game) and not game.local_turn and follow_preview != null and not game.current_stackable.is_dropped:
		var held = game.current_stackable
		# The active player already checked collisions and movement limits.
		held.global_transform = held.global_transform.interpolate_with(follow_preview, minf(delta * 14.0, 1.0))
		held.sync_manual_transform()
	if phase != "playing" or not is_instance_valid(game) or not game.local_turn or game.round_locked:
		return
	preview_elapsed += delta
	if mode == "coop" and not game.game_over and not game.current_stackable.is_dropped:
		tower_elapsed += delta
		if tower_elapsed >= 0.08:
			tower_elapsed = 0.0
			var poses := []
			for body in game.stackable_objects:
				if body != game.current_stackable:
					poses.append(game._transform_to_dictionary(body.global_transform))
			if not poses.is_empty() and poses != last_tower_frame:
				last_tower_frame = poses
				send({"action":"tower_frame", "revision":revision, "poses":poses})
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
			capacity.set_limits(int(data.minimum),int(data.maximum))
			if room.is_empty():
				capacity.disabled = capacity.minimum > capacity.maximum
				host_button.disabled = capacity.disabled
				public_button.disabled = capacity.disabled
				if not next_invite.is_empty() and not capacity.disabled:
					_create_for_invite()
		"motion":
			if phase == "playing" and is_instance_valid(game) and game.competitive and data.owner != pid:
				game.terrain.view.receive(data)
		"preview":
			if phase == "playing" and is_instance_valid(game) and not game.competitive and not game.local_turn and data.revision == revision and not game.current_stackable.is_dropped:
				if mode == "survival":
					_follow_frame(data)
				else:
					follow_preview = game._dictionary_to_transform(data.pose)
		"fall_frame":
			if phase == "playing" and mode == "coop" and is_instance_valid(game) and not game.local_turn and data.revision == revision and data.get("poses") is Array and data.poses.size() == game.stackable_objects.size():
				follow_targets.clear()
				for pose in data.poses:
					follow_targets.append(game._dictionary_to_transform(pose))
		"tower_frame":
			if phase == "playing" and mode == "coop" and is_instance_valid(game) and not game.local_turn and not game.current_stackable.is_dropped and data.revision == revision and data.get("poses") is Array and data.poses.size() == game.stackable_objects.size() - 1:
				follow_tower.clear()
				for pose in data.poses:
					follow_tower.append(game._dictionary_to_transform(pose))
		"scores":
			scores_received.emit(data)
		"saved":
			if data.height >= config.get_value("user","pending",0):
				config.set_value("user","pending",0)
				config.save(PROFILE)
		"error":
			next_invite = ""
			if phase == "finished":
				requested_vote = null
				result_home.disabled = false
				play_again.disabled = false
				lobby.text = data.message
				return
			if is_creating:
				host_button.disabled = false
				join_room_button.disabled = false
				public_button.disabled = false
			is_creating = false
			if not party_state.is_empty():
				render_party(party_state)
			lobby.text = data.message
		"joined":
			pid = data.id
			room = data.code
			mode = data.mode
			phase = "lobby"
			is_creating = false
			if not next_invite.is_empty():
				_send_invite.call_deferred()
			host_button.hide()
			public_button.hide()
			capacity.hide()
			join_room_button.hide()
			join_dialog.close()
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
	if phase == "finished" and data.phase == "finished":
		if int(data.get("epoch",0)) == round_epoch:
			_show_results(data)
		return
	if data.phase == "loading" and data.has("order"):
		_clear_recording()
		coop_reward_piece_mark = 0
		coop_reward_height_mark = 0
		match_started_msec = 0
		round_epoch = int(data.epoch)
		_cancel_invite()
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
	if phase!="lobby":
		mode_picker.close()
		join_dialog.close()
		avatar_picker.close()
		if app.contacts.visible:
			app.contacts.close()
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
		_sync_panel_visibility()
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
		if is_instance_valid(game):
			game.get_node("DesktopUI").hide()
			game.get_node("GameHUD").hide()
		if is_instance_valid(recording):
			var collapsed: bool = (mode == "coop" and data.best < 999900) or data.get("collapse",false)
			recording.finish(heading.get_parent(),not collapsed)
		var powers: Dictionary = data.get("powers", {})
		var count := int(data.get("settled_count",0)) if mode == "coop" else int(me.get("best_count",me.get("count",0)))
		var details := {"pieces":count,"elapsed_ms":maxi(0,Time.get_ticks_msec()-match_started_msec),
			"powers":{"swap":0,"undo":3-int(powers.get("undo_left",3)) if data.rules_id == "coop_stack_forge" else 0,"lock":1-int(powers.get("lock_left",1)),"glue":1-int(powers.get("glue_left",1))}}
		record_result(Modes.board_scope(data.rules_id), count, int(data.best) if mode == "coop" else int(me.get("peak",0)), details)
		result_home.disabled = false
		requested_vote = null
		round_epoch = int(data.get("epoch",0))
		panel.show()
		_sync_panel_visibility()
		_show_results(data)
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
			for player in data.players:
				if player.id == data.turn:
					game.set_ground_avatar(player.get("avatar","orange"))
					break
			game.begin_shared(tower_entries, order[0], pid == data.turn, self, mode == "coop", int(data.settled_count), int(data.origin_y), int(data.best), int(data.elite_at))
			if data.get("undo", false) and data.get("held") is Dictionary:
				game.current_stackable.apply_manual_transform(game._dictionary_to_transform(data.held))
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
			if game.cosmic_platform:
				preload("res://scripts/cosmic_hud.gd").apply(countdown_label)
			add_child(countdown_label)
			countdown_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_confirm_loaded(game,int(data.epoch))
	if not is_instance_valid(game):
		return
	if mode == "coop":
		var powers: Dictionary = data.get("powers", {})
		var was_armed: bool = game.glue_armed
		game.undo_left = int(powers.get("undo_left", 3))
		game.undo_ready = bool(powers.get("undo_ready", false))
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
		follow_preview = null
		if data.get("drop_glue", false):
			game.current_stackable.set_meta("glue_pending", true)
		if game.infinite_together and data.drop.has("physics"):
			game.run.apply_physics(game.current_stackable,data.drop.physics)
		game.current_stackable.global_transform = game._dictionary_to_transform(data.drop)
		game.current_stackable.sync_manual_transform()
		game.current_stackable.commit_drop()
		if pid == data.turn:
			_settle_shared(game, revision)
		else:
			for body in game.stackable_objects:
				body.freeze = true
	hud.refresh(data,me)


func _unhandled_input(event: InputEvent) -> void:
	if avatar_picker.visible or mode_picker.visible or join_dialog.visible or app.contacts.visible:
		return
	if panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if phase == "finished":
			_return_to_lobby()
		else:
			leave()


func _new_game() -> void:
	follow_targets.clear()
	follow_tower.clear()
	last_tower_frame.clear()
	tower_elapsed = 0.0
	follow_preview = null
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
		var message := {"action":"drop","pose":pose,"revision":revision}
		if game.infinite_together and game.shared_mode_id == "coop_stack_forge" and game.undo_left > 0:
			var tower_poses := []
			for piece in game.stackable_objects:
				if piece.is_dropped:
					var value = game._transform_to_dictionary(piece.global_transform)
					value.physics = game.run.physics(piece)
					tower_poses.append(value)
			message.tower_poses = tower_poses
		send(message)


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
		if frames % maxi(1, roundi(Engine.physics_ticks_per_second * 0.08)) == 0:
			var live_poses := []
			for body in board.stackable_objects:
				live_poses.append(board._transform_to_dictionary(body.global_transform))
			send({"action":"fall_frame", "revision":turn, "poses":live_poses})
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
	capacity.occupied = 1
	public_button.text = "PLAY"
	stage.populate([{"name":player_name,"id":"","ready":true,"avatar":avatar}], "")


func _configure_party(_index: int):
	var selected_mode = Modes.online_mode_id(selector.selected)
	if room.is_empty():
		mode = selected_mode
		heading.text = selector.title.text
		if not host_button.disabled:
			lobby.text = "Find a public game or create a private room."
	else:
		if selector.disabled or capacity.disabled:
			return
		heading.text = selector.title.text
		send({"action":"configure","mode":selected_mode,"capacity":capacity.get_selected_id()})


func _public_search():
	lobby.text = "Searching for a public game..."
	if room.is_empty():
		send({"action":"public","mode":mode,"capacity":capacity.get_selected_id()})
	else:
		send({"action":"cancel" if party_state.get("queued",false) else "queue"})


func _invite():
	app.contacts.open_invite_picker()


func invite_contact(friend_id: String) -> void:
	if friend_id.is_empty() or not next_invite.is_empty():
		return
	if app.contacts.token.is_empty():
		lobby.text = "Sign in to invite a friend."
		return
	if party_state.get("queued",false) or party_state.get("public",false):
		lobby.text = "Invites are available in private parties."
		return
	next_invite = friend_id
	invite_hint = ""
	if not room.is_empty():
		_send_invite()
	elif not host_button.disabled:
		_create_for_invite()
	else:
		lobby.text = "Waiting for the server…"


func _create_for_invite():
	if is_creating or next_invite.is_empty() or not room.is_empty():
		return
	is_creating = true
	lobby.text = "Creating your party…"
	host_button.disabled = true
	public_button.disabled = true
	join_room_button.disabled = true
	send({"action":"create","mode":mode,"capacity":capacity.get_selected_id()})


func _send_invite():
	if next_invite.is_empty() or phase!="lobby":
		return
	var epoch := invite_epoch
	var session: String = app.contacts.token
	var code_at_send := room
	var recipient := next_invite
	var response: Dictionary = await app.contacts.call_social("invite_party",{"id":recipient,"room":room})
	if epoch != invite_epoch:
		return
	next_invite = ""
	if session != app.contacts.token or room != code_at_send or phase != "lobby":
		return
	if response.get("ok",false):
		app.contacts.note_sent(recipient, room)
	invite_hint = "Invite sent." if response.get("ok",false) else str(response.get("error","Could not send invitation."))
	lobby.text = "Room code  ·  " + room + "    /    " + invite_hint


func join_invited_room(room_code: String) -> void:
	if not room.is_empty() or room_code.is_empty():
		return
	if not panel.visible:
		app._open_online_mode(0)
	code.text = room_code
	send({"action":"join","code":room_code})


func open_avatar_picker() -> void:
	if panel.visible and phase in ["","lobby"]:
		avatar_picker.present(avatar)


func _choose_avatar(choice: String):
	if choice == avatar:
		avatar_picker.close()
		return
	if choice not in avatar_picker.ids:
		return
	var session: String = app.contacts.token
	var inventory = get_node_or_null("/root/Cosmetics")
	if inventory != null and not inventory.user_id.is_empty():
		avatar_picker.set_pending(true)
		var saved: Dictionary = await inventory.equip("avatar",choice)
		if not is_inside_tree() or session != app.contacts.token:
			return
		if not saved.get("ok",false):
			avatar_picker.set_pending(false,saved.get("error","Could not save avatar."))
			return
	elif session.is_empty():
		if choice not in Portrait.IDS:
			return
		config.set_value("user","avatar",choice)
		if config.save(PROFILE) != OK:
			config.set_value("user","avatar",avatar)
			avatar_picker.set_pending(false,"Could not save this avatar on this device.")
			return
	else:
		var original := avatar
		avatar_revision += 1
		var saving := avatar_revision
		avatar_picker.set_pending(true)
		_preview_avatar(choice)
		var result: Dictionary = await app.contacts.call_social("avatar",{"avatar":choice})
		if session != app.contacts.token or avatar_revision != saving:
			return
		if not result.get("ok",false) or result.get("avatar","") != choice:
			_preview_avatar(original)
			avatar_picker.set_pending(false,str(result.get("error","Could not save avatar.")))
			return
	if inventory and choice in inventory.owned:
		inventory.equipped.avatar = choice
		inventory.changed.emit()
	if avatar != choice:
		set_avatar(choice)
	avatar_picker.close()


func _preview_avatar(value: String):
	var local_seat = stage.seats.get_child(0)
	for seat in stage.seats.get_children():
		if seat.occupant == pid:
			local_seat = seat
			break
	local_seat.avatar = value
	local_seat.portrait.avatar = value


func set_avatar(value: String):
	avatar_revision += 1
	avatar = Portrait.normalize(value)
	if not is_instance_valid(stage) or not stage.is_node_ready():
		return
	if room.is_empty():
		_reset_party()
	elif phase == "lobby":
		_preview_avatar(avatar)
		send({"action":"avatar"})


func render_party(data: Dictionary):
	party_state = data
	capacity.show()
	stage.populate(data.players,pid)
	var leader = data.players[0].id == pid
	var queued = data.get("queued",false)
	var locked = not leader or queued or data.get("public",false) or data.get("countdown",0) > 0
	selector.disabled = locked
	if locked:
		mode_picker.close()
	capacity.disabled = locked
	var selected_id = "coop_high_rise" if data.get("mode_id") == "coop_high_rise" else mode
	selector.select(Modes.online_mode_ids().find(selected_id))
	if not data.get("countdown",0):
		heading.text = selector.title.text
	capacity.occupied = data.players.size()
	capacity.select(capacity.get_item_index(int(data.capacity)))
	public_button.visible = leader and not data.get("public",false) and not data.get("countdown",0)
	public_button.text = "Cancel search" if queued else "Find public game"
	if data.get("public",false):
		lobby.text = "Starting when full."
	elif queued:
		lobby.text = "Searching for a public game..."
	else:
		lobby.text = "Room code  ·  " + room + "     /     " + (invite_hint if not invite_hint.is_empty() else "Share this code with friends.")


func _layout_lobby():
	var portrait = panel.size.y > panel.size.x
	for row in [navigation]:
		for control in row.get_children():
			if control is BaseButton or control is LineEdit:
				control.add_theme_font_size_override("font_size",39 if portrait else 21)
			elif control is Label:
				control.add_theme_font_size_override("font_size",48 if portrait else 29)
	heading.add_theme_font_size_override("font_size",48 if portrait else 29)
	lobby.add_theme_font_size_override("font_size",36 if portrait else 20)
	selector.layout_card(portrait)
	capacity.adapt(portrait)
	for button in [host_button,join_room_button,public_button,ready_button,start_button]:
		button.custom_minimum_size.y = 135 if portrait else 88
		button.add_theme_font_size_override("font_size",(42 if portrait else 28) if button in [public_button,start_button] else (35 if portrait else 22))
