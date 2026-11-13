class_name StackEmGameModes
extends RefCounted

const FREE_STACK = "free_stack"
const FREE_STACK_25D = "free_stack_25d"
const CAMPAIGN = "campaign"
const NATIVE_SANDBOX = "native_sandbox"
const ONLINE = "online"

const LOCAL_MODES = [
	{
		"id": FREE_STACK,
		"name": "Local Free Stack",
		"leaderboard_scope": "local_free_stack",
		"uses_backend": false,
	},
	{
		"id": FREE_STACK_25D,
		"name": "2.5D Stack",
		"leaderboard_scope": "local_25d_stack",
		"uses_backend": false,
	},
	{
		"id": CAMPAIGN,
		"name": "Solo Campaign",
		"leaderboard_scope": "campaign_global_v1",
		"uses_backend": true,
	},
	{
		"id": NATIVE_SANDBOX,
		"name": "Geometry Unbound",
		"leaderboard_scope": "native_sandbox",
		"uses_backend": false,
	},
]

const ONLINE_MODES = [
	{"id": "same_pieces", "name": "Same Pieces", "description": "One queue · take turns"},
	{"id": "campaign_turns", "name": "Campaign Turns", "description": "Shared target · async ready"},
	{"id": "same_pieces_teams", "name": "Team Stack", "description": "Alternating team turns"},
	{"id": "choose_pieces", "name": "Draft & Stack", "description": "Build your inventory first"},
	{"id": "live_height", "name": "Height Race", "description": "Real-time sprint upward"},
	{"id": "live_all_pieces", "name": "Piece Race", "description": "Place the full set first"},
	{"id": "piece_bringer", "name": "Bring Your Pieces", "description": "Custom loadouts collide"},
]


static func online_mode_ids() -> Array[String]:
	var ids: Array[String] = []
	for mode in ONLINE_MODES:
		ids.append(mode.id)
	return ids


static func online_mode_name(index: int) -> String:
	return str(ONLINE_MODES[clampi(index, 0, ONLINE_MODES.size() - 1)].name)


static func online_mode_id(index: int) -> String:
	return str(ONLINE_MODES[clampi(index, 0, ONLINE_MODES.size() - 1)].id)


static func is_25d_mode(mode_id: String) -> bool:
	return mode_id == FREE_STACK_25D


static func local_mode(mode_id: String) -> Dictionary:
	for mode in LOCAL_MODES:
		if mode.id == mode_id:
			return mode
	return LOCAL_MODES[0]
