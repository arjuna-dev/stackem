class_name StackEmLevels
extends RefCounted

const DEV_MODE = true
const ORDERABLE_PIECES = preload("res://utils/available_objects.gd").OBJECTS

# Each rectangle gives the centre in X and Z followed by width and depth.
const LEGACY_LEVELS = [
	{"id":"first_contact", "name":"First Contact", "target_cm":300,
	 "zones":[Vector4(0,0,6,6)], "pieces":["native:Cube","native:Rectangular slab","native:Cylinder","native:Octagonal prism"]},
	{"id":"skyline_shuffle", "name":"Twin Foundations", "target_cm":600,
	 "zones":[Vector4(-3,0,4,4),Vector4(3,0,4,4)], "pieces":["native:Cube","native:Cube","native:Beam","native:Brick","native:Hexagonal prism","native:Rectangular slab"]},
	{"id":"gravity_gambit", "name":"Narrow Landing", "target_cm":750,
	 "zones":[Vector4(0,0,3.4,5)], "pieces":["native:Brick","native:Octagonal prism","native:Beam","native:Cube","native:Pentagonal prism","native:Rectangular slab","native:Cylinder","native:Triangular prism"]},
	{"id":"stratosphere_run", "name":"High Rise", "target_cm":1000,
	 "zones":[Vector4(0,0,4,4)], "pieces":ORDERABLE_PIECES},
	{"id":"geometry_unbound", "name":"Star Crossing", "target_cm":1100,
	 "zones":[Vector4(-2,0,3.2,4),Vector4(2,0,3.2,4)], "pieces":["native:Cube","native:Rectangular slab","native:star prism","native:Beam","native:Cylinder","native:Brick","native:Hexagonal prism","native:arch","native:Octagonal prism","native:Triangular prism"]},
]


