extends ColorRect

const COLORS = {"orange":"ff743c", "blue":"49b6ff", "mint":"4ee3af", "pink":"f18bae"}
var seats := GridContainer.new()
var occupancy := Label.new()
signal invite
signal customize


class Seat extends VBoxContainer:
	var portrait := Control.new()
	var caption := Button.new()
	var avatar := ""
	var index := 0

	func _ready():
		portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.draw.connect(_paint)
		add_child(portrait)
		caption.flat = true
		caption.clip_text = true
		add_child(caption)

	func _process(_delta):
		if is_visible_in_tree():
			portrait.queue_redraw()

	func _paint():
		var c := portrait.size * Vector2(0.5,0.78)
		var scale_factor := minf(portrait.size.x / 300, portrait.size.y / 340)
		var pulse := sin(Time.get_ticks_msec() * 0.002 + index)
		var tint := Color(COLORS.get(avatar,"83b8b9"))
		portrait.draw_set_transform(c, 0, Vector2.ONE * scale_factor)
		for i in range(5,0,-1):
			portrait.draw_set_transform(c, 0, Vector2(1,0.26) * scale_factor)
			portrait.draw_circle(Vector2.ZERO, 105 + i * 6 + pulse * 3, Color(tint,0.045))
		portrait.draw_circle(Vector2(0,28),108,Color("091c23"))
		portrait.draw_circle(Vector2.ZERO,108,tint)
		portrait.draw_circle(Vector2.ZERO,104,Color("21404a"))
		portrait.draw_set_transform(c + Vector2(0,pulse * 5) * scale_factor,0,Vector2.ONE * scale_factor)
		if avatar.is_empty():
			portrait.draw_dashed_line(Vector2(-72,-185),Vector2(72,-185),tint,3,10)
			portrait.draw_dashed_line(Vector2(-72,-32),Vector2(72,-32),tint,3,10)
			for x in [-72,72]:
				portrait.draw_dashed_line(Vector2(x,-185),Vector2(x,-32),tint,3,10)
			portrait.draw_line(Vector2(-24,-108),Vector2(24,-108),tint,7)
			portrait.draw_line(Vector2(0,-132),Vector2(0,-84),tint,7)
			return
		var ink := Color("102431")
		for side in [-1,1]:
			portrait.draw_line(Vector2(30*side,-58),Vector2(34*side,-12),ink,18)
			portrait.draw_circle(Vector2(36*side,-10),17,tint)
			portrait.draw_line(Vector2(62*side,-98),Vector2(96*side,-62),ink,15)
			portrait.draw_circle(Vector2(96*side,-62),16,tint)
		portrait.draw_rect(Rect2(-53,-110,106,70),tint.darkened(0.27))
		if avatar == "blue":
			portrait.draw_circle(Vector2(0,-205),13,tint)
			portrait.draw_line(Vector2(0,-205),Vector2(0,-167),tint,6)
			portrait.draw_rect(Rect2(-80,-164,160,85),tint)
			for y in [-164,-79]:
				portrait.draw_set_transform(c + Vector2(0,pulse*5+y)*scale_factor,0,Vector2(1,0.26)*scale_factor)
				portrait.draw_circle(Vector2.ZERO,80,tint.lightened(0.35) if y == -164 else tint)
			portrait.draw_set_transform(c + Vector2(0,pulse*5)*scale_factor,0,Vector2.ONE*scale_factor)
			portrait.draw_rect(Rect2(-65,-140,130,47),ink)
		elif avatar == "mint":
			portrait.draw_circle(Vector2(0,-123),84,tint)
		elif avatar == "pink":
			portrait.draw_colored_polygon(PackedVector2Array([Vector2(0,-217),Vector2(96,-66),Vector2(-96,-66)]),tint)
		else:
			portrait.draw_rect(Rect2(-78,-182,156,115),tint)
			portrait.draw_colored_polygon(PackedVector2Array([Vector2(-78,-182),Vector2(-55,-199),Vector2(94,-199),Vector2(78,-182)]),tint.lightened(0.32))
			portrait.draw_colored_polygon(PackedVector2Array([Vector2(78,-182),Vector2(94,-199),Vector2(94,-84),Vector2(78,-67)]),tint.darkened(0.25))
		for x in [-24,24]:
			var eye := Color.CYAN if avatar == "blue" else ink
			portrait.draw_circle(Vector2(x,-119),10,eye)
			portrait.draw_circle(Vector2(x-2,-123),3,Color.WHITE)
		portrait.draw_arc(Vector2(0,-104),19,0.25,PI-0.25,18,ink,6,true)


func _ready():
	name = "PartyStage"
	color = Color("102f37")
	add_child(occupancy)
	occupancy.position = Vector2(20,12)
	occupancy.add_theme_font_size_override("font_size",22)
	add_child(seats)
	resized.connect(_layout)
	_layout()
	seats.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	seats.offset_top = 45
	seats.offset_bottom = -12
	for index in 4:
		var seat := Seat.new()
		seat.index = index
		seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat.size_flags_vertical = Control.SIZE_EXPAND_FILL
		seats.add_child(seat)
		seat.caption.pressed.connect(func():
			if seat.avatar.is_empty():
				invite.emit()
			else:
				customize.emit()
		)


func populate(players: Array, local_id: String):
	occupancy.text = "YOUR PARTY  ·  %d/4" % players.size()
	for index in 4:
		var seat = seats.get_child(index)
		if index >= players.size():
			seat.avatar = ""
			seat.caption.text = "+   Invite Friend"
			seat.caption.disabled = false
			continue
		var player = players[index]
		var self_player = player.id == local_id
		seat.avatar = player.get("avatar",COLORS.keys()[index])
		seat.caption.disabled = not self_player
		seat.caption.text = player.name + ("  (you)" if self_player else "")
		seat.caption.text += "\n" + ("Leader  ·  " if index == 0 else "") + ("Ready" if player.ready else "Waiting")
		seat.caption.add_theme_color_override("font_disabled_color",Color("94f5cf") if player.ready else Color("e4edef"))


func _layout():
	var portrait = size.y > size.x
	seats.columns = 2 if portrait or size.x < 980 else 4
	occupancy.add_theme_font_size_override("font_size",48 if portrait else 22)
	seats.offset_top = 90 if portrait else 45
	for seat in seats.get_children():
		seat.caption.add_theme_font_size_override("font_size",46 if portrait else 23)
