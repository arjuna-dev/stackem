class_name StackEmLevels
extends RefCounted

const DEV_MODE = true
const ORDERABLE_PIECES = preload("res://utils/available_objects.gd").OBJECTS

# Each rectangle gives the centre in X and Z followed by width and depth.
const LEVELS = [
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


static func level(index: int) -> Dictionary:
	return LEVELS[clampi(index, 0, LEVELS.size() - 1)]
