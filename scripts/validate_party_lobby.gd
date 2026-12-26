extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = load("res://app.tscn").instantiate()
	app.get_node("AudioManager").lobby_music_path = ""
	root.add_child(app)
	await process_frame
	var arena = app.arena
	assert(arena.find_child("PartyStage", true, false) != null, "Party stage missing")
	var stage = arena.find_child("PartyStage", true, false)
	arena.panel.show()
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
	print("Party lobby passed")
	quit()
