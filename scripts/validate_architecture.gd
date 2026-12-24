extends SceneTree
const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")


func _initialize():
	run.call_deferred()


func run():
	var board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 2
	board.local_mode = "infinite"
	distributions()
	settings_validation()
	validate_catalog(board)
	await surfaces(board)
	board.run.rng.seed = 127
	board.start_local_game("infinite")
	if not board.run.get("upcoming"):
		push_error("Next geometry was not drawn before first placement")
		quit(1)
		return
	assert(not board.has_node("GameHUD/Upcoming"))
	var next = board.run.upcoming.duplicate(true)
	var held = board.run.current.duplicate(true)
	var path = OS.get_temp_dir().path_join("architecture-%d.run" % OS.get_process_id())
	assert(Save.write(board,path))
	board.queue_free()
	await process_frame
	board = Game.instantiate()
	root.add_child(board)
	board.run.variant = 2
	assert(Save.consume(board,path))
	assert(board.run.current == held and board.run.upcoming == next)
	assert(board._random_shape() == "native:" + next.shape)
	assert(board.run.current == next)
	board.queue_free()
	await process_frame
	# The server sends a rolling window. Repeated names must retain their
	# original absolute turn numbers, including the oldest remaining body.
	board = Game.instantiate()
	root.add_child(board)
	board.network_round = true
	board.run.match_seed = 3482
	var asset := "native:Bridge"
	var tower := []
	var expected_recipes := []
	var prior_band := Draw.SMALL
	for i in 40:
		var expected_spec: Dictionary = Draw.shared(asset,3482,i+3,board.run.settings,prior_band)
		expected_recipes.append(expected_spec)
		tower.append({"piece":asset,"pose":{"origin":[0,i*0.5,0]},
			"band":expected_spec.band,"previous_band":prior_band})
		prior_band = int(expected_spec.band)
	board.run.current = Draw.shared(asset,3482,43,board.run.settings,prior_band)
	board.run.upcoming = Draw.shared(asset,3482,44,board.run.settings,Draw.band_of(board.run.current,board.run.settings))
	board.begin_shared(tower,asset,true,self,true,43)
	for i in 40:
		var recipe = board.stackable_objects[i].downloaded_model.get_meta("recipe")
		assert(recipe == expected_recipes[i])
	assert(board.current_stackable.downloaded_model.get_meta("recipe") == board.run.current)
	assert(board.current_stackable.global_basis.is_equal_approx(board.run.current.basis))
	board.queue_free()
	await process_frame
	print("Architecture generation passed")
	quit()


const Draw = preload("res://scripts/piece_draw.gd")


func validate_catalog(board):
	var rng := RandomNumberGenerator.new()
	rng.seed = 244
	var seen := {}
	for group in Draw.Groups.data.values():
		for shape in group:
			assert(not seen.has(shape))
			seen[shape] = true
			var spec := Draw.roll(shape,rng,Draw.OPTIONS,false)
			if shape in Draw.Parts.DECKS:
				spec.angle = 25.0
			board.current_asset = "native:"+shape
			var piece = board.create_stackable_object(false)
			piece.set_downloaded_model(Draw.Parts.build(spec))
			assert(piece.solid_volume > 0 and piece.center_of_mass.is_finite(),shape)
			assert(piece.mass>=200 and piece.mass<=40000,shape)
			var hulls := 0
			for part in piece.get_children():
				if part is CollisionShape3D and not part.disabled and part.shape is ConvexPolygonShape3D:
					hulls += 1
					assert(part.shape.points.size()>=4,shape)
			if shape=="Sphere":
				assert(piece.get_children().any(func(node): return node is CollisionShape3D and node.shape is SphereShape3D and is_equal_approx(node.shape.radius,spec.size)), "Ball should roll smoothly")
				assert(is_equal_approx(piece.bottom_offset(spec.basis),-spec.size))
			else:
				assert(hulls > 0,shape)
			if shape in ["U prism","Bridge","Torus","table piece","arch","H frame"]:
				assert(hulls>=3,shape)
			board.stackable_objects.pop_back()
			piece.free()
	for entry in preload("res://native_piece_catalog.gd").PIECES:
		assert(entry.name in seen)
	for shape in Draw.Parts.EXTRA:
		assert(shape in seen)
	print(seen.size()," solid shapes validated")


