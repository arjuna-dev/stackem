extends SceneTree
const Game = preload("res://main.tscn")
const Save = preload("res://scripts/infinite_save.gd")
func _initialize():
	measure.call_deferred()

func measure():
	var version := int(OS.get_environment("VERSION"))
	var count := int(OS.get_environment("COUNT"))
	var slot := OS.get_temp_dir().path_join("bench-%d.run" % OS.get_process_id())
	var g = Game.instantiate()
	root.add_child(g)
	g.local_mode = "infinite"
	g.run.variant = version
	g.dropped_count = count
	var top := count * 2.702
	g.run.origin_y = 32 * floori((top - 16) / 32) if version == 1 else 0
	g.get_node("Ground").position.y = -g.run.origin_y
	for i in count:
		var pose := Transform3D(Basis.IDENTITY, Vector3(0,1.352+i*2.702-g.run.origin_y,0))
		var row := {"piece":"native:Cube","transform":pose,"origin_y":g.run.origin_y,"mass":20470.32,"friction":0.45,"bounce":0.0,"rough":false,"angular":1.2,"linear":1.0}
		if version == 1 and i < count-40:
			g.run.archived.append(row)
		else:
			g.run.restore_body(g,row)
	g.run.settle(g,count)
	g.run.restore_sleep(g)
	g.start_local_game("infinite",0,0,["native:Cube"],"",true)
	for frame in 8:
		await process_frame
	var start := Time.get_ticks_usec()
	for frame in 120:
		await process_frame
	var idle := (Time.get_ticks_usec()-start)/120000.0
	start = Time.get_ticks_usec()
	if not Save.write(g,slot):
		push_error("save failed")
		quit(1)
		return
	var saving := (Time.get_ticks_usec()-start)/1000.0
	var size := FileAccess.get_file_as_bytes(slot).size()
	g.queue_free()
	await process_frame
	g = Game.instantiate()
	root.add_child(g)
	g.run.variant = version
	start = Time.get_ticks_usec()
	assert(Save.consume(g,slot))
	var loading := (Time.get_ticks_usec()-start)/1000.0
	for frame in 20:
		await process_frame
	var piece = g.current_stackable
	var tr = piece.global_transform
	var bounds = piece.get_world_bounds(tr)
	for i in 8:
		assert(g.camera.is_position_in_frustum(bounds.get_endpoint(i)))
	print("V",version," count ",count," idle ms ",idle," bytes ",size," save/load ms ",saving," / ",loading," bodies ",g.stackable_objects.size()-1," anchored ",g.anchored_count," top ",g.get_tower_height_cm()," memory MB ",OS.get_static_memory_usage()/1e6)
	tr.basis = Basis.IDENTITY
	tr.origin.x = 0.15
	tr.origin.z = 0
	piece.apply_manual_transform(tr)
	g._request_drop()
	for frame in 250:
		await physics_frame
		if piece.has_contacted:
			break
	start = Time.get_ticks_usec()
	for frame in 12:
		await physics_frame
	var ms := (Time.get_ticks_usec()-start)/12000.0
	var awake := 0
	for body in g.stackable_objects:
		if not body.sleeping and not body.freeze and body != piece:
			awake += 1
	print("impact ms/tick ",ms," awake ",awake)
	quit()
