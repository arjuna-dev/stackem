extends SceneTree

# Saved immediately before the reported shaky drops. Keep the complete loaded
# towers so the test includes their actual support and collision shapes.
const Save = preload("res://scripts/infinite_save.gd")
const FIXTURES := ["bridge", "rhombicuboctahedron"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for label in FIXTURES:
		if not await replay(label):
			quit(1)
			return
	print("Reported drops settled with shallow contacts")
	quit()

func replay(label: String) -> bool:
	var source := "res://tests/fixtures/physics/%s.run" % label
	var path := "user://reported-drop-%d-%s.run" % [OS.get_process_id(), label]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("Could not create replay checkpoint")
		return false
	file.store_buffer(FileAccess.get_file_as_bytes(source))
	file.close()
	var board = load("res://main.tscn").instantiate()
	root.add_child(board)
	board.run.variant = 1
	board.practice_run = true
	board.diagnostics_enabled = false
	if not Save.consume(board, path):
		push_error("Could not restore reported drop %s" % label)
		return false
	var piece = board.current_stackable
	board._request_drop()
	var max_contact_gap := 0.0
	var contact_ticks := 0
	var tail_start := Vector3.ZERO
	var tail_distance := 0.0
	for tick in 2400:
		await physics_frame
		var state = PhysicsServer3D.body_get_direct_state(piece.get_rid())
		if state:
			if state.get_contact_count() > 0:
				contact_ticks += 1
			for contact in state.get_contact_count():
				var gap: float = state.get_contact_local_position(contact).distance_to(state.get_contact_collider_position(contact))
				max_contact_gap = maxf(max_contact_gap, gap)
		if tick == 1200:
			tail_start = piece.global_position
		elif tick > 1200:
			tail_distance = maxf(tail_distance, piece.global_position.distance_to(tail_start))
	var settled: bool = piece.sleeping and tail_distance < 0.03
	var shallow: bool = contact_ticks > 100 and max_contact_gap < 0.08
	print("%s: contact gap %.3f m, last 10 s movement %.3f m, sleeping %s" % [label, max_contact_gap, tail_distance, piece.sleeping])
	board.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".used"))
	if not settled or not shallow:
		push_error("Reported drop %s did not settle with shallow contacts" % label)
		return false
	return true
