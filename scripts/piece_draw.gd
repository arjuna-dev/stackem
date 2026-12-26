extends RefCounted

const Parts = preload("res://scripts/architecture_parts.gd")
const Solo = preload("res://scripts/solo_infinite.gd")
const Groups = preload("res://architecture_groups.json")
const FAMILIES := ["Structures","Simple","Complex","Space takers","Plates"]
const TINY := 0
const SMALL := 1
const MEDIUM := 2
const LARGE := 3
const VERY_LARGE := 4
const OPTIONS := {
	"weights":[4.0,1.0,1.0,1.0,4.0],
	"sizes":[[10,0.2,0.35],[25,0.4,0.7],[35,0.8,1.2],[20,1.3,1.8],[10,2.0,3.0]],
	"angles":[[35,0,0],[30,1,8],[20,8,18],[10,18,30],[5,30,45]],
	"stretch":0.35,"drop":-1.0
}


static func shape_name(rng: RandomNumberGenerator, settings: Dictionary, first: bool) -> String:
	var weights := PackedFloat32Array()
	for i in FAMILIES.size():
		weights.append(0 if first and i==3 else settings.weights[i]*Groups.data[FAMILIES[i]].size())
	var group: Array = Groups.data[FAMILIES[rng.rand_weighted(weights)]]
	return group[rng.randi_range(0,group.size()-1)]


# Uniform measure on SO(3) via a uniform unit quaternion.
static func orientation(rng: RandomNumberGenerator) -> Basis:
	var u := rng.randf()
	var a := rng.randf()*TAU
	var b := rng.randf()*TAU
	return Basis(Quaternion(sqrt(1-u)*sin(a),sqrt(1-u)*cos(a),sqrt(u)*sin(b),sqrt(u)*cos(b)).normalized())


static func sample_row(rng: RandomNumberGenerator, rows: Array, start: int, end: int, avoid_very_large := false) -> int:
	var weights := PackedFloat32Array()
	var total := 0.0
	for i in range(start,end):
		var weight: float = rows[i][0]
		if avoid_very_large and i == VERY_LARGE:
			weight = 0.0
		weights.append(weight)
		total += weight
	if avoid_very_large and total <= 0.0:
		return sample_row(rng,rows,start,end,false)
	if total <= 0.0:
		return start
	return start + rng.rand_weighted(weights)


static func sample(rng: RandomNumberGenerator, rows: Array, start: int, end: int, avoid_very_large := false) -> float:
	var row: Array = rows[sample_row(rng,rows,start,end,avoid_very_large)]
	return rng.randf_range(row[1],row[2])


static func band_of(spec: Dictionary, settings: Dictionary = OPTIONS) -> int:
	if spec.has("band"):
		return clampi(int(spec.band),TINY,VERY_LARGE)
	var rows: Array = settings.get("sizes",OPTIONS.sizes)
	var size := float(spec.get("size",1.0))
	for i in rows.size():
		if size >= float(rows[i][1]) and size <= float(rows[i][2]):
			return i
	if size < float(rows[SMALL][2]):
		return SMALL
	if size < float(rows[LARGE][1]):
		return MEDIUM
	if size < float(rows[VERY_LARGE][1]):
		return LARGE
	return VERY_LARGE


static func roll(shape: String, rng: RandomNumberGenerator, settings: Dictionary, first: bool, previous_band := -1) -> Dictionary:
	var small: bool = shape in Groups.data["Space takers"]
	var rows: Array = settings.sizes
	var avoid_very_large: bool = not first and not small and previous_band >= TINY and previous_band <= SMALL
	var band := sample_row(rng,rows,2 if first else 0,2 if small else 5,avoid_very_large)
	var size := rng.randf_range(rows[band][1],rows[band][2])
	if small:
		size = minf(size,0.7)
	elif first:
		size = maxf(0.8,size)
	var scale := Vector3.ONE*size
	if Parts.builder(shape) and shape not in ["Torus","thin ring","horn torus","Helix","dumbbell"]:
		for axis in 3:
			scale[axis] *= rng.randf_range(1-settings.stretch,1+settings.stretch)
		if shape in ["Round platform","Spool"]:
			scale.z = scale.x
	# Preserve a solid thin edge even at the minimum size and stretch.
		if shape == "Shim":
			scale.y = maxf(scale.y,0.25)
	var angle := 0.0
	if shape in Parts.DECKS:
		angle = sample(rng,settings.angles,0,5)
		if rng.randf() < 0.5:
			angle = -angle
	return {"shape":shape,"scale":scale,"size":size,"angle":angle,"basis":orientation(rng),"band":band}


static func draw(rng: RandomNumberGenerator, settings: Dictionary, first: bool, previous_band := -1) -> Dictionary:
	return roll(shape_name(rng,settings,first),rng,settings,first,previous_band)


static func shared(asset: String, match_seed: int, index: int, settings: Dictionary, previous_band := -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed + index*104729
	return roll(asset.trim_prefix("native:"),rng,settings,index==0,previous_band)


# Columns are explicit so Lua and browser clients need no Godot Variant decoder.
static func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func to_wire(spec: Dictionary, id: int, offset: Vector3) -> Dictionary:
	var b: Basis = spec.basis
	return {"id":id, "shape":spec.shape, "size":spec.size, "band":spec.band,
		"scale":_xyz(spec.scale), "angle":spec.angle, "offset":_xyz(offset),
		"basis":[_xyz(b.x), _xyz(b.y), _xyz(b.z)]}


static func _triple(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(func(n):
		return (n is float or n is int) and is_finite(n) and absf(n) < 10000)


static func from_wire(packet: Variant, expected_id: int) -> Dictionary:
	if not packet is Dictionary or expected_id < 1 or packet.get("id") != expected_id:
		return {}
	if not _triple(packet.get("scale")) or not _triple(packet.get("offset")):
		return {}
	if not packet.get("basis") is Array or packet.basis.size() != 3 or not packet.basis.all(_triple):
		return {}
	if not _triple([packet.get("size"), packet.get("angle"), packet.get("band")]):
		return {}
	if packet.size <= 0 or packet.size > 10 or absf(packet.angle) > 360 or packet.band != floorf(packet.band) or packet.band < TINY or packet.band > VERY_LARGE:
		return {}
	if not packet.scale.all(func(n): return n > 0 and n <= 10):
		return {}
	var shape = packet.get("shape")
	if not shape is String or (shape not in Solo.EXTRA and not Groups.data.values().any(func(group): return shape in group)):
		return {}
	var axes := []
	for row in packet.basis:
		axes.append(Vector3(row[0], row[1], row[2]))
	var rotation := Basis(axes[0], axes[1], axes[2])
	if rotation.determinant() < 0 or not rotation.is_equal_approx(rotation.orthonormalized()):
		return {}
	var scale: Array = packet.scale
	var offset: Array = packet.offset
	if offset[1] != 0 or Vector2(offset[0], offset[2]).length() > 3.25001:
		return {}
	return {"id":expected_id, "shape":shape, "size":float(packet.size), "angle":float(packet.angle),
		"band":int(packet.band), "scale":Vector3(scale[0],scale[1],scale[2]), "basis":rotation,
		"offset":Vector3(offset[0],offset[1],offset[2])}