const CLASSIC = "Classic Stacking"
const RANGE = "Height Range"
const CATCH = "Ball Catch"
const DROP = "Precision Drop"
const LEVELS = [
	{"id":"classic_contact", "name":"First Contact", "type":CLASSIC, "difficulty":"Easy",
	 "zones":[Vector4(0,0,7,7)], "pieces":["Cube","Rectangular slab","Hexagonal slab","Octagonal slab","Rectangular slab"]},
	{"id":"classic_balance", "name":"Unbalanced", "type":CLASSIC, "difficulty":"Medium",
	 "zones":[Vector4(0,0,4,4)], "gap":2.2, "clearance":0.35,
	 "pieces":["Cube","Rectangular slab","Octagonal slab","Hexagonal slab","Cylinder","Rectangular slab","Beam","cross prism"]},
	{"id":"classic_narrow", "name":"Narrow Foundation", "type":CLASSIC, "difficulty":"Super Hard",
	 "zones":[Vector4(0,0,1.8,2.2)], "gap":3.2, "clearance":0.8, "offset":Vector2(1.5,-1),
	 "pieces":["Cube","Rectangular slab","Hexagonal slab","Octagonal slab","Cylinder","Hexagonal slab","Rectangular slab","Beam","Beam","Octagonal slab","cross prism","star prism"]},
	{"id":"range_limits", "name":"Within Limits", "type":RANGE, "difficulty":"Easy",
	 "zones":[Vector4(0,0,6,6)], "min_cm":230, "max_cm":400,
	 "pieces":["Rectangular slab","Octagonal slab","Hexagonal slab","Beam","Beam"]},
	{"id":"range_branch", "name":"Branching Out", "type":RANGE, "difficulty":"Medium",
	 "zones":[Vector4(0,0,4,4)], "min_cm":275, "max_cm":335, "offset":Vector2(1,1),
	 "pieces":["Rectangular slab","Beam","Beam","Rectangular slab","Beam","Beam","Hexagonal slab"]},
	{"id":"range_fit", "name":"Perfect Fit", "type":RANGE, "difficulty":"Super Hard",
	 "zones":[Vector4(0,0,2.4,2.4)], "min_cm":420, "max_cm":434, "clearance":0.4, "offset":Vector2(-1,1),
	 "pieces":["Rectangular slab","Beam","Beam","Hexagonal slab","Rectangular slab","Beam","Beam","Octagonal slab","Beam","Beam"]},
	{"id":"catch_soft", "name":"Soft Landing", "type":CATCH, "difficulty":"Easy",
	 "zones":[Vector4(0,0,9,9)], "balls":[{"at":Vector3(0,5,0),"radius":0.52,"mass":35,"bounce":0.25}],
	 "pieces":["Rectangular slab","Beam","Beam","Brick","Brick"]},
	{"id":"catch_heavy", "name":"Heavy Impact", "type":CATCH, "difficulty":"Medium",
	 "zones":[Vector4(0,0,8,8)], "balls":[{"at":Vector3(0.5,8,0),"radius":0.6,"mass":320,"bounce":0.45}],
	 "pieces":["Rectangular slab","Beam","Beam","Brick","Brick","Beam","Beam"]},
	{"id":"catch_bounce", "name":"Bounce Trap", "type":CATCH, "difficulty":"Super Hard",
	 "zones":[Vector4(0,0,6.8,6.8)], "balls":[{"at":Vector3(-0.35,11,0.25),"radius":0.48,"mass":550,"bounce":0.65}],
	 "pieces":["Rectangular slab","Beam","Beam","Brick","Brick","Beam","Beam","Hexagonal slab","Octagonal slab"]},
	{"id":"drop_square", "name":"Through the Gap", "type":DROP, "difficulty":"Easy",
	 "pieces":["Cube"], "gap":9.0, "offset":Vector2(2,-1), "opening":"square", "half_width":1.8},
	{"id":"drop_star", "name":"Star Alignment", "type":DROP, "difficulty":"Medium",
	 "pieces":["star prism"], "gap":13.0, "offset":Vector2(-2,1), "opening":"star", "points":5, "scale":1.32,
	 "angles":Vector3(60,0,0)},
	{"id":"drop_wind", "name":"Crosswind", "type":DROP, "difficulty":"Super Hard",
	 "pieces":["hexagrammic prism"], "gap":16.0, "offset":Vector2(2,1), "opening":"star", "points":6, "scale":1.18,
	 "angles":Vector3(60,0,0), "wind":Vector3(0.8,0,0)},
]

const OBJECTIVES = {
	CLASSIC:"Stack every piece. Only the first may touch the pad.",
	RANGE:"Use every piece. Only the first may touch the pad.",
	CATCH:"Build on the pad with all pieces. Catch the ball.",
	DROP:"Pass through the opening. Avoid the top rim. No lowering.",
}


static func level(index: int) -> Dictionary:
	var data = LEVELS[clampi(index, 0, LEVELS.size() - 1)].duplicate(true)
	for i in data.pieces.size():
		data.pieces[i] = "native:" + data.pieces[i]
	var precision = data.type == DROP
	var focus_y = data.get("gap", 1.6) * 0.5 if precision else 2.0
	data.merge({
		"objective":OBJECTIVES[data.type], "selectable":not precision, "zones":[],
		"roots":data.pieces.size() if data.type == CATCH else 1,
		"seconds":1.0 if data.type == CATCH else (3.0 if precision else 0.5),
		"piece_friction":0.75, "pad_friction":0.90, "min_cm":0, "max_cm":999999,
		"gap":1.6, "offset":Vector2(0.5,0), "angles":Vector3.ZERO, "clearance":0.2,
		"horizontal":true, "rotation":true, "raise":true, "lower":not precision,
		"pitch":-62 if precision else -52, "zoom":26 if precision else 31,
		"focus":Vector3(0,focus_y,0),
		"wind":Vector3.ZERO, "boundary":30.0, "balls":[]
	})
	return data


static func unlocked(index: int, cleared: Dictionary, dev := DEV_MODE) -> bool:
	if dev:
		return true
	for previous in index:
		if not cleared.has(LEVELS[previous].id):
			return false
	return true
