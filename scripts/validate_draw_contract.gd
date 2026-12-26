extends SceneTree

const Draw = preload("res://scripts/piece_draw.gd")

func _initialize() -> void:
	var modes = load("res://game_modes.gd")
	for id in ["stack_forge", "coop_stack_forge"]:
		assert(modes.supports_power(id, "glue") and modes.supports_power(id, "lock"))
		assert(modes.optional_retirement(id))
	assert(not modes.supports_power("coop_high_rise", "lock"))
	assert(not modes.optional_retirement("sky_race"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 431
	var seen := {}
	for id in range(1, 201):
		var spec := Draw.draw(rng, Draw.OPTIONS, id == 1)
		var packet := Draw.to_wire(spec, id, Vector3(1.5, 0, -2))
		var restored := Draw.from_wire(JSON.parse_string(JSON.stringify(packet)), id)
		assert(restored.shape == spec.shape and restored.band == spec.band)
		assert(restored.scale.is_equal_approx(spec.scale) and restored.basis.is_equal_approx(spec.basis))
		assert(is_equal_approx(restored.angle, spec.angle) and is_equal_approx(restored.size, spec.size))
		assert(restored.offset == Vector3(1.5, 0, -2))
		assert(Draw.from_wire(packet, id + 1).is_empty())
		packet.offset = [0, 1, 0]
		assert(Draw.from_wire(packet, id).is_empty())
		packet.offset = [3, 0, 3]
		assert(Draw.from_wire(packet, id).is_empty())
		packet.offset = [3.25, 0, 0]
		assert(not Draw.from_wire(packet, id).is_empty())
		packet.scale[0] = -1
		assert(Draw.from_wire(packet, id).is_empty())
		seen[spec.band] = true
	assert(seen.size() == 5)
	print("Draw contract passed")
	quit()
