extends RefCounted

const Modes = preload("res://game_modes.gd")
var game
var status: Label
var detail: Label
var standings: Label
var timer: Label
var overview: Button
var mode: String
var pid: String


func display_mode(rules_id: String) -> String:
	if mode == "coop" and rules_id == "coop_high_rise":
		return rules_id
	return mode


func setup(board, controller) -> void:
	game = board
	mode = controller.mode
	pid = controller.pid
	var layer = game.get_node("GameHUD")
	var title := VBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	var info = Modes.ONLINE_MODES[Modes.online_mode_ids().find(display_mode(game.shared_mode_id))]
	game.objective_line(title, info.name.to_upper(), 30)
	status = game.objective_line(title, info.description, 20)
	timer = game.objective_line(title, "", 28)
	timer.visible = mode != "coop"
	game.controls_label.position.y = 20
	game.setup_control_guides(layer,title,true)
	game.setup_piece_hud()
	game.piece_name_label.hide()
	layer.get_node("InfiniteCount").hide()
	layer.get_node("PhysicsPanel").hide()
	layer.get_node("ExitButton").text = "MENU"
	layer.get_node("Elite").offset_top = 320
	layer.get_node("Elite").offset_bottom = 368
	game.corner(game.stats_label,31,-83,true)
	detail = game.objective_line_at_corner("",20,-118,true)
	standings = game.objective_line_at_corner("",18,-244,true)
	var modifier = layer.get_node("PrecisionMode")
	game.corner(modifier,18,-284,true)
	var corner_labels: Array[Label] = [game.stats_label,detail,standings,modifier]
	game._reserve_web_badge_space(corner_labels)
	if game.competitive:
		overview = layer.get_node("RestartButton")
		overview.show()
		overview.text = "ARENA"
		for c in overview.pressed.get_connections():
			overview.pressed.disconnect(c.callable)
		overview.pressed.connect(func():
			game.terrain.view.toggle()
			overview.text = "MY TOWER" if game.terrain.view.overview else "ARENA"
		)
	else:
		layer.get_node("ExitButton").offset_left = -60
		layer.get_node("ExitButton").offset_right = 60


func _lives(count: int) -> String:
	return "1 life" if count == 1 else "%d lives" % count


func _pieces(count: int) -> String:
	return "1 piece" if count == 1 else "%d pieces" % count


func refresh(data: Dictionary, me: Dictionary) -> void:
	var title = Modes.online_mode_name(Modes.online_mode_ids().find(display_mode(game.shared_mode_id)))
	if game.competitive:
		game.debug_score(title,int(me.count),int(me.height))
	else:
		game.debug_score(title,int(data.settled_count),int(data.best))
	var active := ""
	var remaining := 0
	var labels := PackedStringArray()
	var rank := 1
	var sprint := mode == "pieces"
	var seconds := int(data.seconds)
	var warning: bool = mode == "survival" and seconds <= 5 and not data.get("pending",false)
	timer.text = "%d:%02d" % [floori(seconds/60.0),seconds%60]
	var normal := preload("res://scripts/cosmic_hud.gd").CYAN if game.cosmic_platform else Color(1,0.86,0.55)
	timer.add_theme_color_override("font_color", Color("ff766c") if warning else normal)
	for player in data.players:
		if player.id == data.turn:
			active = player.name
		if player.lives > 0:
			remaining += 1
		if not player.lives:
			labels.append(player.name + (" · LEFT" if player.get("left",false) else " · OUT"))
		elif game.competitive:
			var value = player.peak if sprint else player.height
			var own = me.peak if sprint else me.height
			var count = player.best_count if sprint else player.count
			if value > own or (value == own and count > (me.best_count if sprint else me.count)):
				rank += 1
			if player.id != pid:
				labels.append("%s   %s%.2f m   ·   %s   ·   %s" % [player.name,"Peak " if sprint else "",value/100.0,_pieces(count),_lives(player.lives)])
	standings.text = "\n".join(labels)
	if game.competitive:
		game.stats_label.text = "HEIGHT  %.2f m" % (me.height/100.0)
		var stacked := "%d / 20 stacked" % me.count if sprint else _pieces(me.count)
		detail.text = "%s   ·   %s   ·   %d fallen   ·   Peak %.2f m" % [stacked,_lives(me.lives),me.fallen,me.peak/100.0]
		var objective := "Stack all 20 first" if sprint else "Finish with the tallest tower"
		status.text = "%s   ·   Rank %d / %d" % [objective,rank,data.players.size()]
		if me.fallen > 0:
			status.text += "   ·   Recover fallen pieces"
		if me.lives == 0:
			status.text = "Eliminated · Waiting for results"
	else:
		var turn = "YOUR TURN" if data.turn == pid else active + "’s turn"
		status.text = ("Build together" if mode == "coop" else "Keep the tower standing") + "   ·   " + turn
		if mode == "survival" and me.lives == 0:
			status.text = "Eliminated   ·   " + turn
		if data.get("pending",false):
			timer.text = "Settling…"
		elif warning:
			timer.text = "Auto-drop in " + timer.text
		game.stats_label.text = "HEIGHT  %.2f m" % (data.best/100.0)
		detail.text = _pieces(data.settled_count)
		if mode == "survival":
			detail.text += "   ·   %d remaining" % remaining
