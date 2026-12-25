extends SceneTree

const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")
const Solo = preload("res://scripts/solo_infinite.gd")
var failed := false

func _initialize():
	run.call_deferred()

func check(ok, message):
	if not ok:
		failed = true
		push_error(message)

func board(version):
	var g = Game.instantiate()
	root.add_child(g)
	g.run.variant = version
	g.run.auto_lock = version == 1
	g.run.rng.seed = 1337
	return g

func drop(g, x: float, lower := true):
	var piece = g.current_stackable
	var count = g.run.count
	var tr = piece.global_transform
	tr.basis = Basis(Quaternion(g.Faces.preferred_axis(piece), Vector3.UP))
	tr.origin.x = x
	tr.origin.z = 0
	piece.global_transform = tr
	piece.sync_manual_transform()
	if lower and Solo.progress(count) < 1.0:
		tr.origin.y = -10000
		for i in 30:
			piece.apply_manual_transform(tr)
			await physics_frame
	g._request_drop()
	check(piece.global_basis.is_equal_approx(tr.basis), "Snapped")
	for frame in 2100:
		await physics_frame
		if g.game_over or (g.run.count > count and g.run.settled(g)):
			break

func play(version):
	var g = board(version)
	g.run.settings = preload("res://scripts/validate_plate_fixture.gd").settings()
	g.start_local_game("infinite")
	var next = g.run.current
	var seq := []
	for i in 10:
		check(g.run.current==next, "preview changed")
		next = g.run.upcoming
		seq.append(g.current_asset)
		await drop(g,0)
		if g.run.count != i+1:
			break
		check(g.anchored_count <= maxi(0,mini(i+1,40)-18) if version==1 else g.anchored_count == 0,"anchors")
	print("V",version," settled ",g.run.count," height ",g.best_height," first ",seq.slice(0,8)," last ",seq.back())
	check(g.run.count == 10, "Short run")
	if not g.game_over:
		await restore(g,version)
	if is_instance_valid(g): g.queue_free()
	await process_frame


func restore(g,version):
	var path = OS.get_temp_dir().path_join("solo-%d-v%d.run" % [OS.get_process_id(),version])
	var held = g.current_stackable.global_transform
	var rng = g.run.rng.state
	var asset = g.current_asset
	var count = g.run.count
	g._confirm_solo_height(133700)
	check(Save.write(g,path),"write")
	var data = Save.read(path)
	if is_instance_valid(g): g.queue_free()
	await process_frame
	var other = board(3-version)
	check(not Save.consume(other,path),"wrong version")
	other.queue_free()
	await process_frame
	var game = board(version)
	check(Save.consume(game,path) and not Save.consume(game,path),"single use")
	for frame in 300:
		await physics_frame
	check(game.run.count==count and game.run.rng.state==rng and asset==game.current_asset and game.current_stackable.global_transform.is_equal_approx(held),"resume state")
	check(game.get_node("GameHUD/Elite").visible and game.stats_label.text=="HEIGHT  1337.00 m","resume elite")
	for i in data.bodies.size():
		check(game.stackable_objects[i].global_transform.is_equal_approx(data.bodies[i].transform),"drift")
		check(game.stackable_objects[i].freeze == (version==1 and i<data.bodies.size()-18),"wrong freeze")
	await drop(game,0)
	check(game.run.count==count+1 and not game.get_node("GameHUD/Elite").visible,"continue failed")
	await drop(game,10)
	check(game.game_over and not Save.consume(game,path),"loss")
	print("V",version," restored ",count," continued to ",game.run.count)
	game.queue_free()
	await process_frame

func progression(version):
	var g = board(version)
	g.mouse_controls = true
	g.start_local_game("infinite")
	var shapes := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var expected := 0
	for pool in g.Draw.Groups.data.values():
		expected += pool.size()
	for count in [0,10,25,50,100,200,249,250,500]:
		var flat := 0
		var furthest := 0.0
		var nearest := 10.0
		for trial in 1000:
			var name: String = g.Draw.shape_name(rng,g.run.settings,false)
			shapes[name]=true
			if "slab" in name or name=="Cube":
				flat += 1
			var distance := Solo.offset(rng).length()
			furthest = maxf(furthest,distance)
			nearest = minf(nearest,distance)
		check(furthest<=3.25 and furthest>3.1 and nearest<0.15,"offset range")
		g.run.count=count
		g._prepare_current_asset()
		var piece = g.current_stackable
		var tr = piece.global_transform
		var gap = tr.origin.y + piece.bottom_offset(tr.basis)
		check(absf(gap-Solo.gap(count))<0.001,"spawn height")
		var bounds = piece.get_world_bounds(tr)
		for corner in 8:
			check(g.camera.is_position_in_frustum(bounds.get_endpoint(corner)),"offscreen")
		tr.origin.y=-999
		for i in 20:
			piece.apply_manual_transform(tr)
			await physics_frame
		var low = piece.position.y + piece.bottom_offset(tr.basis)
		check(absf(low-lerpf(0.2,gap,Solo.progress(count)))<0.04,"manual lower")
		print("V",version," count ",count," gap ",gap," minimum ",low," convenient ",flat)
		if count>=250:
			tr.origin.y=piece.position.y+1
			for i in 3:
				piece.apply_manual_transform(tr)
				await physics_frame
			Input.action_press("move_down")
			for frame in 10:
				await physics_frame
			Input.action_release("move_down")
			check(is_equal_approx(tr.origin.y,piece.position.y),"keyboard bypass")
	check(shapes.size()==expected,"selection")
	g._confirm_solo_height(133600)
	g._confirm_solo_height(133800)
	check(not g.get_node("GameHUD/Elite").visible,"skip")
	g._confirm_solo_height(999899)
	check(not g.game_over,"early cap")
	g._confirm_solo_height(1000001)
	check(g.game_over and g.best_height==1000001 and g.stats_label.text=="HEIGHT  10000.01 m","cap")
	if is_instance_valid(g): g.queue_free()
	await process_frame

