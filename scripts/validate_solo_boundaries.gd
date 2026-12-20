extends SceneTree

const Solo = preload("res://scripts/solo_infinite.gd")


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	assert(is_equal_approx(Solo.gap(0), 1.8))
	assert(is_equal_approx(Solo.gap(250), 3.25))
	var recent := []
	for count in 301:
		assert(Solo.gap(count) <= 3.25)
		if count > 0:
			assert(Solo.gap(count) >= Solo.gap(count - 1))
		var shape := Solo.pick(count, 0.479, recent, rng)
		assert(shape in ["Rectangular slab", "Hexagonal slab", "Octagonal slab"])
		assert(recent.is_empty() or shape != recent.back())
		recent.push_back(shape)
		if recent.size() > 18:
			recent.pop_front()
	print("Solo boundaries passed")
	quit()
