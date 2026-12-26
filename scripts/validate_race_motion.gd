extends SceneTree

class TestRoom:
	var phase := "loading"
	var packets := []
	var stackable_objects := []

	func _transform_to_dictionary(pose: Transform3D) -> Dictionary:
		return {"origin": pose.origin}

	func send(packet: Dictionary) -> void:
		packets.append(packet)

class TestPiece extends RigidBody3D:
	var multiplayer_piece_index := 1

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var board = preload("res://frontend/multiplayer/race_board.gd").new()
	var piece := TestPiece.new()
	root.add_child(piece)
	board.sky = true
	piece.angular_velocity = Vector3.UP * 0.08
	board._moving(piece)
	if board._moving(piece):
		printerr("Stationary Sky Race contact jitter blocks recovery")
		quit(1)
		return
	piece.position.x += 0.1
	assert(board._moving(piece))
	var room := TestRoom.new()
	room.stackable_objects.append(piece)
	board.room = room
	board._event("pick", piece)
	assert(room.packets.is_empty() and board.seq == 0, "Countdown must not consume a race event")
	board.view.game = room
	board.view.publish(room)
	if not room.packets.is_empty():
		printerr("Loading consumed the initial opponent frame")
		quit(1)
		return
	room.phase = "playing"
	board.view.publish(room)
	board.view.publish(room)
	assert(room.packets.size() == 1 and room.packets[0].frame == 1)
	board.view.free()
	board.free()
	quit()
	print("Race motion passed")