func distributions():
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var counts := [[0,0,0,0,0],[0,0,0,0,0]]
	var mean := Vector3.ZERO
	var moments := Vector3.ZERO
	for i in 10000:
		var spec := Draw.roll("Wide platform",rng,Draw.OPTIONS,false)
		var up: Vector3 = spec.basis.y
		mean += up
		moments += up*up
		assert(is_equal_approx(spec.basis.determinant(),1.0))
		for k in 2:
			var value: float = spec.size if k==0 else absf(spec.angle)
			var bins: Array = Draw.OPTIONS.sizes if k==0 else Draw.OPTIONS.angles
			for j in 5:
				if value>=bins[j][1] and value<=bins[j][2]:
					counts[k][j]+=1
					break
	assert(mean.length()/10000 < 0.03)
	assert((moments/10000-Vector3.ONE/3).length()<0.03)
	for k in 2:
		for j in 5:
			var rows: Array = Draw.OPTIONS.sizes if k==0 else Draw.OPTIONS.angles
			assert(absf(counts[k][j]/100.0-rows[j][0]) < 1.5)
	var tiny := 0
	for i in 5000:
		var spec := Draw.roll("Sphere",rng,Draw.OPTIONS,false)
		assert(spec.size>=0.2 and spec.size<=0.7)
		if spec.size<0.4:
			tiny+=1
	assert(absf(tiny/5000.0-10.0/35.0)<0.03,"Space takers should sample tiny and small sizes directly")
	for i in 3000:
		var followed := Draw.roll("Wide platform",rng,Draw.OPTIONS,false,Draw.SMALL)
		assert(followed.band != Draw.VERY_LARGE and followed.size < 2.0,"Very large piece after a small piece")
	var very_large := 0
	for i in 3000:
		if Draw.roll("Wide platform",rng,Draw.OPTIONS,false,Draw.MEDIUM).band == Draw.VERY_LARGE:
			very_large += 1
	assert(very_large > 0,"Very large pieces should still follow medium pieces")


func settings_validation():
	var Editor = preload("res://scripts/generation_settings.gd")
	var valid := Editor.new()
	valid.populate(Draw.OPTIONS)
	assert(valid.problem()=="")
	valid.free()
	var cases := []
	var changed: Dictionary
	changed = Draw.OPTIONS.duplicate(true)
	changed.angles[0][2] = 5
	cases.append(changed)
	changed = Draw.OPTIONS.duplicate(true)
	changed.weights[0] = 101
	cases.append(changed)
	changed = Draw.OPTIONS.duplicate(true)
	changed.stretch = 0.7
	cases.append(changed)
	changed = Draw.OPTIONS.duplicate(true)
	changed.drop = -2
	cases.append(changed)
	changed = Draw.OPTIONS.duplicate(true)
	changed.sizes[0][1] = 0.1
	cases.append(changed)
	changed = Draw.OPTIONS.duplicate(true)
	changed.angles[4][2] = 50
	cases.append(changed)
	for options in cases:
		var editor = Editor.new()
		editor.populate(options)
		assert(editor.problem()!="","Invalid settings were accepted")
		editor.free()


func probe(board, shape: String, angle: float):
	board.current_asset = "native:"+shape
	var piece = board.create_stackable_object(false)
	piece.set_downloaded_model(Draw.Parts.build({"shape":shape,"angle":angle,"scale":Vector3.ONE}))
	piece.position = Vector3.UP*10
	piece.sync_manual_transform()
	return piece


func surfaces(board):
	for shape in ["U prism","Bridge","Torus","arch","Wide platform"]:
		var piece = probe(board,shape,30 if shape=="Wide platform" else 0)
		await physics_frame
		await physics_frame
		var world = piece.get_world_3d().direct_space_state
		var across := Vector3.UP if shape in ["Torus","Wide platform"] else Vector3.BACK
		var center: Vector3 = piece.position
		var ray := PhysicsRayQueryParameters3D.create(center+across*6,center-across*6)
		var hit: Dictionary = world.intersect_ray(ray)
		if shape=="Wide platform":
			assert(hit.collider == piece)
			assert(absf(rad_to_deg(hit.normal.angle_to(Vector3.UP))-30)<0.1)
			assert(world.intersect_ray(PhysicsRayQueryParameters3D.create(ray.to,ray.from)).normal.is_equal_approx(Vector3.DOWN))
		else:
			assert(hit.is_empty(),"Blocked opening in "+shape)
		board.stackable_objects.pop_back()
		piece.free()
	# Stretched angled arms must keep the configured surface slope.
	var model := Draw.Parts.build({"shape":"Elbow beam","angle":30.0,"scale":Vector3(1.35,1.0,0.65)})
	var slopes := 0
	for part in model.get_children():
		if not part.name.ends_with("-convcolonly"):
			continue
		var faces: PackedVector3Array = part.mesh.get_faces()
		var center_y: float = part.mesh.get_aabb().get_center().y
		for i in range(0,faces.size(),3):
			var triangle_center := (faces[i]+faces[i+1]+faces[i+2])/3.0
			var normal := (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).normalized()
			if triangle_center.y>center_y and absf(normal.y)>0.5:
				var angle := rad_to_deg(acos(clampf(absf(normal.y),0.0,1.0)))
				assert(absf(angle-30.0)<0.5,"Inclined arm angle drifted")
				slopes += 1
	assert(slopes>=2,"Missing inclined arms")
	model.free()
