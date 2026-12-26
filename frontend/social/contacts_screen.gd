extends CanvasLayer

signal avatar_changed(avatar: String)

signal player_name_changed(name: String)
signal challenge_received(data: Dictionary)
signal invite_count_changed(count: int)
signal sign_in_requested

const Style = preload("res://frontend/menu/stackem_theme.gd")
const Codec = preload("res://scripts/friend_challenge.gd")
var token := ""
var server_url := ""
var title: Label
var subtitle: Label
var body: VBoxContainer
var message: Label
var challenge_code := ""
var page := ""
var revision := 0
var next_refresh := 0
var refreshing := false
@onready var card := PanelContainer.new()
@onready var back := Button.new()
@onready var scroll := ScrollContainer.new()
var previous_focus: Control
var picking := false


func _ready() -> void:
	layer = 90
	var background := ColorRect.new()
	background.color = Color(Style.INK_DEEP, 0.76)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.name = "FriendsCard"
	card.theme = Style.create()
	card.theme_type_variation = &"ResultPanel"
	background.add_child(card)
	background.resized.connect(_resize_popup)
	card.minimum_size_changed.connect(_resize_popup, CONNECT_DEFERRED)
	get_viewport().gui_focus_changed.connect(_guard_focus)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	card.add_child(layout)
	var eyebrow := Label.new()
	eyebrow.theme_type_variation = &"Eyebrow"
	eyebrow.text = "STACK’EM    /    SOCIAL"
	layout.add_child(eyebrow)
	var header := HBoxContainer.new()
	layout.add_child(header)
	title = Label.new()
	title.theme_type_variation = &"H2"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	back.text = "Close"
	back.tooltip_text = "Close (Esc)"
	back.pressed.connect(close)
	header.add_child(back)
	subtitle = Label.new()
	subtitle.theme_type_variation = &"MutedLabel"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(subtitle)
	message = Label.new()
	message.theme_type_variation = &"StatusLabel"
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(message)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	_resize_popup()
	hide()


func _resize_popup() -> void:
	var area: Vector2 = card.get_parent().size
	card.size = Vector2(minf(810, area.x - 32), minf(660, area.y - 40))
	card.position = (area - card.size) * 0.5
	if is_instance_valid(title):
		title.add_theme_font_size_override("font_size",24 if area.x < 530 else 32)


func _guard_focus(control: Control) -> void:
	if visible and not card.is_ancestor_of(control):
		back.grab_focus()


func configure(url: String, session_token: String) -> void:
	server_url = url.trim_suffix("/")
	token = session_token
	next_refresh = Time.get_ticks_msec() + 30000


func _process(_delta: float) -> void:
	if not token.is_empty() and Time.get_ticks_msec() >= next_refresh:
		refresh_invites()


