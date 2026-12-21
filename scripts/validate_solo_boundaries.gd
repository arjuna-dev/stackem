extends SceneTree

const Solo = preload("res://scripts/solo_infinite.gd")


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	assert(is_equal_approx(Solo.gap(0), 1.8))
	assert(is_equal_approx(Solo.gap(250), 3.25))
	const Draw = preload("res://scripts/piece_draw.gd")
	for count in 301:
		assert(Solo.gap(count) <= 3.25)
		if count > 0:
			assert(Solo.gap(count) >= Solo.gap(count - 1))
		var first := Draw.draw(rng,Draw.OPTIONS,true)
		assert(first.size >= 0.8 and first.shape not in Draw.Groups.data["Space takers"])
		var second := Draw.draw(rng,Draw.OPTIONS,false,Draw.band_of(first,Draw.OPTIONS))
		if second.shape in Draw.Groups.data["Space takers"]:
			assert(second.size <= 0.7)
		if first.band <= Draw.SMALL and second.shape not in Draw.Groups.data["Space takers"]:
			assert(second.band != Draw.VERY_LARGE)
	print("Solo boundaries passed")
	quit()
