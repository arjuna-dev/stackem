extends SceneTree

func _initialize() -> void:
 run.call_deferred()

func run() -> void:
 var board = load("res://main.tscn").instantiate()
 root.add_child(board)
 board.run.variant = 2
 board.placement_checks_enabled = false
 board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
 board.run.upcoming = board.run.current.duplicate(true)
 board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
 var piece = board.current_stackable
 assert(board._toggle_glue())
 piece.set_meta("glue_pending", true)
 # Use actual stackable bodies as eligible contacts.
 var a = board.create_stackable_object(false)
 var b = board.create_stackable_object(false)
 a.is_dropped = true
 b.is_dropped = true
 a.global_position = Vector3(15, 20, 0)
 b.global_position = Vector3(0, 1, 0)
 board._attach_glue(piece, [a])
 assert(piece.has_meta("glue_pending"), "Glue must remain active after the first contact")
 assert(piece.downloaded_model.get_meta("glue_visual", false), "Arming glue must show the slime effect")
 board._attach_glue(piece, [a, b])
 assert(piece.get_meta("glue_targets", []).size() == 2, "Glue must join each previous piece once")
 assert(piece.get_children().filter(func(child): return child is Generic6DOFJoint3D).size() == 2)
 board.current_stackable = piece
 board._spawn_next_piece()
 assert(not piece.has_meta("glue_pending"), "Glue must end when the next piece spawns")
 assert(not piece.downloaded_model.get_meta("glue_visual", false), "Slime must clear when the next piece spawns")
 assert(piece.get_meta("glue_targets").size() == 2, "Existing glue joints must remain")
 assert(board.current_stackable.get_world_bounds(board.current_stackable.global_transform).position.y > a.get_world_top_y(), "Spawn must start above every existing piece")
 board.queue_free()
 await process_frame
 await physical_contacts()
 print("Forge glue and spawn passed")
 quit()

func physical_contacts() -> void:
 var board = load("res://main.tscn").instantiate()
 root.add_child(board)
 board.run.variant = 2
 board.placement_checks_enabled = false
 board.run.current = {"shape":"Cube", "size":1.0, "scale":Vector3.ONE, "angle":0.0, "basis":Basis.IDENTITY, "band":2}
 board.run.upcoming = board.run.current.duplicate(true)
 board.start_local_game("infinite", 0, 0, ["native:Cube"], "", true)
 board.set_physics_process(false)
 var glue = board.current_stackable
 glue.global_position = Vector3(0, 22.65, 0)
 glue.sync_manual_transform()
 glue.foundation = true
 glue.set_meta("glue_pending", true)
 glue.commit_drop()
 glue.gravity_scale = 0.0
 var targets = []
 for pos in [Vector3(0, 20, 0), Vector3(10, 22.65, 0)]:
  var body = board.create_stackable_object(false)
  body.set_downloaded_model(board.PieceFactory.create_infinite("Cube"))
  body.global_position = pos
  body.sync_manual_transform()
  body.is_dropped = true
  body.freeze = true
  targets.append(body)
 for i in 8:
  await physics_frame
 board._physics_process(1.0 / 120.0)
 assert(targets[0] in glue.get_meta("glue_targets", []), "First physical contact must glue")
 targets[1].global_position = Vector3(2.65, 22.65, 0)
 targets[1].sync_manual_transform()
 for i in 8:
  await physics_frame
 board._physics_process(1.0 / 120.0)
 assert(targets[1] in glue.get_meta("glue_targets", []), "A later physical contact must also glue")
 board.queue_free()
