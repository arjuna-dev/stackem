extends SceneTree

const Modes = preload("res://game_modes.gd")


class ResultArena extends "res://frontend/multiplayer/arena.gd":
	var results := 0

	func record_result(_scope: String, _count: int, _height: int, _details: Dictionary = {}) -> void:
		results += 1


class ResultTransport extends "res://frontend/multiplayer/nakama_arena.gd":
	var returns := 0
	var votes := []

	func send(_url: String, payload: Dictionary) -> void:
		if payload.action == "rematch":
			votes.append([payload.epoch, payload.ready])
		if payload.action == "return":
			returns += 1


func _initialize() -> void:
	create_timer(8.0).timeout.connect(func(): quit(1))
	run.call_deferred()


func run() -> void:
	var app = load("res://app.tscn").instantiate()
	app.arena.free()
	app.arena = ResultArena.new()
	app.get_node("AudioManager").lobby_music_path = ""
	app.get_node("AudioManager").gameplay_music_path = ""
	root.add_child(app)
	var arena: ResultArena = app.arena
	var transport := ResultTransport.new()
	arena.add_child(transport)
	arena.transport = transport
	arena.open(Modes.online_mode_ids().find("height"))
	arena._receive({"event":"joined", "id":"host", "code":"deadbeef", "mode":"height"})
	arena._new_game()
	arena.panel.hide()
	arena.phase = "playing"
	var players := [
		{"id":"host", "name":"Host", "avatar":"blue", "count":3, "height":200, "peak":205, "best_count":3, "ready":true},
		{"id":"guest", "name":"Guest", "avatar":"orange", "count":2, "height":100, "peak":105, "best_count":2, "ready":true},
	]
	var finish := {"event":"state", "phase":"finished", "mode":"height", "rules_id":"sky_race", "players":players,
		"result":"Winner: Host", "quick_restart":true, "epoch":1}
	arena._receive(finish)
	assert(arena.play_again.is_visible_in_tree() and not arena.actions.is_visible_in_tree())
	arena._receive(finish)
	arena.play_again.pressed.emit()
	arena.play_again.pressed.emit()
	assert(transport.votes == [[1,true]] and transport.returns == 0, "Play Again must request one vote")
	players[0].rematch = true
	arena._receive(finish)
	assert(not arena.play_again.disabled and "Cancel" in arena.play_again.text and "1 / 2" in arena.lobby.text)
	arena.play_again.pressed.emit()
	assert(transport.votes == [[1,true],[1,false]])
	players[0].rematch = false
	arena._receive(finish)
	assert(arena.result_home.text == "Return to Lobby")
	arena.result_home.pressed.emit()
	arena.result_home.pressed.emit()
	for player in players:
		player.ready = false
	arena._receive({"event":"state", "phase":"lobby", "mode":"height", "players":players,
		"code":"deadbeef", "capacity":2, "can_start":false})
	await process_frame
	assert(arena.actions.is_visible_in_tree() and arena.ready_button.is_visible_in_tree(),
		"Returning from the results screen must restore actionable party controls")
	assert(arena.stage.is_visible_in_tree() and arena.navigation.is_visible_in_tree())
	assert(arena.room == "deadbeef" and not arena.play_again.is_visible_in_tree() and not arena.result_home.is_visible_in_tree())
	assert(not is_instance_valid(arena.game) and arena.hud == null and not is_instance_valid(arena.recording))
	assert(arena.results == 1, "A repeated finish snapshot must record only one result")
	assert(transport.returns == 1, "Only one return request may be pending")
	print("Round result return passed")
	quit()
