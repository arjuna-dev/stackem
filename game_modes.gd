class_name StackEmGameModes
extends RefCounted

const INFINITE = "infinite"
const FREE_STACK = "free_stack"
const FREE_STACK_25D = "free_stack_25d"
const CAMPAIGN = "campaign"
const NATIVE_SANDBOX = "native_sandbox"
const ONLINE = "online"

const LOCAL_MODES = [
	{"id": INFINITE, "name": "Infinite", "leaderboard_scope": "infinite", "uses_backend": true},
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
	{"id":"coop","name":"Infinite together","description":"1 to 4 players. Take turns building one tower. A collapse ends the run."},
	{"id":"pieces","name":"Most pieces","description":"2 to 4 players. Stack all 20 first or lead by count in 2 minutes. Three lives."},
	{"id":"height","name":"Highest tower","description":"2 to 4 players. Your tallest stack in 2 minutes wins. Three lives."},
	{"id":"survival","name":"Last standing","description":"2 to 4 players. Take turns. Lose a life if the tower falls on your turn. Three lives."},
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
