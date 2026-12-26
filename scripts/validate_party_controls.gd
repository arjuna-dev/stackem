extends SceneTree

class Transport extends "res://frontend/multiplayer/nakama_arena.gd":
	var sent := []
	func send(_url: String, value: Dictionary):
		sent.append(value)

class Social extends "res://frontend/social/contacts_screen.gd":
	var requests: Array = []
	var reject := false
	func call_social(action: String, data: Dictionary = {}) -> Dictionary:
		requests.append([action,data])
		if reject:
			return {"ok":false, "error":"That player name is unavailable."}
		match action:
			"profile": return {"ok":true,"name":"Alex","username":"Alex","avatar":"orange"}
			"inbox": return {"ok":true,"invites":[]}
			"contacts":
				return {"ok":true,"contacts":[{"id":"buddy","name":"Sam"}]}
			"avatar":
				return {"ok":true,"avatar":data.avatar}
			"rename":
				return {"ok":true,"name":data.name}
		return {"ok":true}

class Identity:
	var session = {"token":"profile"}
	var server_url := "https://example.test"
	var cached := ""
	func account_identity(): return "Alex"
	func cache_player_name(value): cached = value

func _initialize():
	create_timer(12).timeout.connect(func(): quit(1))
	run.call_deferred()

func click(pos: Vector2):
	var move = InputEventMouseMotion.new()
	move.position = pos
	root.push_input(move, true)
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func tap(button: Control):
	for i in 3:
		await process_frame
	var point = button.get_global_rect().get_center()
	await click(point)

