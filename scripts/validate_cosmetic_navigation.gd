extends SceneTree

class Transport extends "res://frontend/multiplayer/nakama_arena.gd":
	var sent := []
	func send(_url: String, payload: Dictionary):
		sent.append(payload)


class Inventory extends Node:
	signal changed
	var owned := ["orange","blue","green","purple","gold","default"]
	var equipped := {"avatar":"orange", "theme":"default", "blocks":"default"}
	var user_id := "test-player"
	var attempts := 0

	func ensure_connected():
		if user_id.is_empty():
			return {"ok":false, "error":"Inventory service unavailable on this server."}
		return {"ok":true}

	func get_equipped(category: String):
		return equipped[category]

	func equip(category: String, id: String):
		assert(id in owned)
		equipped[category] = id
		changed.emit()
		return {"ok":true}

	func redeem(value: String):
		attempts += 1
		if value != "synthetic-test":
			return {"ok":false, "error":"Invalid code."}
		owned.append("cosmic_obsidian")
		changed.emit()
		return {"ok":true}


func _initialize():
	create_timer(22 if DisplayServer.get_name() == "headless" else 120).timeout.connect(func(): quit(1))
	run.call_deferred()


func tap(control: Control):
	for frame in 3:
		await process_frame
	assert(control.is_visible_in_tree() and not control.disabled, str(control.name))
	var point = control.get_global_rect().get_center()
	var move = InputEventMouseMotion.new()
	move.position = point
	# Send the entire click before the native pointer can interrupt it.
	root.push_input(move, true)
	for down in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func capture(label: String):
	var folder := OS.get_environment("STACKEM_CAPTURE")
	if not folder.is_empty() and DisplayServer.get_name() != "headless":
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image = root.get_texture().get_image()
		assert(image.save_png(folder.path_join("collection_" + label + ".png")) == OK)


func key_press(code: Key):
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		key.unicode = code if down and code < 128 else 0
		root.push_input(key, true)
		await process_frame


