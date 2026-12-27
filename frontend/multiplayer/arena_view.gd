extends Node3D

const Factory = preload("res://native_piece_factory.gd")
const TowerStyle = preload("res://scripts/tower_style.gd")
const AvatarArt = preload("res://frontend/multiplayer/avatar_art.gd")
const SIDE := 42.0
var centers := {}
var walls: Array[RID] = []
var markers: Array[Label3D] = []
var models := {}
var frames := {}
var targets := {}
var last := {}
var shown := {}
var frame := 0
var game
var overview := false
var own_focus: Vector3
var own_zoom: float
var own_pitch: float
var middle: Vector3


func setup(board, players: Array, pid: String) -> void:
	game = board
	var points := [Vector3(-1,0,0), Vector3(1,0,0)]
	if players.size() == 3:
		points = [Vector3(-1,0,1), Vector3(1,0,1), Vector3(0,0,-1)]
	elif players.size() > 3:
		points = [Vector3(-1,0,1),Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]
	for i in players.size():
		centers[players[i].id] = points[i] * (SIDE * 0.5)
	middle = -centers[pid]
	var ground = game.get_node("Ground/MeshInstance3D")
	# Each playable surface ends exactly at its containment walls.
	ground.hide()
	for i in players.size():
		var player = players[i]
		var zone: Vector3 = centers[player.id] + middle
		centers[player.id] = zone
		var accent := AvatarArt.accent(AvatarArt.normalize(player.get("avatar", "orange")))
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.name = "ArenaFloor%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(40,2,40)
		floor_mesh.mesh = box
		floor_mesh.position = zone + Vector3.DOWN
		TowerStyle.ground_visuals(floor_mesh, game.cosmic_platform, accent)
		add_child(floor_mesh)
		if player.id != pid:
			var pad := Node3D.new()
			pad.position = zone + Vector3.UP * 0.16
			add_child(pad)
			TowerStyle.pad_visuals(pad, Vector3(6,0.32,6), game.cosmic_platform)
		var label := Label3D.new()
		label.text = player.name + (" · YOU" if player.id == pid else "")
		label.position = zone + Vector3(-12,0.5,-18)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = preload("res://scripts/cosmic_hud.gd").CYAN if game.cosmic_platform else accent
		label.font_size = 58
		label.pixel_size = 0.020
		markers.append(label)
		add_child(label)
	# Local containment only. Opponents are meshes with no physics RIDs.
	for side in [-1,1]:
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(42,1000,42)-axis*41
			shape.shape = box
			wall.position = axis*20.5*side + Vector3.UP*499
			wall.add_child(shape)
			add_child(wall)
			walls.append(wall.get_rid())
	game.camera.max_zoom = 165
	game.camera.distance_from_target = 180
	game.camera.far = 2000


func toggle() -> void:
	var camera = game.camera
	overview = not overview
	if overview:
		own_focus = camera.focus_position
		if not game.terrain.sky:
			camera.set_focus_target(null)
		own_pitch = camera.pitch
		own_zoom = camera.size
		camera.focus_position = middle
		camera.pitch = -62
		camera.size = 110 if centers.size() > 2 else 80
	else:
		camera.focus_position = Vector3(0,2+game.terrain.height/100.0,0) if game.terrain.sky and game.terrain.fallen.is_empty() else own_focus
		if not game.terrain.sky and is_instance_valid(game.current_stackable):
			camera.set_focus_target(game.current_stackable)
		camera.pitch = own_pitch
		camera.size = own_zoom
	camera._update_camera()


func add_shape(owner_id: String, id: int, asset: String) -> void:
	var key := owner_id + "/" + str(id)
	if models.has(key):
		return
	var visual = Factory.create_infinite(asset.trim_prefix("native:"))
	TowerStyle.finish(visual, game.spectrum_blocks)
	visual.visible = false
	add_child(visual)
	models[key] = visual


func receive(data: Dictionary) -> void:
	var player = data.owner
	if not centers.has(player) or data.frame <= frames.get(player,0):
		return
	frames[player] = data.frame
	for entry in data.changes:
		var key = player + "/" + str(int(entry.id))
		if not models.has(key):
			continue
		var pose: Transform3D = game._dictionary_to_transform(entry)
		pose.origin += centers[player]
		if entry.get("parked",false):
			models[key].hide()
			targets.erase(key)
			continue
		if not models[key].visible:
			models[key].transform = pose
			models[key].show()
		targets[key] = pose


func _process(delta: float) -> void:
	# Keep world-space names away from the instructions and bottom HUD when
	# orbiting or zooming in. The standings remain visible at every zoom.
	var area := get_viewport().get_visible_rect().size
	for marker in markers:
		var point: Vector2 = game.camera.unproject_position(marker.global_position)
		marker.visible = game.camera.size >= 32 and point.x > 110 and point.x < area.x - 110 and point.y > 205 and (point.y < area.y - 295 or point.x < area.x - 600)

	for key in targets.keys():
		var model = models[key]
		model.transform = model.transform.interpolate_with(targets[key],1.0-exp(-22*delta))
		if model.transform.is_equal_approx(targets[key]):
			model.transform = targets[key]
			targets.erase(key)


func publish(room) -> void:
	# The server accepts motion only after GO. Keep the first pose unsent until then.
	if room.phase != "playing":
		return
	var changes := []
	for piece in game.stackable_objects:
		var pose: Transform3D = piece.global_transform
		if last.has(piece) and shown[piece] == piece.visible and last[piece].is_equal_approx(pose):
			continue
		last[piece] = pose
		var entry = game._transform_to_dictionary(pose)
		entry.id = piece.multiplayer_piece_index
		shown[piece] = piece.visible
		if not piece.visible:
			entry.parked = true
		changes.append(entry)
	if not changes.is_empty():
		frame += 1
		room.send({"action":"motion","frame":frame,"changes":changes})
