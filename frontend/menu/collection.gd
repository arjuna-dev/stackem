extends "res://frontend/multiplayer/party_modal.gd"

const Preview = preload("res://frontend/menu/collection_preview.gd")
const RARITY := {
	"Standard": Color("A0A0A0"),
	"Rare": Color("45AFF0"),
	"Epic": Color("AD85F2"),
	"Legendary": Color("FFC744"),
	"Exclusive": Color("E94B4B"),
	"Developer": Color("36D8D0")
}
const CATEGORIES := {"Avatars":"avatar", "Themes":"theme", "Blocks":"blocks"}
# Category and ID form a key. The two starter finishes share a server ID.
const CATALOG := {
	"avatar": {
		"orange":["Orange Cube", "Standard", "A bright orange cube with softly rounded edges."],
		"blue":["Blue Cylinder", "Standard", "A cool blue finish on a cylindrical avatar."],
		"green":["Red Sphere", "Standard", "A smooth sphere in vivid red."],
		"purple":["Purple Pyramid", "Standard", "A violet pyramid with a pointed silhouette."],
		"gold":["Golden Hexagon", "Standard", "A six-sided avatar with a golden finish."],
		"crimson_dodecahedron":["Crimson Dodecahedron", "Developer", "Twelve pentagonal faces in a deep crimson finish."],
		"cyber_black_icosahedron":["Cyber Black Icosahedron", "Developer", "Twenty triangular faces in metallic black."],
	},
	"theme": {
		"default":["Midnight Graphite", "Standard", "A dark graphite arena with the classic HUD."],
		"cosmic_obsidian":["Cosmic Obsidian", "Developer", "Celestial Core platforms and a cyan HUD beneath the stars."],
	},
	"blocks": {
		"default":["Classic Colors", "Standard", "The original color palette for each piece."],
		"obsidian_spectrum":["Obsidian Spectrum", "Developer", "Dark metallic blocks with neon edges unique to each piece."],
	}
}

var inventory
var screen := ""
var active_tab := ""
var category := ""
var selected := ""
var player
var menu
var tabs := HBoxContainer.new()
var coming_soon := Label.new()
var description := Label.new()
var cards := VBoxContainer.new()
var preview := Preview.new()
var identity := Label.new()
var item_title := Label.new()
var rarity := Label.new()
var status := Label.new()
var redeem_button := Button.new()
var action := Button.new()
var code := LineEdit.new()
var submit := Button.new()
var redeem_row := HBoxContainer.new()
var content := HBoxContainer.new()
var pending := false
var generation := 0
var layout_queued := false


func add_navigation(row: Container, player_label: Control, play := false):
	player = player_label
	menu = get_parent() if play else get_parent().app.menu
	var links := ["Locker","Shop","Profile"]
	if play:
		links.push_front("Play")
	for page in links:
		var button := Button.new()
		button.name = page
		button.text = page
		button.theme_type_variation = &"QuietButton"
		if play:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		if play:
			row.move_child(button,links.find(page))
		if page == "Play":
			button.theme_type_variation = &"PrimaryButton"
			button.pressed.connect(func():
				menu._set_modes(false)
				menu.main_content.get_node("Infinite").get_child(0).grab_focus()
			)
		else:
			button.pressed.connect(open.bind(page))


