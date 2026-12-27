extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var inventory = root.get_node("Cosmetics")
	var original: String = inventory.equipped.theme
	for cosmic in [true, false]:
		inventory.equipped.theme = "cosmic_obsidian" if cosmic else "default"
		var game = load("res://main.tscn").instantiate()
		root.add_child(game)
		var hud = game.get_node("GameHUD")
		var best = game.objective_line_at_corner("BEST", 20, -120, true)
		var column := VBoxContainer.new()
		hud.add_child(column)
		var timer = game.objective_line(column, "0:30", 28)
		for control in [game.stats_label, game.piece_name_label, game.drop_hud_button,
				game.undo_button, game.controls_label, best, timer, hud.get_node("ResultPanel/Content/Title")]:
			if (control.get_theme_color("font_color") == Color("00e5ff")) != cosmic:
				push_error("Wrong HUD text color on %s" % control.get_path())
				quit(1)
				return
		if cosmic:
			var frame = game.drop_hud_button.get_theme_stylebox("normal")
			if frame.border_color != Color("a855f7") or frame.bg_color.a >= 1.0:
				push_error("Missing Cosmic HUD frame")
				quit(1)
				return
		game.queue_free()
		await process_frame
	inventory.equipped.theme = original
	print("[cosmic HUD validate] board, objectives, controls and restoration passed")
	quit()
