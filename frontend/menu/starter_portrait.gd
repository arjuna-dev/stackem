extends Node3D

# Model in the same units as AvatarArt so the face, limbs and pedestal
# retain their original sizes and placement when viewed from the front.
const Art = preload("res://frontend/multiplayer/avatar_art.gd")
const Developer = preload("res://frontend/menu/developer_portrait.gd")
var tone: Color
var developer_id := ""
var coding_cursor: Node3D
var head := Node3D.new()
var waving_hand: Node3D
var time := 0.0


func build(id: String):
	var premium := id in Art.PREMIUM_IDS
	tone = Developer.STYLES[id][0] if premium else Color(Art.COLORS[id])
	var glow := Art.accent(id)
	scale = Vector3.ONE * 0.02
	position.y = -2.35
	add_child(head)
	head.position.y = 136
	_disc(self, 123, 16, -16, Color("18252c"))
	_disc(self, 121, 4, -6, glow)
	_disc(self, 117, 5, -5, Color("1b2831"))
	for side in [-1,1]:
		_line(self,Vector3(side*34,0,0),Vector3(side*28,55,0),9,Art.FACE)
		_sphere(self,Vector3(side*35,13,10),Vector3(23,16,27),tone)
		var raised: bool = side == 1 and (id in ["orange","green","gold"] or premium)
		var elbow := Vector3(side*92,68,0)
		_line(self, Vector3(side*48,95,0), elbow, 12, Art.FACE)
		var arm := Node3D.new()
		add_child(arm)
		arm.position = elbow
		var hand := Vector3(side*20,45 if raised else -13,14)
		_line(arm, Vector3.ZERO, hand, 12, Art.FACE)
		_sphere(arm, hand, Vector3.ONE*17, tone)
		if raised:
			waving_hand = arm
	if premium:
		_build_developer(id)
		return
	match id:
		"orange":
			var cube := BoxMesh.new()
			cube.size = Vector3(149,137,135)
			_part(head,cube,Vector3.ZERO,tone)
			for x in [-30,30]:
				_eye(Vector3(x,0,68))
			_smile(Vector3(0,-19,69),24)
			_line(head, Vector3(-58,54,69), Vector3(-30,54,69), 2.5, tone.lightened(0.42))
		"blue":
			_disc(head,82,112,0,tone)
			_disc(head,69,4,56,tone.lightened(0.35))
			_line(head, Vector3(0,56,0),Vector3(0,101,0),3,tone.darkened(0.35))
			_sphere(head,Vector3(0,101,0),Vector3.ONE*12,Color("ee5a2f"))
			_sphere(head,Vector3(0,0,68),Vector3(63,23,20),Art.FACE)
			for x in [-28,28]:
				_eye(Vector3(x,0,86), Color("8ef9ff"))
			_line(head,Vector3(-13,-37,80),Vector3(13,-37,80),3,Art.FACE)
		"green":
			_sphere(head,Vector3.ZERO,Vector3.ONE*89,tone)
			for x in [-33,33]:
				_smile(Vector3(x,-3,83),-12)
				_sphere(head,Vector3(x*1.34,-19,75),Vector3(12,6,4),Color("ffad82"))
			_sphere(head,Vector3(0,-27,85),Vector3(14,13,4),Art.FACE)
			_sphere(head,Vector3(0,-33,89),Vector3(9,5,2),Color("ff876d"))
		"purple":
			var pyramid := CylinderMesh.new()
			pyramid.radial_segments = 4
			pyramid.top_radius = 0
			pyramid.bottom_radius = 122
			pyramid.height = 192
			var body := _part(head,pyramid,Vector3(0,6,0),tone)
			body.rotation.y = PI/4
			_eye(Vector3(-32,-25,60))
			_line(head, Vector3(10,-24,60), Vector3(31,-17,56), 3.5, Art.FACE)
			_smile(Vector3(0,-38,67),17)
		"gold":
			var hex = _disc(head,93,64,0,tone)
			hex.mesh.radial_segments = 6
			hex.rotation.x = PI/2
			for x in [-32,32]:
				for i in 4:
					var axis := Vector3(cos(PI*i/4),sin(PI*i/4),0) * (15 if i%2 == 0 else 8)
					var center := Vector3(x,9,34)
					_line(head,center-axis,center+axis,3,Art.FACE)
			_sphere(head, Vector3(0,-28,33), Vector3(24,13,3), Art.FACE)
			_line(head, Vector3(-12,-22,37), Vector3(12,-22,37), 2.5, Art.SHINE)


