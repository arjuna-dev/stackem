class_name StackEmGameModes
extends RefCounted

const RULES = preload("res://mode_rules.json")


static func supports_power(id: String, power: String) -> bool:
	return power in RULES.data.modes.get(id, {}).get("powers", [])


static func optional_retirement(id: String) -> bool:
	return RULES.data.modes.get(id, {}).get("optional_retirement", false)


static func duration_seconds(id: String) -> int:
	return int(RULES.data.modes[id].seconds)


# Missing tags identify existing rules2 data only. Never interpret them
# as new competitive rules when routing a saved run or a challenge.
static func legacy_rules(variant: int) -> Dictionary:
	return {"mode_id":"infinite_rules2_v%d" % variant, "rules_version":2}


static func run_rules(variant: int) -> Dictionary:
	if variant == 0:
		return legacy_rules(variant)
	return {"mode_id":"high_rise" if variant == 1 else "stack_forge", "rules_version":RULES.data.rules_version}


static func board_scope(id: String) -> String:
	return "%s_rules%d" % [id, RULES.data.rules_version]


static func compatible_rules(data: Dictionary) -> bool:
	if compatible_legacy(data):
		return true
	var expected := run_rules(int(data.get("variant",0)))
	return data.get("mode_id") == expected.mode_id and data.get("rules_version") == expected.rules_version


static func compatible_legacy(data: Dictionary) -> bool:
	if not data.has("mode_id") and not data.has("rules_version"):
		return true
	var expected := legacy_rules(int(data.get("variant",0)))
	return data.get("mode_id") == expected.mode_id and data.get("rules_version") == expected.rules_version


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
	{"id":"coop","name":"Stack Forge Together","description":"Build together. Reach new heights.","category":"Cooperative · Unlimited stacking"},
	{"id":"pieces","name":"Stack Sprint","description":"20 pieces. 3 minutes. One winner.","category":"Competitive · Speed and precision"},
	{"id":"height","name":"Sky Race","description":"60 seconds to reach the sky.","category":"Competitive · Maximum height"},
	{"id":"survival","name":"Last Standing","description":"One tower. One survivor.","category":"Competitive · Turn-based survival"},
	{"id":"coop_high_rise","name":"High Rise Together","description":"Build together without powers.","category":"Cooperative · Unlimited stacking"},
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
