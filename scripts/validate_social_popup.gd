extends SceneTree

class Host extends Node:
	var arena = self
	var target := ""
	var room := ""
	func join_invited_room(code: String):
		room = code
	func invite_contact(friend_id: String):
		target = friend_id

class MockContacts extends "res://frontend/social/contacts_screen.gd":
	var party_pending := false
	var accepts := 0
	func call_social(action: String, _data: Dictionary = {}) -> Dictionary:
		match action:
			"contacts":
				return {"ok":true,"contacts":[{"id":"peer-7","name":"Alex"}]}
			"inbox":
				return {"ok":true,"invites":[{"kind":"party","id":"abc","name":"Alex","avatar":"blue","mode":"height","size":1,"capacity":3,"created":10}] if party_pending else []}
			"accept":
				party_pending = false
				accepts += 1
				return {"ok":true,"room":"CODE"}
			"dismiss":
				party_pending = false
				return {"ok":true}
			"profile":
				return {"ok":true,"username":"Alex","name":"Alex"}
		return {"ok":false,"error":"Unexpected request"}

func _initialize():
	run.call_deferred()

func tap(viewport: Viewport, button: Button):
	for i in 4:
		await process_frame
	var point = button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	viewport.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)
		await process_frame

func run():
	var app = Host.new()
	var viewport := SubViewport.new()
	root.add_child(viewport)
	viewport.size = Vector2i(1200,720)
	viewport.add_child(app)
	var origin := Button.new()
	app.add_child(origin)
	origin.grab_focus()
	var popup = MockContacts.new()
	app.add_child(popup)
	popup.configure("https://example.invalid","mock")
	popup.open_contacts()
	assert(popup.find_child("FriendsCard",true,false) != null,"Friends needs a modal card")
	var card = popup.find_child("FriendsCard",true,false)
	for dimensions in [Vector2i(1200,720),Vector2i(390,640)]:
		viewport.size = dimensions
		for i in 4:
			await process_frame
		assert(card.size.x < dimensions.x and card.size.y < dimensions.y)
		assert(card.get_global_rect().get_center().distance_to(Vector2(dimensions)*0.5) < 2)
		assert(card.is_ancestor_of(viewport.gui_get_focus_owner()))
	origin.grab_focus()
	assert(card.is_ancestor_of(viewport.gui_get_focus_owner()))
	popup.close()
	assert(origin.has_focus())
	popup.open_invite_picker()
	var invite = popup.body.find_children("*","Button",true,false).filter(func(b): return b.text == "Invite")
	assert(invite.size() == 1)
	await tap(viewport, invite[0])
	assert(app.target == "peer-7" and not popup.visible)
	popup.open_contacts("challenge-code")
	assert(popup.body.find_children("*","Button",true,false).any(func(b): return b.text == "Challenge"))
	popup.open_invites()
	assert(popup.message.text == "No pending invites.")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	viewport.push_input(cancel)
	assert(not popup.visible and origin.has_focus())
	var navigation := HBoxContainer.new()
	app.add_child(navigation)
	assert(popup.has_method("bind_invites"), "Lobby must expose the invitation envelope")
	popup.bind_invites(navigation)
	var envelope := navigation.get_child(0)
	var badge := envelope.get_node("Count")
	assert(envelope.visible and not badge.visible)
	popup.party_pending = true
	popup.refresh_invites()
	assert(badge.visible and badge.text == "1")
	assert(popup.notice.is_visible_in_tree() and origin.has_focus())
	assert(popup.notice.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(popup.notice_until - Time.get_ticks_msec() > 7800)
	popup.notice_until = Time.get_ticks_msec()
	await process_frame
	await process_frame
	assert(not popup.notice.visible and badge.visible)
	await tap(viewport,envelope)
	assert(popup.visible and popup.back.text == "×")
	assert(popup.body.find_children("*","Label",true,false).any(func(label): return label.text.contains("Sky Race") and label.text.contains("1 / 3")))
	assert(popup.body.find_child("SenderAvatar",true,false).avatar == "blue")
	await tap(viewport,popup.back)
	assert(not popup.visible)
	popup.open_invites()
	var outside := InputEventMouseButton.new()
	outside.position = Vector2(4,4)
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	viewport.push_input(outside,true)
	assert(not popup.visible)
	outside.pressed = false
	viewport.push_input(outside,true)
	popup.open_invites()
	var decline = popup.body.find_children("*","Button",true,false).filter(func(b): return b.text == "Decline")[0]
	await tap(viewport, decline)
	assert(not badge.visible and popup.message.text == "No pending invites.")
	popup.party_pending = true
	popup.open_invites()
	var join = popup.body.find_children("*","Button",true,false).filter(func(b): return b.text == "Accept")[0]
	app.room = "BUSY"
	await tap(viewport, join)
	assert(popup.accepts == 0 and popup.message.text.contains("Leave your current party"))
	app.room = ""
	await tap(viewport, join)
	assert(app.room == "CODE" and popup.accepts == 1 and not popup.visible)
	assert(not badge.visible)
	popup.party_pending = true
	popup.refresh_invites()
	popup.configure("","")
	assert(not badge.visible and not popup.notice.visible)
	print("Social popup passed")
	quit()
