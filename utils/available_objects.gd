const NativeCatalog = preload("res://native_piece_catalog.gd")

const ANIMAL_OBJECTS = [
	"Bear.glb",
	"Bunny.glb",
	"Cat.glb",
	"Cow.glb",
	"Dog.glb",
	"Fox.glb",
	"Giraffe.glb",
	"Horse.glb",
	"Lion.glb",
	"Wolf.glb",
]

static var OBJECTS = _build_objects()


static func _build_objects() -> Array:
	var objects = ANIMAL_OBJECTS.duplicate()
	for piece in NativeCatalog.PIECES:
		objects.append("native:%s" % piece.name)
	return objects

const LOW_RES_OBJECTS = [
	"Bear-low.glb",
	"Bunny-low.glb",
	"Cat-low.glb",
	"Cow-low.glb",
	"Dog-low.glb",
	"Fox-low.glb",
	"Giraffe-low.glb",
	"Horse-low.glb",
	"Lion-low.glb",
	"Wolf-low.glb",
]

# Scene-based variants with authored collision are still available in the bucket.
# These are useful as reference assets while the GLB pipeline is being automated.
# const OBJECTS = [
# 	"Horse.tscn",
# 	"bear.tscn",
# ]
