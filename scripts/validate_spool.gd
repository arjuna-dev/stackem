extends SceneTree

const Parts = preload("res://scripts/architecture_parts.gd")
const Defaults = preload("res://scripts/playtest.gd")


func _initialize():
	run.call_deferred()


func run():
	for shape in ["Round platform", "Spool"]:
		var board = preload("res://main.tscn").instantiate()
		root.add_child(board)
		board.run.variant = 1
		board.local_mode = "infinite"
		board.run.configure(board)
		board.current_asset = "native:" + shape
		var piece = board.create_stackable_object(false)
		piece.set_downloaded_model(Parts.build({
			"shape": shape, "scale": Vector3(1.909286, 1.730153, 1.909286), "angle": 0.0}))
		Defaults.apply_defaults(piece, board.Solo.FRICTION)
		piece.position = Vector3(0.223451, 4.403371, -0.625043)
		piece.rotation_degrees = Vector3(14, 0, 0)
		piece.sync_manual_transform()
		await physics_frame
		piece.commit_drop()
		for tick in 10 * Engine.physics_ticks_per_second:
			await physics_frame
		if not piece.sleeping or absf(piece.position.y + piece.bottom_offset(Basis.IDENTITY)) > 0.02:
			push_error(shape + " did not settle flat on the floor")
			quit(1)
			return
		board.queue_free()
		await process_frame
	print("Round faces settled")
	quit()
