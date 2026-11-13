class_name StackEmLevels
extends RefCounted

# Development-only switch. Keep this out of frontend state and disable for release builds.
const DEV_MODE = true

const ORDERABLE_PIECES = [
	"native:Cube",
	"native:Sphere",
	"native:Hemisphere",
	"native:Quarter sphere",
	"native:Triangular prism",
	"native:Hexagonal prism",
	"native:Square pyramid",
	"native:Torus",
	"native:Dumbbell",
	"native:Arch",
]

const LEVELS = [
	{
		"id": "first_contact",
		"name": "First Contact",
		"target_cm": 300,
		"pieces": ORDERABLE_PIECES,
		"selectable_order": false,
	},
	{
		"id": "skyline_shuffle",
		"name": "Skyline Shuffle",
		"target_cm": 600,
		"pieces": ORDERABLE_PIECES,
		"selectable_order": true,
	},
	{
		"id": "gravity_gambit",
		"name": "Gravity Gambit",
		"target_cm": 1000,
		"pieces": [
			"native:Rhombic dodecahedron", "native:Egg", "native:T piece",
			"native:Octagonal antiprism", "native:Quarter sphere",
			"native:Truncated cube", "native:Helix", "native:Bridge",
			"native:Teardrop", "native:Star prism",
		],
		"selectable_order": true,
	},
	{
		"id": "stratosphere_run",
		"name": "Stratosphere Run",
		"target_cm": 2000,
		"pieces": [
			"native:Great dodecahedron", "native:Barbell",
			"native:Gyroelongated square bipyramid", "native:Spiral column",
			"native:Cuboctahedron", "native:Horseshoe", "native:Prolate spheroid",
			"native:Truncated icosahedron", "native:Jack", "native:Wave block",
		],
		"selectable_order": true,
	},
	{
		"id": "geometry_unbound",
		"name": "Geometry Unbound",
		"target_cm": 0,
		"pieces": [],
		"all_native_pieces": true,
		"selectable_order": false,
	},
]


static func level(index: int) -> Dictionary:
	return LEVELS[clampi(index, 0, LEVELS.size() - 1)]
