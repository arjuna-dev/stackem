extends Control

# The profile, party and picker share the same character artwork.
const PALETTE = preload("res://frontend/menu/stackem_theme.gd")
const Developer = preload("res://frontend/menu/developer_portrait.gd")
const PREMIUM_IDS := [Developer.CRIMSON, Developer.CYBER]
const PREMIUM_TITLES := ["Crimson Dodecahedron","Cyber Black Icosahedron"]
const IDS := ["orange","blue","green","purple","gold"]
const TITLES := ["Orange cube","Blue cylinder","Red Sphere","Purple pyramid","Golden hexagon"]
const COLORS := {"orange":"ff7337","blue":"4ab2ff","green":"ec4851","purple":"b590ff","gold":"ffbe36"}
const FACE := Color("142127")
const SHINE := Color("fff3d5")

var developer_geometry := {}
var victory_started := -10.0
var avatar := "orange":
	set(value):
		avatar = value
		developer_geometry = Developer.geometry(value) if value in PREMIUM_IDS else {}
		queue_redraw()
var index := 0
var hovered := false:
	set(value):
		hovered = value
		queue_redraw()
var invite_rect := Rect2()
var idle := 0.0

static func normalize(value: String) -> String:
	# Original mint and pink accounts keep their respective characters.
	match value:
		"mint": return "green"
		"pink": return "purple"
	return value if value in IDS or value in PREMIUM_IDS else "orange"


static func accent(value: String) -> Color:
	if value in PREMIUM_IDS:
		return Developer.STYLES[value][3]
	return Color(COLORS.get(value, "ff7337"))


func celebrate() -> void:
	victory_started = idle


func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _process(delta: float):
	if is_visible_in_tree() and not avatar.is_empty():
		idle += delta
		queue_redraw()


func _oval(center: Vector2, x: float, y: float, tint: Color):
	var points := PackedVector2Array()
	for i in 52:
		var a := TAU*i/52
		points.append(center + Vector2(cos(a)*x,sin(a)*y))
	draw_colored_polygon(points,tint)


func _poly(points: Array, color: Color):
	draw_colored_polygon(PackedVector2Array(points),color)


func _stroke(a: Vector2, b: Vector2, color: Color, width: float):
	draw_line(a,b,color,width,true)
	draw_circle(a,width/2,color,true,-1,true)
	draw_circle(b,width/2,color,true,-1,true)


func _eye(center: Vector2, bright := false):
	var ink := Color("8ef9ff") if bright else FACE
	_oval(center,9,12,ink)
	draw_circle(center + Vector2(-2,-4),3,Color.WHITE,true,-1,true)


func _platform(tone: Color):
	var edge = Color("526567") if avatar.is_empty() else tone
	for n in 5:
		_oval(Vector2(0,6),148-6*n,38-n*1.8,Color(edge,0.035))
	_oval(Vector2(0,14),118,32,Color("060e0f"))
	_oval(Vector2(0,8),118,32,Color("243338"))
	_oval(Vector2(0,0),118,32,edge)
	_oval(Vector2(0,0),115,29,Color("19282a"))
	_oval(Vector2(0,0),100,24,Color(edge,0.11))
	_oval(Vector2(0,1),73,13,Color(0,0,0,0.32))


