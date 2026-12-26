extends "res://frontend/multiplayer/party_modal.gd"

const Modes = preload("res://game_modes.gd")
const COPY = {
	"coop_high_rise":["High Rise","Build together. Reach new heights."],
	"coop":["Stack Forge","Master every shape together."],
	"pieces":["Stack Sprint","Speed and precision."],
	"height":["Sky Race","Reach the highest point."],
	"survival":["Last Standing","One tower. One survivor."],
}
var coop := HBoxContainer.new()
var versus := HBoxContainer.new()
var cards := {}
var labels: Array[Label] = []
signal picked(index: int)


class Icon extends Control:
	var id := ""

	func bar(center: Vector2, width: float, height: float, shade: Color):
		var shape := Style._box(shade,shade,0,4,0,0)
		draw_style_box(shape,Rect2(center-Vector2(width,height)*0.5, Vector2(width,height)))

	func _draw():
		var radius := minf(size.x,size.y)/2.0
		draw_set_transform(size/2,0,Vector2.ONE * radius/48.0)
		var accent := Style.ORANGE
		var paper := Style.PAPER
		draw_circle(Vector2.ZERO,46,Color(accent,0.1),true,-1,true)
		match id:
			"coop_high_rise":
				for i in 3:
					bar(Vector2(0,20-13*i),46-i*8,10,paper)
				draw_polyline([Vector2(-12,-16),Vector2(0,-28),Vector2(12,-16)],accent,6,true)
			"coop":
				bar(Vector2(-14,15),24,22,accent)
				draw_circle(Vector2(13,15),12,paper,true,-1,true)
				draw_colored_polygon([Vector2(-15,-3),Vector2(13,-3),Vector2(-1,-29)],paper)
			"pieces":
				for i in 3: bar(Vector2(-14,14*i-12),27-6*i,5,paper)
				draw_colored_polygon([Vector2(8,-27),Vector2(-3,5),Vector2(10,5),Vector2(4,31),Vector2(31,-6),Vector2(17,-6),Vector2(26,-27)],accent)
			"height":
				bar(Vector2(0,9),58,14,paper)
				draw_circle(Vector2(-5,4),13,paper,true,-1,true)
				draw_circle(Vector2(12,5),10,paper,true,-1,true)
				bar(Vector2(0,-8),6,34,accent)
				draw_polyline([Vector2(-13,-12),Vector2(0,-26),Vector2(13,-12)],accent,6,true)
			"survival":
				bar(Vector2(0,21),47,9,paper)
				bar(Vector2(-4,9),34,9,paper)
				draw_set_transform(size/2+Vector2(8,-12)*radius/48.0,0.28,Vector2.ONE*radius/48.0)
				bar(Vector2.ZERO,29,26,accent)
				bar(Vector2(-6,-2),4,7,Style.INK_DEEP)
				bar(Vector2(6,-2),4,7,Style.INK_DEEP)


class Card extends Button:
	var title := Label.new()
	var description := Label.new()
	var glyph := Icon.new()
	var mark := Label.new()
	var selected := -1
	var compact := false

	func _ready():
		compact = name=="PartyMode"
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 24
		row.offset_right = -24
		row.add_theme_constant_override("separation",17)
		row.add_child(glyph)
		var lines := VBoxContainer.new()
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lines)
		lines.add_theme_constant_override("separation",5)
		lines.add_child(title)
		lines.add_child(description)
		for label in [title,description,mark]:
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		description.theme_type_variation = &"MutedLabel"
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mark.text = "›" if compact else ""
		mark.add_theme_color_override("font_color",Style.ORANGE_HOVER)
		row.add_child(mark)
		set_active(false)
		add_theme_stylebox_override("hover",Style._box(Style.INK_RAISED,Style.ORANGE_HOVER,2,17,0,0))
		add_theme_stylebox_override("pressed",Style._box(Color("43291e"),Style.ORANGE,2,17,0,0))
		add_theme_stylebox_override("focus",Style._outline(Style.ORANGE,3,17))
		add_theme_stylebox_override("disabled",Style._box(Style.INK_DEEP,Color("39494c"),1,17,0,0))
		layout_card(false)


	func layout_card(tall: bool):
		var dimension := (116 if compact else 92) if tall else (88 if compact else 76)
		glyph.custom_minimum_size = Vector2(dimension,dimension)
		title.add_theme_font_size_override("font_size",(42 if compact else 35) if tall else (29 if compact else 24))
		description.add_theme_font_size_override("font_size",(31 if compact else 26) if tall else (20 if compact else 18))
		mark.add_theme_font_size_override("font_size",56 if compact else 31)
		custom_minimum_size.y = (184 if tall else 132) if compact else 150


	func set_active(is_current: bool):
		var color = Color("37281f") if is_current else Style.INK
		var outline = Style.ORANGE if is_current else Color("415154")
		add_theme_stylebox_override("normal",Style._box(color,outline,3 if is_current else 1,17,0,0))
		if not compact:
			mark.text = "✓" if is_current else ""
			title.add_theme_color_override("font_color",Style.ORANGE_HOVER if is_current else Style.PAPER)


	func select(index: int):
		selected = index
		glyph.id = Modes.online_mode_id(index)
		glyph.queue_redraw()
		title.text = COPY[glyph.id][0]
		description.text = COPY[glyph.id][1]
		accessibility_name = title.text + ". " + description.text


	func get_item_text(index: int) -> String:
		return COPY[Modes.online_mode_id(index)][0]


	var item_count: int:
		get: return Modes.ONLINE_MODES.size()


func _ready():
	super()
	preferred = Vector2(1580,735)
	vertical = Vector2(1800,1280)
	title.text = "Choose a game mode"
	_section("COOPERATIVE",coop,["coop_high_rise","coop"])
	_section("COMPETITIVE",versus,["pieces","height","survival"])


func _section(caption: String, row: HBoxContainer, ids: Array):
	var title_row := Label.new()
	title_row.theme_type_variation = &"Eyebrow"
	title_row.text = caption
	labels.append(title_row)
	body.add_child(title_row)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",16)
	body.add_child(row)
	for id in ids:
		var index := Modes.online_mode_ids().find(id)
		var card := Card.new()
		row.add_child(card)
		card.select(index)
		cards[index] = card
		card.pressed.connect(_choose.bind(index))


func _layout():
	var tall := get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	for label in labels:
		label.add_theme_font_size_override("font_size",31 if tall else 18)
	for card in cards.values():
		card.layout_card(tall)
	super()


func present(index: int):
	for i in cards:
		cards[i].set_active(i==index)
	present_card(cards[index])


func _choose(index: int):
	close()
	picked.emit(index)
