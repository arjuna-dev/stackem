extends RefCounted

# Online matches exchange indices. Keep this order identical across clients.
const OBJECTS = [
	"native:Cube",
	"native:Rectangular slab",
	"native:Octagonal prism",
	"native:Cylinder",
	"native:Hexagonal prism",
	"native:Decagonal prism",
	"native:Pentagonal prism",
	"native:Triangular prism",
	"native:Beam",
	"native:Brick",
]


static func mixed_sequence(first_piece := "") -> Array:
	var order = []
	if first_piece.is_empty():
		order.append_array(OBJECTS.slice(0, 2))
	else:
		order.append("native:" + first_piece)
	var rest = []
	for item in preload("res://native_piece_catalog.gd").PIECES:
		var id = "native:" + item.name
		if id not in order:
			rest.append(id)
	rest.shuffle()
	order.append_array(rest)
	return order