func _draw():
	var k := minf(size.x/312.0,size.y/344.0)
	if k <= 0: return
	var base := Vector2(size.x/2,size.y*0.80)
	var wave := sin(idle*2.3 + index*0.7)
	var tone := Color(COLORS.get(avatar,"9baca6"))
	if not developer_geometry.is_empty():
		tone = Developer.STYLES[avatar][0]
	draw_set_transform(base,0,Vector2.ONE*k)
	_platform(accent(avatar) if avatar in PREMIUM_IDS else tone)
	if avatar.is_empty():
		var accent := PALETTE.ORANGE_HOVER if hovered or get_parent().has_focus() else PALETTE.PAPER_MUTED
		var box := Rect2(-82,-203,164,166)
		invite_rect = Rect2(base+box.position*k, box.size*k)
		draw_rect(box,Color(accent,0.09 if hovered else 0.028))
		var verts := [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]
		for j in 4:
			draw_dashed_line(verts[j],verts[(j+1)%4],Color(accent,0.86),3,10,true,true)
		_stroke(Vector2(-24,-120),Vector2(24,-120),accent,8)
		_stroke(Vector2(0,-144),Vector2(0,-96),accent,8)
		return
	var dark := tone.darkened(0.32)
	var light := tone.lightened(0.36)
	var limb := Color("#090C13") if avatar == Developer.CRIMSON else FACE
	# Short articulated limbs stay grounded even as the head bobs.
	for sign_x in [-1,1]:
		var foot := Vector2(35*sign_x,-5)
		_stroke(foot,Vector2(29*sign_x,-48),limb,19)
		_oval(foot,22,15,Color("#182849") if avatar == Developer.CRIMSON else tone)
		_oval(foot+Vector2(-5,-4),10,4,Color("#A783FF") if avatar == Developer.CRIMSON else light)
		if avatar == Developer.CRIMSON:
			_stroke(foot + Vector2(-16, 9), foot + Vector2(16, 9), Developer.TEAL, 3)
	_stroke(Vector2(-38,-57),Vector2(38,-57),dark,34)
	var celebrating := clampf((idle - victory_started) / 0.85, 0.0, 1.0)
	var bounce := sin(celebrating * PI) * 19.0
	draw_set_transform(base + Vector2(0, wave * 3 - bounce) * k, 0, Vector2.ONE * k)
	for hand in [-1,1]:
		var up: bool = hand==1 and (avatar in ["orange","green","gold"] or avatar in PREMIUM_IDS)
		var elbow := Vector2(93*hand,-68)
		var wrist := Vector2(112*hand,-113+wave*7 if up else -55.0)
		_stroke(Vector2(52*hand,-95),elbow,limb,14)
		_stroke(elbow,wrist,limb,14)
		draw_circle(wrist,17,dark,true,-1,true)
		draw_circle(wrist+Vector2(-1,-3),16,limb if avatar == Developer.CRIMSON else tone,true,-1,true)
		draw_circle(wrist+Vector2(-6,-8),4,limb if avatar == Developer.CRIMSON else light,true,-1,true)
	if not developer_geometry.is_empty():
		_draw_developer(wave)
		return
	match avatar:
		"orange":
			draw_rect(Rect2(-82,-197,149,137),tone)
			_poly([Vector2(-82,-197),Vector2(-55,-220),Vector2(94,-220),Vector2(67,-197)],light)
			_poly([Vector2(67,-197),Vector2(94,-220),Vector2(94,-83),Vector2(67,-60)],dark)
			_stroke(Vector2(-70,-186),Vector2(-42,-186),light,5)
			for x in [-37,23]: _eye(Vector2(x,-137))
			draw_arc(Vector2(-7,-118),24,0.23,PI-0.23,24,FACE,7,true)
		"blue":
			_stroke(Vector2(0,-196),Vector2(0,-237),dark,6)
			draw_circle(Vector2(0,-239),12,Color("ee5a2f"),true,-1,true)
			_oval(Vector2(0,-83),82,25,tone)
			draw_rect(Rect2(-82,-194,164,112),tone)
			draw_rect(Rect2(55,-191,27,108),dark)
			_oval(Vector2(0,-194),82,24,light)
			_oval(Vector2(0,-194),64,16,tone)
			_stroke(Vector2(-45,-138),Vector2(45,-138),FACE,46)
			for x in [-28,28]: _eye(Vector2(x,-138),true)
			_stroke(Vector2(-13,-96),Vector2(13,-96),FACE,6)
		"green":
			draw_circle(Vector2(0,-137),89,dark,true,-1,true)
			draw_circle(Vector2(-6,-144),82,tone,true,-1,true)
			_oval(Vector2(-36,-199),23,10,light)
			for x in [-33,33]:
				draw_arc(Vector2(x,-132),12,PI+0.15,TAU-0.15,16,FACE,7,true)
				_oval(Vector2(x*1.34,-117),12,6,Color("ffad82"))
			_oval(Vector2(0,-110),14,13,FACE)
			_oval(Vector2(0,-104),9,5,Color("ff876d"))
		"purple":
			_poly([Vector2(0,-244),Vector2(-100,-66),Vector2(61,-49)],tone)
			_poly([Vector2(0,-244),Vector2(61,-49),Vector2(106,-88)],dark)
			_poly([Vector2(0,-244),Vector2(-100,-66),Vector2(-77,-82)],light)
			_eye(Vector2(-39,-112))
			_stroke(Vector2(3,-111),Vector2(24,-118),FACE,7)
			draw_arc(Vector2(-11,-98),17,0.1,PI-0.6,14,FACE,6,true)
		"gold":
			for offset in [Vector2(11,8), Vector2.ZERO]:
				var shape := PackedVector2Array()
				for i in 6:
					shape.append(offset+Vector2(93,0).rotated(TAU*i/6)+Vector2(0,-140))
				draw_colored_polygon(shape, dark if offset else tone)
			_stroke(Vector2(-50,-190),Vector2(-27,-209),light,7)
			for x in [-32,32]:
				var star := PackedVector2Array()
				for i in 8:
					star.append(Vector2(x,-147)+Vector2(17 if i%2==0 else 7,0).rotated(i*PI/4))
				draw_colored_polygon(star,FACE)
			_oval(Vector2(0,-108),24,13,FACE)
			_stroke(Vector2(-12,-114),Vector2(12,-114),SHINE,5)


