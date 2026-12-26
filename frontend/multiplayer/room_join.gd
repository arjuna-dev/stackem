extends "res://frontend/multiplayer/party_modal.gd"

var code := LineEdit.new()
var join := Button.new()
var feedback := Label.new()
signal submit(code: String)


func _ready():
	super()
	preferred = Vector2(680,330)
	vertical = Vector2(1320,600)
	title.text = "Join room"
	code.placeholder_text = "Room code"
	code.max_length = 8
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.clear_button_enabled = true
	code.text_submitted.connect(func(_input): _submit())
	code.text_changed.connect(func(_value):
		join.disabled = code.text.strip_edges().length()!=8
		feedback.text = ""
	)
	body.add_child(code)
	feedback.theme_type_variation = &"StatusLabel"
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(feedback)
	join.text = "Join room"
	join.theme_type_variation = &"PrimaryButton"
	join.pressed.connect(_submit)
	body.add_child(join)


func _layout():
	var portrait := get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	code.add_theme_font_size_override("font_size",52 if portrait else 30)
	join.add_theme_font_size_override("font_size",42 if portrait else 23)
	feedback.add_theme_font_size_override("font_size",34 if portrait else 18)
	super()


func present():
	code.clear()
	feedback.text = "Enter the 8-character room code."
	join.disabled = true
	present_card(code)


func _submit():
	var value := code.text.strip_edges().to_upper()
	if value.length() != 8 or not value.is_valid_hex_number(false):
		feedback.text = "Check your 8-character room code."
		return
	submit.emit(value)
	close()