func surfaces(version):
	var shapes := Solo.EXTRA.duplicate()
	for tier in preload("res://infinite_pieces.json").data:
		shapes.append_array(tier.pieces)
	var passed := 0
	for shape in shapes:
		var g = board(version)
		g.start_local_game("infinite",0,0,["native:Cube"],"",true)
		await drop(g,0)
		g.run.count = 251
		g.dropped_count = 251
		for next in [shape,"Rectangular slab"]:
			if g.game_over:
				break
			g.stackable_objects.pop_back().queue_free()
			g.current_asset = "native:"+next
			g.current_stackable = g.create_stackable_object()
			g._connect_current_stackable()
			g._prepare_current_asset()
			var piece = g.current_stackable
			check(is_equal_approx(piece.mass,piece.solid_volume*piece.density_kg_m3),"mass")
			if next == "truncated hexagonal pyramid":
				check(piece.center_of_mass.y < -0.15,"centroid")
			await drop(g,0)
		if g.run.count==253:
			passed+=1
		else:
			print("V",version," maximum gap challenge failed for ",shape)
		g.queue_free()
		await process_frame
	print("V",version," maximum gap full trials ",passed,"/",shapes.size())


func contact_tests(version):
	for x in [0.0, 1.95]:
		var g = board(version)
		g.start_local_game("infinite",0,0,["native:Cube"],"",true)
		await drop(g,0)
		g.stackable_objects.pop_back().queue_free()
		g.current_asset = "native:Cylinder"
		g.current_stackable = g.create_stackable_object()
		g._connect_current_stackable()
		g._prepare_current_asset()
		var piece = g.current_stackable
		var basis := Basis(Vector3.BACK,deg_to_rad(24 if x==0 else 0))
		piece.global_transform = Transform3D(basis,Vector3(x,6,0))
		piece.sync_manual_transform()
		g._request_drop()
		check(piece.global_basis.is_equal_approx(basis),"release snap")
		for frame in 600:
			await physics_frame
			if g.game_over or (g.run.count==2 and g.run.settled(g)):
				break
		print("V",version," cylinder offset ",x," tilt ",piece.rotation_degrees.z," loss ",g.game_over)
		check((g.game_over and absf(piece.rotation_degrees.z)>30) if x>0 else (g.run.count==2 and absf(piece.rotation_degrees.z)<2),"unexpected tip")
		g.queue_free()
		await process_frame
	var distances := []
	for friction in [0.05,Solo.FRICTION,0.9]:
		var g = board(version)
		g.start_local_game("infinite",0,0,["native:Octagonal slab"],"",true)
		var ramp = g.get_node("Ground")
		ramp.physics_material_override = ramp.physics_material_override.duplicate()
		ramp.physics_material_override.rough = false
		ramp.physics_material_override.friction = friction
		ramp.rotation.z = deg_to_rad(30)
		for frame in 3:
			await physics_frame
		var piece = g.current_stackable
		piece.physics_material_override.friction = friction
		var start = ramp.position + ramp.global_basis.y * 0.305
		piece.global_transform = Transform3D(ramp.global_basis,start)
		piece.sync_manual_transform()
		piece.commit_drop()
		for frame in 110:
			await physics_frame
		distances.append(start.x-piece.position.x)
		g.queue_free()
		await process_frame
	print("V",version," slide 30 deg low/default/high ",distances)
	check(distances[0]>distances[1] and distances[1]>0.1 and absf(distances[2])<0.15,"ramp response")


func run():
	for version in [1,2]:
		await contact_tests(version)
		await surfaces(version)
		await progression(version)
		await play(version)
	print("Solo validation completed, failed = ",failed)
	quit(int(failed))