func _draw_developer(wave: float) -> void:
	var style: Array = Developer.STYLES[avatar]
	var rotation := Basis.from_euler(Vector3(0.15, (0.0 if avatar == Developer.CRIMSON else 0.27) + wave * 0.20, -0.08))
	var center := Vector2(0, -139)
	var points := PackedVector3Array()
	for vertex in developer_geometry.vertices:
		points.append(rotation * vertex * 68.0)
	for face in developer_geometry.faces:
		var normal := (points[face[1]] - points[face[0]]).cross(points[face[2]] - points[face[0]]).normalized()
		if normal.z <= 0.0:
			continue
		var polygon := PackedVector2Array()
		for index in face:
			var point := points[index]
			polygon.append(center + Vector2(point.x, -point.y))
		var light := maxf(0.0, normal.dot(Vector3(-0.5, 0.7, 0.51)))
		draw_colored_polygon(polygon, style[0].lerp(style[1], light))
		polygon.append(polygon[0])
		draw_polyline(polygon, style[2], 2.5, true)
	if avatar == Developer.CRIMSON:
		if not Developer.face_visible(rotation):
			return
		var face: PackedInt32Array = developer_geometry.faces[0]
		var depth: float = developer_geometry.vertices[face[0]].z * 68.0 + 0.6
		for stroke in Developer.coding_strokes(avatar, idle):
			for index in range(1, stroke.size()):
				var a := rotation * Vector3(stroke[index - 1].x * 0.65, -stroke[index - 1].y * 0.65, depth)
				var b := rotation * Vector3(stroke[index].x * 0.65, -stroke[index].y * 0.65, depth)
				_stroke(center + Vector2(a.x, -a.y), center + Vector2(b.x, -b.y), Developer.TEAL, 3.5)
		var previous := Vector3(11, -15, depth)
		for i in range(1, 13):
			var angle := i * PI / 12.0
			var next := Vector3(cos(angle) * 11, -15 - sin(angle) * 11, depth)
			var a := rotation * previous
			var b := rotation * next
			_stroke(center + Vector2(a.x, -a.y), center + Vector2(b.x, -b.y), Color("#D4E4DF"), 2.5)
			previous = next
	else:
		for stroke in Developer.coding_strokes(avatar, idle):
			for index in range(1, stroke.size()):
				_stroke(center + stroke[index - 1], center + stroke[index], Developer.TEAL, 5.0)
		draw_arc(center + Vector2(0, 20), 19, 0.25, PI - 0.25, 20, Color("#D4E4DF"), 4.0, true)