func _process(delta: float):
	time += delta
	head.position.y = 136 + 3 * sin(time * 2.3)
	if waving_hand:
		waving_hand.rotation.z = 0.21 * sin(time * 2.3)
	if developer_id == Developer.CRIMSON:
		coding_cursor.visible = fmod(time, 1.35) < 0.95
	elif developer_id == Developer.CYBER:
		coding_cursor.position.y = sin(time * 3.0) * 3.0


func _build_developer(id: String) -> void:
	developer_id = id
	var style: Array = Developer.STYLES[id]
	var solid := Developer.geometry(id)
	var body := _part(head, Developer.body_mesh(solid), Vector3.ZERO, tone)
	body.name = "DeveloperAvatarBody"
	body.scale = Vector3.ONE * 68.0
	body.rotation = Vector3(0.14, -0.21, 0.10)
	var material := body.material_override as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.metallic = 0.53
	material.roughness = 0.31
	material.emission_enabled = true
	material.emission = style[1]
	material.emission_energy_multiplier = 0.22
	var edges := Node3D.new()
	head.add_child(edges)
	edges.rotation = body.rotation
	var drawn := {}
	for face in solid.faces:
		for i in face.size():
			var a: int = face[i]
			var b: int = face[(i + 1) % face.size()]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if drawn.has(edge):
				continue
			drawn[edge] = true
			var line := _line(edges, solid.vertices[a] * 68.0, solid.vertices[b] * 68.0, 1.5, style[2])
			if id == Developer.CRIMSON:
				_glow(line, style[2], 0.75)
	coding_cursor = Node3D.new()
	head.add_child(coding_cursor)
	var strokes := Developer.coding_strokes(id, 0.0)
	for index in strokes.size():
		var stroke := strokes[index]
		var parent := coding_cursor if index == 1 else head
		for i in range(1, stroke.size()):
			var a := stroke[i - 1]
			var b := stroke[i]
			_glow(_line(parent, Vector3(a.x, -a.y, 87.0), Vector3(b.x, -b.y, 87.0),
				2.6, Developer.TEAL), Developer.TEAL, 1.0)
	_smile(Vector3(0, -20, 86), 18, Color("#D4E4DF"))


func _glow(node: MeshInstance3D, color: Color, energy: float) -> void:
	var material := node.material_override as StandardMaterial3D
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy


func _part(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.54
	material.metallic = 0.08
	instance.material_override = material
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


func _sphere(parent: Node3D, at: Vector3, extent: Vector3, color: Color):
	var mesh := SphereMesh.new()
	mesh.radial_segments = 24
	mesh.rings = 12
	var node := _part(parent,mesh,at,color)
	node.scale = extent * 2


func _disc(parent: Node3D, radius: float, height: float, y: float, color: Color):
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return _part(parent,mesh,Vector3(0,y,0),color)


func _line(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = a.distance_to(b)+radius*2
	mesh.radial_segments = 12
	mesh.rings = 4
	var node := _part(parent,mesh,(a+b)*0.5,color)
	node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	return node


func _eye(position3d: Vector3, color := Art.FACE):
	_sphere(head,position3d,Vector3(9,12,4),color)
	_sphere(head,position3d+Vector3(-2,4,4),Vector3.ONE*3,Color.WHITE)


func _smile(center: Vector3, radius: float, color := Art.FACE):
	var last := center + Vector3(radius,0,0)
	for i in range(1,13):
		var angle := i*PI/12
		var point := center + Vector3(cos(angle),-sin(angle),0)*radius
		_line(head,last,point,3.5,color)
		last = point
