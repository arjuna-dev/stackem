extends RefCounted

# A count is the number already settled, so 250 is the start of piece 251.
const COUNTS := [0, 10, 25, 50, 100, 250]
const PROGRESS := [0.0, 0.14, 0.31, 0.5, 0.72, 1.0]
const MOUSE_ORBIT_SCALE := 0.6
const TRACKPAD_ORBIT_GAIN := 2.4
const TRACKPAD_PAN_GAIN := 2.4
const START_GAP := 1.8
const MAX_GAP := 3.25
const MAX_SPAWN_OFFSET := 3.25
const FRICTION := 0.45
const TIERS = preload("res://infinite_pieces.json")
const EXTRA := ["Triangular antiprism", "heptagonal antiprism", "truncated pentagonal pyramid",
	"truncated octagonal pyramid", "truncated icosahedron"]


static func progress(count: int) -> float:
	for i in range(1, COUNTS.size()):
		if count < COUNTS[i]:
			return lerpf(PROGRESS[i-1], PROGRESS[i], inverse_lerp(COUNTS[i-1], COUNTS[i], count))
	return 1.0


static func gap(count: int) -> float:
	return lerpf(START_GAP, MAX_GAP, progress(count))


static func pick(count: int, support: float, recent: Array, rng: RandomNumberGenerator) -> String:
	var candidates := []
	var weights := PackedFloat32Array()
	var difficulty := progress(count)
	for i in TIERS.data.size() + 1:
		var extra := i == TIERS.data.size()
		if support < (0.72 if extra else TIERS.data[i].support):
			continue
		var pool = EXTRA if extra else TIERS.data[i].pieces
		# Narrow surfaces retain all three recovery slabs. On wider surfaces
		# gradually trade the opening pool for smaller or irregular faces.
		var weight := lerpf(1.0, 0.15, difficulty)
		if i >= 3:
			weight = lerpf(0.76, 1.0, difficulty) if i < 5 else lerpf(0.12, 1.45, difficulty)
		for shape in pool:
			if not recent.is_empty() and shape == recent.back():
				continue
			candidates.append(shape)
			weights.append(weight * (0.18 if shape in recent else 1.0))
	return candidates[rng.rand_weighted(weights)]


static func orientation(piece, rng: RandomNumberGenerator) -> Basis:
	var primary := rng.randf_range(30, 57)
	var secondary := rng.randf_range(12, 36) if rng.randf() < 0.62 else 0.0
	var swap := rng.randf() < 0.5
	var x := (secondary if swap else primary) * (-1 if rng.randf() < 0.5 else 1)
	var z := (primary if swap else secondary) * (-1 if rng.randf() < 0.5 else 1)
	var face := preload("res://scripts/infinite_faces.gd").preferred_axis(piece)
	return Basis(Vector3.RIGHT, deg_to_rad(x)) * Basis(Vector3.BACK, deg_to_rad(z)) * Basis(Quaternion(face, Vector3.UP))


static func offset(rng: RandomNumberGenerator) -> Vector3:
	var angle := rng.randf_range(0, TAU)
	return Vector3(cos(angle),0,sin(angle)) * rng.randf_range(0,MAX_SPAWN_OFFSET)
