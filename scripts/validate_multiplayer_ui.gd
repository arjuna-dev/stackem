extends SceneTree

const ControllerScript = preload(
	"res://frontend/multiplayer/same_pieces_controller.gd"
)
const HudScene = preload("res://frontend/multiplayer/match_hud.tscn")


func _initialize() -> void:
	var controller = ControllerScript.new()
	var hud = HudScene.instantiate()
	root.add_child(controller)
	root.add_child(hud)
	await process_frame
	hud.show_piece_choices(
		[{"draft_id": 1, "asset_index": 2, "display_name": "Cat"}],
		"Choose from the shared pool"
	)
	if hud.choices.get_child_count() != 1:
		push_error("Choose-pieces HUD did not create a draft control")
		quit(1)
		return
	hud.show_loadout_choices(
		[
			{"draft_id": 0, "asset_index": 0, "display_name": "Bear"},
			{"draft_id": 1, "asset_index": 1, "display_name": "Bunny"},
		],
		["Cat"],
		2
	)
	if hud.choices.get_child_count() != 2 or "Loadout 1/2" not in hud.choice_title.text:
		push_error("Piece-bringer HUD did not render ordered loadout state")
		quit(1)
		return
	print("[multiplayer UI validate] draft and loadout controls passed")
	controller.queue_free()
	hud.queue_free()
	await process_frame
	quit(0)