func refresh_invites() -> void:
	if token.is_empty() or refreshing:
		return
	refreshing = true
	next_refresh = Time.get_ticks_msec() + 30000
	var current_token := token
	var result := await call_social("inbox")
	refreshing = false
	if current_token == token and result.get("ok", false):
		invite_count_changed.emit(result.get("invites", []).size())


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func call_social(action: String, data: Dictionary = {}) -> Dictionary:
	if token.is_empty() or server_url.is_empty():
		return {"ok":false, "error":"Sign in to use friends and invites."}
	var request := HTTPRequest.new()
	request.timeout = 15
	add_child(request)
	var payload := data.duplicate()
	payload.action = action
	var error := request.request(server_url + "/v2/rpc/stackem_social?unwrap=true",
		["Authorization: Bearer " + token, "Content-Type: application/json"],
		HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		request.queue_free()
		return {"ok":false, "error":"Could not connect to the server."}
	var response: Array = await request.request_completed
	request.queue_free()
	var parsed = JSON.parse_string(response[3].get_string_from_utf8())
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200 or not parsed is Dictionary:
		return {"ok":false, "error":"The server could not complete the request."}
	return parsed


func load_profile() -> void:
	var current_token := token
	var result := await call_social("profile")
	if token == current_token and result.get("ok", false):
		player_name_changed.emit(str(result.name))
		avatar_changed.emit(str(result.get("avatar","orange")))


func close() -> void:
	revision += 1
	challenge_code = ""
	picking = false
	hide()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	previous_focus = null


func _page(page_name: String, caption: String, description: String) -> int:
	revision += 1
	if not visible:
		previous_focus = get_viewport().gui_get_focus_owner()
	page = page_name
	title.text = caption
	subtitle.text = description
	message.text = ""
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	show()
	_resize_popup()
	scroll.scroll_vertical = 0
	back.grab_focus()
	return revision


func _button(parent: Node, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	if caption in ["Add friend", "Invite", "Challenge", "Play", "Join", "Save name", "Sign in"]:
		button.theme_type_variation = &"PrimaryButton"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


func _show_error(result: Dictionary) -> bool:
	if result.get("ok", false):
		return false
	message.text = str(result.get("error", "Request failed."))
	return true


func _require_sign_in() -> bool:
	if not token.is_empty():
		return false
	message.text = "Sign in to use friends and invites."
	_button(body, "Sign in", func():
		close()
		sign_in_requested.emit()
	)
	return true


func open_invite_picker() -> void:
	_contacts("", true)


func open_contacts(code := "") -> void:
	_contacts(code, false)


func _contacts(code: String, invite: bool) -> void:
	picking = invite
	challenge_code = code
	var current := _page("contacts", "Choose a friend" if not code.is_empty() else "Friends",
		"Choose a friend or add them using their player name." if not code.is_empty() else "Add a friend by player name. Players you play with appear here too.")
	if invite:
		title.text = "Invite a friend"
		subtitle.text = "Choose a friend to join your party."
	if _require_sign_in():
		return
	if code.is_empty() and not invite:
		var tabs := HFlowContainer.new()
		body.add_child(tabs)
		_button(tabs, "Invites", open_invites)
		_button(tabs, "My player name", open_profile)
	if not invite:
		_add_friend_form()
	var result := await call_social("contacts")
	if current != revision or _show_error(result):
		return
	var contacts_value = result.get("contacts", [])
	var contacts: Array = contacts_value if contacts_value is Array else []
	if contacts.is_empty():
		message.text = "No friends yet. Add a friend by player name or finish a multiplayer match together."
		if invite:
			_add_friend_form()
	for item in contacts:
		var row := _row(str(item.name))
		if invite:
			_button(row, "Invite", _invite.bind(str(item.id)))
		elif not code.is_empty():
			_button(row, "Challenge", _send_challenge.bind(str(item.id), str(item.name)))
		else:
			_button(row, "Remove", _remove_contact.bind(str(item.id)))


func _add_friend_form() -> void:
	var add_row := HFlowContainer.new()
	body.add_child(add_row)
	var input := LineEdit.new()
	input.placeholder_text = "Friend’s player name"
	input.custom_minimum_size.x = 205
	input.text_submitted.connect(_add_contact)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(input)
	_button(add_row, "Add friend", func(): _add_contact(input.text))


func _invite(friend_id: String) -> void:
	close()
	get_parent().arena.invite_contact(friend_id)


func _add_contact(contact_name: String) -> void:
	var current := revision
	var result := await call_social("add", {"username":contact_name.strip_edges()})
	if current == revision and not _show_error(result):
		_contacts(challenge_code,picking)


func _remove_contact(id: String) -> void:
	var current := revision
	var result := await call_social("remove", {"id":id})
	if current == revision and not _show_error(result):
		open_contacts()


func _send_challenge(id: String, contact_name: String) -> void:
	var current := revision
	var result := await call_social("challenge", {"id":id, "code":challenge_code})
	if current == revision and not _show_error(result):
		open_invites()
		message.text = "Challenge sent to " + contact_name + "."


func open_invites() -> void:
	picking = false
	challenge_code = ""
	var current := _page("invites", "Invites", "Join a party or play a friend’s challenge.")
	if _require_sign_in():
		return
	_button(body, "Friends", open_contacts)
	var result := await call_social("inbox")
	if current != revision or _show_error(result):
		return
	var invites_value = result.get("invites", [])
	var invites: Array = invites_value if invites_value is Array else []
	invite_count_changed.emit(invites.size())
	if invites.is_empty():
		message.text = "No pending invites."
	for item in invites:
		var party := str(item.get("kind","")) == "party"
		var row := _row(str(item.name) + (" invited you to their party" if party else " challenged you"))
		_button(row, "Join" if party else "Play", func(): _answer(str(item.id), true, party))
		_button(row, "Dismiss", func(): _answer(str(item.id), false))


func _answer(id: String, accept: bool, party := false) -> void:
	if party and accept and not get_parent().arena.room.is_empty():
		message.text = "Leave your current party before joining another."
		return
	var current := revision
	var result := await call_social("accept" if accept else "dismiss", {"id":id})
	if current != revision or _show_error(result):
		return
	refresh_invites()
	if accept and party:
		var room := str(result.get("room", ""))
		if room.is_empty():
			message.text = "This party invite could not be opened."
			return
		close()
		get_parent().arena.join_invited_room(room)
		return
	if accept:
		var data: Dictionary = Codec.decode(str(result.get("code", "")))
		if data.is_empty():
			message.text = "This challenge could not be opened."
			return
		close()
		challenge_received.emit(data)
	else:
		open_invites()


func open_profile() -> void:
	picking = false
	challenge_code = ""
	var current := _page("profile", "Player name", "Share your player name with a friend so they can add you in Friends.")
	if _require_sign_in():
		return
	var result := await call_social("profile")
	if current != revision or _show_error(result):
		return
	_button(body, "Friends", open_contacts)
	var name_row := _row("Your player name: " + str(result.username))
	_button(name_row, "Copy name", func():
		DisplayServer.clipboard_set(str(result.username))
		message.text = "Player name copied."
	)
	var input := LineEdit.new()
	input.text = str(result.name)
	input.max_length = 18
	input.text_submitted.connect(func(value): _rename(value.strip_edges()))
	input.placeholder_text = "Player name"
	body.add_child(input)
	_button(body, "Save name", func(): _rename(input.text.strip_edges()))


func _rename(new_name: String) -> void:
	var current := revision
	var result := await call_social("rename", {"name":new_name})
	if current == revision and not _show_error(result):
		player_name_changed.emit(str(result.name))
		message.text = "Player name saved."
