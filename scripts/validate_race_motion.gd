extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var board = preload("res://frontend/multiplayer/race_board.gd").new()
	var piece := RigidBody3D.new()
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
	board.view.free()
	board.free()
	quit()
	print("Race motion passed")
