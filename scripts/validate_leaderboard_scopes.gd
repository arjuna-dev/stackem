extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var panel = load("res://frontend/leaderboard/leaderboard_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame

	_assert(panel.SCOPES.size() == 2, "Leaderboard scope list should include campaign and 2.5D")
	_assert(panel.SCOPES[0].id == "campaign_global_v1", "Campaign leaderboard scope changed")
	_assert(panel.SCOPES[1].id == "local_25d_stack", "2.5D leaderboard scope missing")
	_assert(panel.scope_select.item_count == panel.SCOPES.size(), "Scope dropdown was not populated")

	var client = panel.get_node("NakamaLeaderboards")
	_assert(client.default_scope == "campaign_global_v1", "Default leaderboard scope must remain campaign")
	var error = client.list_leaderboard("local_25d_stack")
	_assert(error == ERR_UNAVAILABLE, "2.5D leaderboard should be future-wired, not silently queried")

	print("[leaderboard scopes validate] campaign and 2.5D scope wiring passed")
	panel.queue_free()
	await process_frame
	quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
