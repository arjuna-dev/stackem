extends SceneTree

const Challenge = preload("res://scripts/friend_challenge.gd")
const Game = preload("res://main.tscn")

class FakeContacts extends "res://frontend/social/contacts_screen.gd":
	var sent := {}
	var invite := {}
	var fail_send := false
	var empty_contacts := false

	func call_social(action: String, data: Dictionary = {}) -> Dictionary:
		match action:
			"contacts":
				return {"ok":true, "contacts":{} if empty_contacts else [{"id":"rival-id", "name":"Rival"}]}
			"challenge":
				if fail_send:
					return {"ok":false, "error":"Player not found."}
				sent = data.duplicate()
				return {"ok":true}
			"inbox":
				return {"ok":true, "invites":[invite] if not invite.is_empty() else []}
			"accept", "dismiss":
				var code: String = invite.get("code", "")
				invite = {}
				return {"ok":true, "code":code}
		return {"ok":false, "error":"Unexpected action."}


func _find_button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child in node.get_children():
		var found := _find_button(child, caption)
		if found:
			return found
	return null


func _initialize() -> void:
	run.call_deferred()


func pose(piece, position: Vector3) -> void:
	piece.global_transform = Transform3D(Basis.IDENTITY, position)
	piece.sync_manual_transform()


func contact(board, position: Vector3) -> void:
	var piece = board.current_stackable
	pose(piece, position)
	board._request_drop()
	for i in 300:
		await physics_frame
		if board.current_stackable != piece or board.game_over:
			return
	assert(false, "Library drop did not advance")


func run() -> void:
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.local_mode = "infinite"
	board.start_local_game("infinite", 0, 0, ["native:Cube"])
	board._confirm_solo_height(999901)
	var summit := _find_button(board.get_node("GameHUD/ResultPanel"), "Challenge friend with same pieces")
	assert(summit != null, "Summit has the challenge action")
	board.queue_free()
	await process_frame

	var app = load("res://app.tscn").instantiate()
	app.contacts.free()
	var fake := FakeContacts.new()
	app.contacts = fake
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	app._enter_game("guest")
	fake.configure("https://example.test", "test")
	fake.empty_contacts = true
	fake.open_contacts("STACKEM1:YWJj")
	assert(fake.message.text.contains("No friends yet"), "Empty server object must display empty contacts")
	fake.empty_contacts = false
	app._start_quick_play("infinite")
	await process_frame
	var game = app.get_node("Main")
	game.current_stackable.global_position = Vector3(0, 6, 0)
	game.current_stackable.sync_manual_transform()
	game._request_drop()
	for i in 600:
		await physics_frame
		if game.run.count > 0:
			break
	assert(game.run.count > 0, "First piece landed")
	game._fail_local_game("Validation loss")
	assert(game.game_over)
	var cta := _find_button(game.get_node("GameHUD/ResultPanel"), "Challenge friend with same pieces")
	assert(cta and cta.is_visible_in_tree(), "Game over offers the direct challenge action")
	var expected: String = Challenge.encode(game.run.piece_history, game.best_height, game.run.variant)
	assert(not expected.is_empty())
	cta.pressed.emit()
	await process_frame
	assert(fake.visible and fake.page == "contacts")
	var send := _find_button(fake, "Challenge")
	assert(send, "A contact can be selected")
	fake.fail_send = true
	send.pressed.emit()
	assert(fake.message.text == "Player not found.")
	fake.fail_send = false
	send.pressed.emit()
	await process_frame
	assert(fake.sent.id == "rival-id" and fake.sent.code == expected, "Exact sequence is sent to the chosen contact")
	assert(fake.page == "invites" and fake.message.text.contains("Rival"))

	fake.invite = {"id":"invite-id", "name":"Rival", "code":expected}
	fake.open_invites()
	var play := _find_button(fake, "Play")
	assert(play and _find_button(fake, "Dismiss"))
	play.pressed.emit()
	await process_frame
	var launched = app.get_node("Main")
	var decoded: Dictionary = Challenge.decode(expected)
	assert(launched.practice_run and launched.run.challenge_pieces == decoded.pieces)
	var first = launched.run.current
	assert(not launched.has_method("_swap_piece"))
	assert(launched.run.current == first, "Challenge cannot swap pieces")
	assert(fake.invite.is_empty())
	app._try_piece("Cube")
	await process_frame
	await process_frame
	var library_game = app.get_node("Main")
	assert(library_game.local_mode == "infinite" and library_game.run.variant == 1)
	assert(library_game.run.current.shape == "Cube", "Library uses the Infinite piece rules")
	# Exercise side contact through the actual library launch path.
	library_game.placement_checks_enabled = false
	var cube := {"shape":"Cube", "scale":Vector3.ONE, "size":1.0, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
	library_game.run.current = cube.duplicate(true)
	# High Rise draws afresh after each drop and ignores run.upcoming.
	library_game.run.rng.seed = 42
	library_game.library_first_shape = "Cube"
	library_game.set_multiplayer_asset(0, 0)
	await physics_frame
	var first_piece = library_game.current_stackable
	await contact(library_game, Vector3(0, -first_piece.bottom_offset(Basis.IDENTITY) + 1.0, 0))
	var upper = library_game.current_stackable
	assert(upper != first_piece and upper.piece_name == "Cube")
	library_game.library_first_shape = "Cube"
	await contact(library_game, Vector3(0, library_game.get_tower_height_cm() / 100.0 - upper.bottom_offset(Basis.IDENTITY) + 1.0, 0))
	for i in 120:
		await physics_frame
	var held = library_game.current_stackable
	assert(held != upper and held.piece_name == "Cube" and not library_game.game_over)
	var held_bounds: AABB = held.get_world_bounds(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	var upper_bounds: AABB = upper.get_world_bounds(upper.global_transform)
	pose(held, Vector3(upper_bounds.position.x - held_bounds.end.x - 0.2, upper.position.y, upper.position.z))
	var before: Vector3 = upper.position
	var target: Vector3 = upper.position
	for i in 30:
		held.apply_manual_transform(Transform3D(Basis.IDENTITY, target))
		await physics_frame
	assert(upper.position.distance_to(before) > 0.04, "Library play must push tower pieces from the side")
	app.queue_free()
	await process_frame
	print("Challenge invite flow passed")
	quit()
