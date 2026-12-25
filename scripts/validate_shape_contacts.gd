extends SceneTree
const Parts = preload("res://scripts/architecture_parts.gd")
const Defaults = preload("res://scripts/playtest.gd")
const Shapes = ["Cube", "Rectangular slab", "Round platform", "Spool", "Bridge", "T prism", "pill", "rhombicuboctahedron", "hexagonal bipyramid", "gyroelongated square bicupola", "Long girder", "square prism"]
const Catalog = preload("res://native_piece_catalog.gd")
func _initialize():
 run.call_deferred()
func make_piece(board, shape, scale):
 board.current_asset = "native:" + shape
 var piece = board.create_stackable_object(false)
 piece.set_downloaded_model(Parts.build({"shape": shape,"scale":scale,"angle":0.0}))
 Defaults.apply_defaults(piece,board.Solo.FRICTION)
 return piece
func run():
 var catalog_survey = "--catalog" in OS.get_cmdline_user_args()
 var shapes = Shapes.duplicate()
 if catalog_survey:
  shapes.clear()
  for entry in Catalog.PIECES:
   shapes.append(entry.name)
  if shapes.is_empty():
   push_error("Piece catalog is empty")
   quit(1)
   return
 for shape in shapes:
  var board = load("res://main.tscn").instantiate()
  root.add_child(board)
  board.run.variant = 1
  board.local_mode = "infinite"
  board.run.configure(board)
  var base = make_piece(board,"Cube",Vector3(4, 1, 4) if catalog_survey else Vector3(2, 1, 2))
  base.position = Vector3(0, -base.bottom_offset(Basis.IDENTITY) + 0.3, 0)
  base.sync_manual_transform()
  await physics_frame
  base.commit_drop()
  for t in 360: await physics_frame
  var piece = make_piece(board,shape,Vector3.ONE)
  piece.position = Vector3(0, 2.7 - piece.bottom_offset(Basis.IDENTITY) + 0.7, 0)
  piece.sync_manual_transform()
  await physics_frame
  piece.commit_drop()
  var maxgap = 0.0
  var contact_ticks = 0
  for t in (960 if catalog_survey else 1200):
   await physics_frame
   var state = PhysicsServer3D.body_get_direct_state(piece.get_rid())
   if state:
    if state.get_contact_count() > 0: contact_ticks += 1
    for c in state.get_contact_count():
     maxgap = maxf(maxgap,state.get_contact_local_position(c).distance_to(state.get_contact_collider_position(c)))
  if not piece.sleeping or base.freeze or contact_ticks < 100 or maxgap > 0.08:
   push_error("%s: gap %.4f, contacts %d, sleeping %s, base frozen %s" % [shape,maxgap,contact_ticks,piece.sleeping,base.freeze])
   quit(1)
   return
  var lateral_limit := 5.0 if catalog_survey else 2.0
  if absf(piece.position.x) > lateral_limit or absf(piece.position.z) > lateral_limit or piece.position.y < 2.6:
   push_error("%s did not remain on the foundation: %s" % [shape,piece.position])
   quit(1)
   return
  print("SHAPE %s max contact gap %.4f" % [shape,maxgap])
  board.queue_free()
  await process_frame
 if catalog_survey:
  print("Catalog contacts passed")
 else:
  print("Shape contacts passed")
 quit()