func _ready():
	super()
	dim.resized.connect(_queue_layout)
	panel.minimum_size_changed.connect(_queue_layout)
	preferred = Vector2(1410, 890)
	vertical = Vector2(1470, 1280)
	inventory = get_node_or_null("/root/Cosmetics")
	if inventory:
		inventory.changed.connect(_refresh)
	body.get_child(0).add_child(redeem_button)
	body.get_child(0).move_child(redeem_button, 1)
	redeem_button.text = "Redeem Code"
	redeem_button.theme_type_variation = &"PrimaryButton"
	redeem_button.pressed.connect(_redemption)
	body.add_child(identity)
	identity.theme_type_variation = &"H2"
	identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(tabs)
	tabs.add_theme_constant_override("separation", 10)
	body.add_child(redeem_row)
	code.placeholder_text = "Enter a code"
	code.max_length = 128
	code.secret = true
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.text_submitted.connect(_submit)
	redeem_row.add_child(code)
	redeem_row.add_child(submit)
	submit.text = "Redeem"
	submit.theme_type_variation = &"PrimaryButton"
	submit.pressed.connect(func(): _submit(code.text))
	redeem_row.hide()
	body.add_child(coming_soon)
	coming_soon.text = "Coming Soon"
	coming_soon.theme_type_variation = &"H1"
	coming_soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coming_soon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coming_soon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(content)
	content.add_theme_constant_override("separation", 24)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 12)
	scroll.add_child(cards)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 1.55
	content.add_child(detail)
	detail.add_child(preview)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(rarity)
	detail.add_child(item_title)
	item_title.theme_type_variation = &"H2"
	item_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(description)
	description.theme_type_variation = &"MutedLabel"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(action)
	action.theme_type_variation = &"PrimaryButton"
	action.pressed.connect(_equip)
	body.add_child(status)
	status.custom_minimum_size.y = 30
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _queue_layout():
	if not layout_queued:
		layout_queued = true
		_apply_queued_layout.call_deferred()


func _apply_queued_layout():
	layout_queued = false
	if visible:
		_layout()


func _clear(container: Container):
	for control in container.get_children():
		container.remove_child(control)
		control.queue_free()


func open(page: String):
	generation += 1
	var visit := generation
	screen = page
	title.text = page
	var shop := screen == "Shop"
	identity.visible = screen == "Profile"
	_profile()
	redeem_button.visible = shop
	_clear(tabs)
	tabs.visible = not identity.visible
	var choices := CATEGORIES.keys()
	if shop:
		choices.push_front("Featured")
	for tab in choices:
		var button := Button.new()
		button.name = tab
		button.text = tab
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		button.pressed.connect(_browse.bind(tab))
	_browse(choices[0])
	present_card(dismiss)
	_queue_layout()
	if inventory and inventory.user_id.is_empty():
		status.text = "Connecting to your account…"
		var result: Dictionary = await inventory.ensure_connected()
		if visit != generation:
			return
		if not result.get("ok", false):
			status.text = str(result.get("error", "Inventory unavailable. Try again."))
		else:
			_refresh()


func _profile():
	if not identity.visible:
		return
	var total := preload("res://game_levels.gd").LEVELS.size()
	identity.text = "%s    ·    Campaign  %d / %d" % [player.text,menu.completed_levels.size(),total]
	if inventory and not inventory.user_id.is_empty():
		identity.text += "\nPlayer ID    " + inventory.user_id



func _browse(tab: String):
	active_tab = tab
	status.remove_theme_color_override("font_color")
	status.text = ""
	code.clear()
	redeem_row.hide()
	content.visible = screen != "Shop"
	coming_soon.visible = screen == "Shop"
	for button in tabs.get_children():
		button.theme_type_variation = &"PrimaryButton" if button.name == tab else &"QuietButton"
	_clear(cards)
	selected = ""
	category = ""
	if coming_soon.visible:
		preview.clear()
		return
	for group in CATALOG:
		if not identity.visible and CATEGORIES[tab] != group:
			continue
		for id in CATALOG[group]:
			if identity.visible and _current(group) != id:
				continue
			if not _owns(id):
				continue
			var spec: Array = CATALOG[group][id]
			var button := Button.new()
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.custom_minimum_size.y = 88
			button.set_meta("category",group)
			button.set_meta("id",id)
			button.pressed.connect(_select.bind(group,id))
			button.add_theme_color_override("font_color", RARITY[spec[1]])
			cards.add_child(button)
	if cards.get_child_count() == 0:
		content.hide()
		status.text = "No items available for this account."
		preview.clear()
		return
	var first = cards.get_child(0)
	for card in cards.get_children():
		if card.get_meta("id") == _current(card.get_meta("category")):
			first = card
			break
	_select(first.get_meta("category"), first.get_meta("id"))


