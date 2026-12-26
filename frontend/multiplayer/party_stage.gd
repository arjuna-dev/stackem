extends PanelContainer

const Art = preload("res://frontend/multiplayer/avatar_art.gd")
const Style = preload("res://frontend/menu/stackem_theme.gd")
const COLORS = Art.COLORS
var seats := GridContainer.new()
var occupancy := Label.new()
signal invite
signal customize


class Seat extends VBoxContainer:
	var portrait := Art.new()
	var target := Button.new()
	var caption := Button.new()
	var avatar := ""
	var index := 0
	var occupant := ""
	signal activated

	func _ready():
		add_theme_constant_override("separation", 6)
		target.size_flags_vertical = Control.SIZE_EXPAND_FILL
		target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_child(target)
		target.add_child(portrait)
		portrait.index = index
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		target.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		target.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		target.add_theme_stylebox_override("hover", Style._box(Color("172629"),Color("39484a"),1,18,0,0))
		target.add_theme_stylebox_override("pressed", Style._box(Style.INK_RAISED,Style.ORANGE,2,18,0,0))
		for button in [target,caption]:
			button.pressed.connect(activated.emit)
			button.mouse_entered.connect(func(): portrait.hovered = not button.disabled)
			button.mouse_exited.connect(func(): portrait.hovered = false)
			button.focus_entered.connect(func(): portrait.hovered = true)
			button.focus_exited.connect(func(): portrait.hovered = false)
		caption.theme_type_variation = &"QuietButton"
		caption.clip_text = true
		caption.focus_mode = Control.FOCUS_NONE
		add_child(caption)

	func assign(player: Dictionary, local: bool):
		occupant = player.get("id","")
		var empty := player.is_empty()
		avatar = "" if empty else Art.normalize(str(player.get("avatar","orange")))
		portrait.avatar = avatar
		for button in [target,caption]:
			button.disabled = not (empty or local)
			button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
			button.tooltip_text = "Invite a friend" if empty else ("Choose your avatar" if local else str(player.name))
		if empty:
			caption.text = "+   Invite Friend"
			caption.add_theme_color_override("font_color",Style.PAPER_MUTED)
			caption.remove_theme_color_override("font_disabled_color")
			target.accessibility_name = "Invite friend to seat %d" % (index+1)
		else:
			caption.text = player.name + ("  (you)" if local else "")
			caption.text += "\n" + ("Leader  ·  " if index == 0 else "") + ("Ready" if player.ready else "Waiting")
			target.accessibility_name = caption.text
			caption.add_theme_color_override("font_color",Style.PAPER)
			caption.add_theme_color_override("font_disabled_color",Style.PAPER if player.ready else Style.PAPER_MUTED)
		caption.custom_minimum_size.y = 88


func _ready():
	name = "PartyStage"
	theme = Style.create()
	var casing = Style._box(Style.INK_DEEP,Color("34474a"),1,20,24,20)
	casing.bg_color.a = 0.92
	add_theme_stylebox_override("panel",casing)
	var layout := VBoxContainer.new()
	add_child(layout)
	occupancy.theme_type_variation = &"Eyebrow"
	layout.add_child(occupancy)
	layout.add_theme_constant_override("separation",12)
	layout.add_child(seats)
	seats.add_theme_constant_override("h_separation",20)
	seats.add_theme_constant_override("v_separation",16)
	seats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for index in 4:
		var seat := Seat.new()
		seat.index = index
		seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat.size_flags_vertical = Control.SIZE_EXPAND_FILL
		seats.add_child(seat)
		seat.activated.connect(func():
			if seat.avatar.is_empty():
				invite.emit()
			else:
				customize.emit()
		)
	resized.connect(_layout)
	_layout()


func populate(players: Array, local_id: String):
	occupancy.text = "YOUR PARTY    ·    %d / 4" % players.size()
	for index in 4:
		var player = players[index] if index < players.size() else {}
		seats.get_child(index).assign(player,not player.is_empty() and player.id==local_id)


func _layout():
	var portrait = size.y > size.x
	seats.columns = 2 if portrait or size.x < 960 else 4
	occupancy.add_theme_font_size_override("font_size",40 if portrait else 21)
	for seat in seats.get_children():
		seat.caption.add_theme_font_size_override("font_size",36 if portrait else 22)
		seat.caption.custom_minimum_size.y = 132 if portrait else 88