func run():
	var app = load("res://app.tscn").instantiate()
	app.contacts.free()
	app.contacts = Social.new()
	app.get_node("AudioManager").lobby_music_path = ""
	root.add_child(app)
	await process_frame
	var arena = app.arena
	arena.transport.free()
	arena.transport = Transport.new()
	arena.add_child(arena.transport)
	app.login.auth = Identity.new()
	app._enter_game("authenticated")
	var menu = app.menu
	await tap(menu.name_button)
	await process_frame
	assert(not app.contacts.visible and menu.get("name_input") != null and menu.name_input.visible, "Playing as must edit inline")
	menu.name_input.text = "Other"
	app.contacts.reject = true
	menu.name_input.text_submitted.emit("Other")
	assert(menu.name_input.visible and not menu.name_error.text.is_empty() and menu.name_button.text == "Alex")
	app.contacts.reject = false
	menu.name_input.text = "Sam_3"
	await tap(menu.save_name)
	assert(menu.name_button.text == "Sam_3" and app.login.auth.cached == "Sam_3" and arena.player_name == "Sam_3")
	await tap(menu.main_content.get_node("Multiplayer"))
	await process_frame
	var stage = arena.stage
	assert(stage.seats.get_child_count() == 4)
	var free = stage.seats.get_child(2)
	var plus: Rect2 = free.portrait.get_global_rect()
	await click(plus.get_center() - Vector2(10,30))
	assert(app.contacts.visible and arena.panel.visible and arena.transport.sent.size()==1, "Clicking the invite square must open a picker before room creation")
	app.contacts.close()
	arena._receive({"event":"error","message":"Multiplayer version mismatch. Update the game and server."})
	await tap(arena.capacity.buttons[1])
	assert(arena.lobby.text.contains("version mismatch"))
	assert(arena.capacity.get_selected_id()==3 and arena.public_button.disabled and arena.host_button.disabled)
	arena._receive({"event":"limits","minimum":2,"maximum":4})
	assert(arena.capacity.buttons.size()==3 and arena.capacity.buttons[2].text=="4")
	assert(arena.capacity.buttons[2].text=="4")
	for count in [3,2,4]:
		await tap(arena.capacity.buttons[count-2])
		assert(arena.capacity.get_selected_id()==count)
	assert(arena.capacity.get_selected_id()==4 and arena.capacity.buttons[2].button_pressed)
	await tap(arena.join_room_button)
	assert(arena.join_dialog.visible and not arena.code.text and arena.transport.sent.size()==1)
	await tap(arena.join_dialog.dismiss)
	assert(not arena.join_dialog.visible and arena.transport.sent.size()==1)
	assert(arena.selector is Button and not arena.selector is OptionButton, "Game modes should open as cards")
	await tap(arena.selector)
	await process_frame
	var picker = arena.mode_picker
	assert(picker.visible and picker.coop.get_child_count()==2 and picker.versus.get_child_count()==3)
	assert(picker.coop.get_child(0).title.text.contains("High Rise") and picker.versus.get_child(0).title.text.contains("Stack Sprint"))
	assert(picker.versus.get_child(2).description.text.contains("One tower. One survivor."))
	await tap(picker.dismiss)
	assert(not picker.visible and arena.selector.selected == 0)
	await tap(arena.selector)
	for index in picker.cards:
		await tap(picker.cards[index])
		assert(not picker.visible and arena.selector.selected == index)
		await tap(arena.selector)
	await tap(picker.versus.get_child(1))
	assert(not picker.visible and arena.mode == "height" and arena.selector.title.text.contains("Sky Race"))
	assert(arena.transport.sent.size()==1)
	await tap(arena.selector)
	await tap(picker.coop.get_child(1))
	assert(arena.mode == "coop")
	assert(arena.capacity.buttons[2].get_theme_stylebox("pressed").bg_color==arena.Style.ORANGE)
	arena.invite_contact("buddy")
	assert(arena.transport.sent.back().action=="create")
	arena._receive({"event":"joined","id":"me","code":"1234ABCD","mode":"coop"})
	await process_frame
	assert(app.contacts.requests.back()==["invite_party",{"id":"buddy","room":"1234ABCD"}])
	var state = {"players":[{"name":"Sam_3","id":"me","ready":true,"avatar":"orange"},{"name":"Mo","id":"b","ready":false,"avatar":"mint"}],"capacity":4,"mode":"coop","phase":"lobby","can_start":false}
	arena._state(state)
	await tap(arena.selector)
	await tap(picker.coop.get_child(0))
	assert(arena.transport.sent.back().action=="configure" and arena.transport.sent.back().mode=="coop_high_rise" and arena.transport.sent.back().capacity==4)
	assert(arena.room=="1234ABCD" and arena.pid=="me" and arena.party_state.players.size()==2)
	arena.open_avatar_picker()
	await process_frame
	assert(arena.avatar_picker.visible and arena.avatar_picker.cards.size()==5)
	await tap(arena.avatar_picker.cards[4])
	await process_frame
	assert(arena.avatar=="gold" and stage.seats.get_child(0).avatar=="gold" and not arena.avatar_picker.visible)
	assert(app.contacts.requests.back()==["avatar",{"avatar":"gold"}])
	assert(arena.transport.sent.back().action=="avatar" and arena.transport.sent.back().avatar=="gold")
	assert(arena.room=="1234ABCD" and arena.pid=="me" and stage.seats.get_child(1).caption.text.contains("Mo"))
	arena.open_avatar_picker()
	app.contacts.reject = true
	for index in range(4):
		await tap(arena.avatar_picker.cards[index])
		assert(app.contacts.requests.back()==["avatar",{"avatar":arena.avatar_picker.Art.IDS[index]}])
	assert(arena.avatar == "gold" and arena.avatar_picker.visible and not arena.avatar_picker.status.text.is_empty())
	await tap(arena.avatar_picker.panel.find_children("*","Button",true,false)[0])
	assert(not arena.avatar_picker.visible and arena.avatar=="gold")
	for width in [1920,1100]:
		arena.panel.size = Vector2(width,1080)
		await process_frame
		await process_frame
		assert(arena.selector.get_global_rect().end.x <= arena.capacity.get_global_rect().position.x)
		assert(arena.capacity.get_global_rect().end.x<=arena.panel.size.x)
	app.queue_free()
	await process_frame
	print("Party controls passed")
	quit()