func _owns(id: String) -> bool:
	return inventory != null and id in inventory.owned


func _current(group: String) -> String:
	if inventory:
		var id: String = inventory.get_equipped(group)
		if id in CATALOG[group] and _owns(id):
			return id
	return "orange" if group == "avatar" else "default"


func _select(group: String, id: String):
	category = group
	selected = id
	var spec: Array = CATALOG[group][id]
	item_title.text = spec[0]
	description.text = spec[2]
	rarity.text = spec[1].to_upper() + ("    /    OWNED" if _owns(id) else "    /    INCLUDED")
	rarity.add_theme_color_override("font_color", RARITY[spec[1]])
	for button in cards.get_children():
		var kind: String = button.get_meta("category")
		var value: String = button.get_meta("id")
		var active := value == id and kind == group
		var entry: Array = CATALOG[kind][value]
		button.text = entry[0] + "\n" + entry[1] + ("    ·    Equipped" if value == _current(kind) else "")
		button.add_theme_stylebox_override("normal",Style._box(Style.INK_RAISED if active else Style.INK_DEEP,
			RARITY[entry[1]] if active else Color("34474a"), 2, 12, 20, 14))
	action.text = "Equipped" if _current(group) == id else "Equip"
	action.disabled = pending or not _owns(id) or action.text == "Equipped"
	if not pending and _current(group) != id and (not inventory or inventory.user_id.is_empty()):
		action.text = "Connect to equip"
		action.disabled = true
	preview.display(group, id, _current("theme"), _current("blocks"))


func _refresh():
	if visible and not pending and screen != "Shop":
		_profile()
		_browse(active_tab)


func _redemption():
	status.remove_theme_color_override("font_color")
	redeem_row.show()
	status.text = "Use your code to unlock a reward for this account."
	code.grab_focus()


func _wait(waiting: bool):
	pending = waiting
	submit.disabled = waiting
	code.editable = not waiting
	action.disabled = waiting
	redeem_button.disabled = waiting
	for row in [tabs, cards]:
		for button in row.get_children():
			button.disabled = waiting


func _submit(value: String):
	if pending:
		return
	if not inventory:
		status.text = "Inventory unavailable."
		return
	if value.strip_edges().is_empty():
		status.text = "Enter a code."
		return
	var request := generation
	_wait(true)
	status.text = "Connecting to your account…"
	var result: Dictionary = await inventory.ensure_connected()
	if request != generation:
		return
	if not result.get("ok", false) or inventory.user_id.is_empty():
		_wait(false)
		status.text = str(result.get("error", "Inventory unavailable. Try again."))
		code.clear()
		code.grab_focus()
		return
	status.text = "Checking code…"
	result = await inventory.redeem(value.strip_edges())
	if request != generation:
		return
	_wait(false)
	code.clear()
	if not result.get("ok",false):
		status.text = str(result.get("error","Could not redeem this code."))
		code.grab_focus()
		return
	redeem_row.hide()
	redeem_button.grab_focus()
	status.text = "Redeemed. View your rewards in the Locker."


func _equip():
	status.remove_theme_color_override("font_color")
	if pending or not _owns(selected):
		return
	var request := generation
	_wait(true)
	status.text = "Saving…"
	var result: Dictionary = await inventory.equip(category, selected)
	if request != generation:
		return
	_wait(false)
	if not _owns(selected):
		_refresh()
		status.text = "Your inventory changed."
		return
	_select(category,selected)
	status.text = "Equipped  ·  " + item_title.text if result.get("ok",false) else str(result.get("error","Unable to equip."))


func _input(event: InputEvent):
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close():
	generation += 1
	_wait(false)
	code.clear()
	preview.clear()
	super()