func run():
	var app = load("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	root.add_child(app)
	if DisplayServer.get_name() != "headless":
		var dimensions := OS.get_cmdline_user_args()
		assert(dimensions.size() == 2, "Pass the rendered viewport width and height")
		var viewport_size := Vector2i(dimensions[0].to_int(), dimensions[1].to_int())
		root.mode = Window.MODE_WINDOWED
		root.size = viewport_size
		await process_frame
		assert(root.size == viewport_size)
	await process_frame
	var arena = app.arena
	app._enter_game("guest")
	arena.transport.guest_authenticated.emit(arena._url(), "wrong-device", "ignored-test-token")
	assert(app.contacts.token.is_empty(), "Ignore sessions from another guest device")
	arena.transport.guest_authenticated.emit(arena._url(), arena.transport.device_id, "isolated-guest-token")
	assert(app.contacts.token == "isolated-guest-token", "Guest sessions must also activate the invitation inbox")
	app.contacts.configure("", "")
	arena.transport.set_process(false)
	arena.transport = Transport.new()
	arena.add_child(arena.transport)
	var menu = app.menu
	assert(preload("res://frontend/menu/stackem_theme.gd").ORANGE == Color("FF7840"), "Use the approved Ember Orange UI accent")
	menu.set_account("Alex", true)
	await process_frame
	var locker = menu.find_child("Locker", true, false)
	assert(locker != null, "Locker must be reachable from Play")
	var screen = menu.collection
	var inventory := Inventory.new()
	inventory.equipped.avatar = "blue"
	screen.inventory = inventory
	await capture("play")
	await tap(menu.find_child("Play",true,false))
	assert(menu.main_content.get_node("Infinite").is_visible_in_tree())
	await tap(locker)
	assert(screen.visible and screen.cards.get_child_count() == 5)
	assert(screen.selected == "blue", "First opening must preview the equipped avatar")
	var bounds = root.get_visible_rect()
	assert(bounds.encloses(screen.panel.get_global_rect()), "Locker panel must fit on first opening")
	await capture("first-open-equipped")
	inventory.equipped.avatar = "orange"
	screen._refresh()
	assert(screen.preview.find_child("Camera3D",true,false) != null)
	assert(screen.preview.pivot.find_children("*","MeshInstance3D",true,false).size() > 1, "Locker needs an actual animated 3D avatar")
	await capture("locker")
	for card in screen.cards.get_children():
		await tap(card)
		assert(screen.selected == card.get_meta("id"))
		assert(screen.preview.pivot.get_child_count() == 1)
		await capture(screen.selected)
	await tap(screen.cards.get_child(1))
	await tap(screen.action)
	assert(inventory.equipped.avatar == "blue")
	await tap(screen.tabs.get_node("Themes"))
	assert(screen.cards.get_child_count() == 1)
	await tap(screen.tabs.get_node("Blocks"))
	assert(screen.cards.get_child_count() == 1)
	await tap(screen.dismiss)
	assert(not screen.visible)
	await tap(menu.find_child("Shop",true,false))
	assert(screen.visible and screen.tabs.get_child_count() == 4)
	for category in ["Themes","Avatars","Blocks","Featured"]:
		await tap(screen.tabs.get_node(category))
		assert(screen.cards.get_child_count() == 0, "Shop must never list inventory")
		assert(screen.coming_soon.is_visible_in_tree() and screen.coming_soon.text == "Coming Soon")
		assert(not screen.action.is_visible_in_tree() and not screen.preview.is_visible_in_tree())
		assert(screen.redeem_button.is_visible_in_tree())
	await capture("shop")
	await tap(screen.redeem_button)
	assert(screen.code.has_focus(), "The code field must keep focus")
	await key_press(KEY_Q)
	assert(screen.code.text.to_lower() == "q")
	inventory.user_id = ""
	await tap(screen.submit)
	assert(screen.status.text.contains("Inventory service unavailable") and inventory.attempts == 0)
	inventory.user_id = "test-player"
	screen.code.text = "invalid"
	await tap(screen.submit)
	assert(screen.status.text.contains("Invalid"))
	screen.code.text = "synthetic-test"
	await key_press(KEY_ENTER)
	await capture("unlock")
	assert(screen.code.text.is_empty() and screen.status.text.contains("Locker"))
	assert(screen.screen == "Shop" and screen.cards.get_child_count() == 0)
	await tap(screen.dismiss)
	await tap(locker)
	assert(not screen.redeem_button.is_visible_in_tree())
	await tap(screen.tabs.get_node("Themes"))
	assert(screen.cards.get_child_count() == 2)
	await tap(screen.cards.get_child(1))
	assert(screen.selected == "cosmic_obsidian" and screen.rarity.text == "DEVELOPER    /    OWNED")
	assert(not screen.description.text.is_empty())
	await tap(screen.action)
	assert(inventory.equipped.theme == "cosmic_obsidian" and inventory.equipped.avatar == "blue")
	await tap(screen.tabs.get_node("Themes"))
	assert(screen.cards.get_child_count() == 2)
	await tap(screen.cards.get_child(0))
	await tap(screen.action)
	assert(inventory.equipped.theme == "default" and inventory.equipped.avatar == "blue")
	inventory.owned.append("obsidian_spectrum")
	inventory.changed.emit()
	await tap(screen.tabs.get_node("Blocks"))
	assert(screen.cards.get_child_count() == 2)
	await tap(screen.cards.get_child(1))
	await capture("spectrum")
	await tap(screen.action)
	assert(inventory.equipped.blocks == "obsidian_spectrum")
	assert(inventory.equipped.theme == "default" and inventory.equipped.avatar == "blue")
	await tap(screen.dismiss)
	await tap(menu.find_child("Profile",true,false))
	assert(screen.visible and screen.identity.text.contains("Alex"))
	assert(screen.cards.get_child_count() == 3 and screen.selected == "blue")
	assert(screen.identity.text.contains(inventory.user_id))
	await capture("profile")
	await key_press(KEY_ESCAPE)
	assert(not screen.visible)
	await tap(locker)
	var outside := Button.new()
	outside.position = Vector2(16,16)
	outside.size = Vector2(50,50)
	menu.add_child(outside)
	await tap(outside)
	assert(not screen.visible, "Outside click must dismiss the Locker")
	outside.queue_free()

	var avatar_ids := ["crimson_dodecahedron", "cyber_black_icosahedron"]
	inventory.owned.append_array(avatar_ids)
	await tap(locker)
	for avatar_id in avatar_ids:
		for card in screen.cards.get_children():
			if card.get_meta("id") == avatar_id:
				await tap(card)
				break
		assert(screen.selected == avatar_id)
		var body: MeshInstance3D = screen.preview.pivot.find_child("DeveloperAvatarBody", true, false)
		assert(body != null, "Developer avatars need the approved animated 3D geometry")
		assert(body.mesh.get_faces().size() == (108 if avatar_id == avatar_ids[0] else 60))
		await capture(avatar_id)
	await key_press(KEY_ESCAPE)
	await tap(menu.main_content.get_node("Multiplayer"))
	assert(arena.panel.is_visible_in_tree() and arena.transport.sent.size() == 1)
	arena.collection.inventory = inventory
	arena.room = "test-party"
	await capture("party-navigation")
	for page in ["Locker", "Shop", "Profile"]:
		await tap(arena.navigation.get_node(page))
		assert(arena.collection.visible)
		await tap(arena.collection.dismiss)
		assert(arena.panel.is_visible_in_tree() and not arena.collection.visible)
		assert(arena.room == "test-party" and arena.transport.sent.size() == 1)
	app.audio_manager.stop_all()
	await create_timer(0.12).timeout
	app.queue_free()
	inventory.free()
	await process_frame
	print("Cosmetic navigation passed")
	quit()
