extends SceneTree

class LobbyTransport extends "res://frontend/multiplayer/nakama_arena.gd":
	var request := {}
	func send(_url: String, payload: Dictionary) -> void:
		request = payload


class GuestInventory extends "res://scripts/cosmetics.gd":
	var payload := {}
	func _request(_action: String, data: Dictionary) -> Dictionary:
		payload = data
		return {"ok":true}


func _initialize():
	run.call_deferred()

func run():
	var app = load("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	root.add_child(app)
	await process_frame
	var inventory = root.get_node("Cosmetics")
	app.contacts.avatar_changed.emit("gold")
	assert(inventory.get_equipped("avatar") == "gold" and app.arena.avatar == "gold",
		"A legacy social profile must populate the same starter in Profile and the lobby")
	var probe = GuestInventory.new()
	probe.guest("https://example.invalid", "local-device", "gold")
	await probe.refresh()
	assert(probe.payload.get("initial_avatar") == "gold", "Migrate the existing guest starter on the first inventory request")
	await probe.configure("https://example.invalid", "synthetic")
	assert(not probe.payload.has("initial_avatar"), "Never transfer the guest starter into another account")
	var expired := "header." + Marshalls.utf8_to_base64('{"exp":1}') + ".signature"
	var renew := func(): return "renewed"
	await probe.configure("https://example.invalid", expired, renew)
	var restored: Dictionary = await probe.ensure_connected()
	assert(restored.ok and probe._token == "renewed", "Refresh the linked session without guest fallback")
	probe.guest("https://example.invalid", "device", "orange")
	assert(not probe._renew.is_valid(), "Signing out must detach the account refresh callback")
	probe._device = ""
	probe._token = "synthetic"
	root.add_child(probe)
	probe._busy = true
	probe.set_deferred("_busy", false)
	probe.set_deferred("user_id", "restored")
	var opening: Dictionary = await probe.ensure_connected()
	assert(opening.ok and probe.user_id == "restored", "The first Locker opening must await the initial inventory")
	probe.free()
	inventory.guest("https://example.invalid","local-device","blue")
	assert(inventory.get_equipped("avatar") == "blue")
	await inventory.restore_guest("https://other.invalid","local-device","unrelated")
	assert(inventory.user_id.is_empty() and inventory.get_equipped("avatar") == "blue")
	var items: Array = inventory.STARTERS.duplicate()
	var art = preload("res://frontend/multiplayer/avatar_art.gd")
	var premium = art.PREMIUM_IDS[0]
	var wrong_category := {"owned":items,"equipped":{"avatar":"orange","theme":"blue","blocks":"default"},"user_id":"isolated"}
	assert(not inventory.apply_snapshot(wrong_category).ok, "An owned avatar cannot be equipped as a theme")
	var forged := {"owned":items,"equipped":{"avatar":premium,"theme":"default","blocks":"default"},"user_id":"isolated"}
	assert(not inventory.apply_snapshot(forged).ok)
	items.append(premium)
	assert(inventory.apply_snapshot(forged).ok)
	app.contacts.avatar_changed.emit("blue")
	assert(app.arena.avatar == premium, "An owned profile selection must populate the lobby")
	app.arena.avatar_picker.present(premium)
	assert(app.arena.avatar_picker.cards.size() == 6)
	app.arena.avatar_picker.close()
	inventory.configure("","")
	app.contacts.avatar_changed.emit(premium)
	assert(app.arena.avatar == "orange")
	app.arena.avatar_picker.present("orange")
	assert(app.arena.avatar_picker.cards.size() == 5, "Signing out must hide private avatars")
	app.arena.avatar_picker.close()
	var arena = app.arena
	assert(arena.find_child("PartyStage", true, false) != null, "Party stage missing")
	var stage = arena.find_child("PartyStage", true, false)
	var hud = preload("res://frontend/multiplayer/round_hud.gd").new()
	hud.mode = "coop"
	assert(hud.display_mode("coop_high_rise") == "coop_high_rise")
	assert(hud.display_mode("coop_stack_forge") == "coop")
	hud.mode = "survival"
	assert(hud.display_mode("coop_high_rise") == "survival")
	var tower = preload("res://scripts/infinite_tower.gd").new()
	arena.apply_shared_rules({"rules_id":"coop_high_rise"}, tower)
	assert(tower.variant == 1)
	var recipe = {"shape":"Cube","size":1.0,"scale":Vector3.ONE,"angle":0.0,"band":2,"basis":Basis.IDENTITY}
	var packet = preload("res://scripts/piece_draw.gd").to_wire(recipe, 1, Vector3.ZERO)
	assert(arena.decode_shared_draws(tower, ["native:Cube"], [packet], 0))
	assert(tower.current.shape == "Cube" and tower.upcoming.is_empty())
	assert(not arena.decode_shared_draws(tower, ["native:Beam"], [packet], 0))
	assert(not arena.decode_shared_draws(tower, ["native:Cube"], [], 0))
	arena.apply_shared_rules({"rules_id":"coop_stack_forge"}, tower)
	assert(tower.variant == 2)
	assert(not arena.decode_shared_draws(tower, ["native:Cube"], [packet], 0))
	# Enter from the player-facing menu without contacting a real server.
	arena.transport.set_process(false)
	arena.transport = LobbyTransport.new()
	arena.add_child(arena.transport)
	arena.config.set_value("user","avatar","blue")
	app._enter_game("guest")
	assert(inventory.get_equipped("avatar") == "blue" and arena.avatar == "blue", "Guest lobby and inventory must restore the same local starter")
	assert(art.TITLES[2] == "Red Sphere" and Color(art.COLORS.green).r > Color(art.COLORS.green).g, "The old sphere ID must display the approved red starter")
	app.menu.main_content.get_node("Multiplayer").pressed.emit()
	await process_frame
	assert(arena.panel.is_visible_in_tree() and stage.is_visible_in_tree(), "Multiplayer should open the party lobby immediately")
	assert(not app.menu.visible and arena.selector.item_count == 5)
	assert(arena.transport.request.action == "limits")

	arena.pid = "a"
	arena.mode = "coop"
	arena._receive({"event":"limits","minimum":2,"maximum":4})
	var state = {"players":[{"name":"Alex","id":"a","ready":true,"avatar":"blue"},{"name":"Sam","id":"b","ready":false}],"capacity":4,"mode":"coop","phase":"lobby","can_start":false}
	arena._state(state)
	await process_frame
	await process_frame
	assert(stage.size.y > 200)
	assert(stage.seats.get_child(0).avatar == "blue")
	assert(arena.start_button.visible and arena.start_button.disabled)
	assert(not arena.selector.disabled)
	state.mode_id = "coop_high_rise"
	arena._state(state)
	assert(arena.selector.get_item_text(arena.selector.selected).contains("High Rise"))
	state.mode_id = "coop_stack_forge"
	arena.pid = "b"
	arena._state(state)
	assert(arena.selector.disabled and not arena.start_button.visible)
	assert(arena.selector.selected == 0)
	assert(stage.seats.get_child_count() == 4)
	assert(stage.seats.get_child(0).caption.text.contains("Leader"))
	assert(stage.seats.get_child(1).caption.text.contains("Waiting"))
	assert(stage.seats.get_child(2).caption.text.contains("Invite"))
	for dimensions in [Vector2(1920,3572),Vector2(1920,1080)]:
		stage.size = dimensions
		assert(stage.seats.columns == (2 if dimensions.y > dimensions.x else 4))
	print("Party lobby passed")
	quit()
