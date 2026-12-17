extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool, fast: bool, shift: bool) -> void:
	var event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.meta_pressed = fast
	event.shift_pressed = shift
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	var camera = Camera3D.new()
	root.add_child(camera)
	var piece = load("res://obj_x.tscn").instantiate()
	root.add_child(piece)
	piece.set_camera(camera)
	piece.set_physics_process(false)
	for side in [false, true]:
		piece.set_25d_constraints(side, 0.0)
		for shift in [false, true]:
			var keys = [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]
			if not shift:
				keys.append_array([KEY_A, KEY_D, KEY_R, KEY_F])
				if not side:
					keys.append_array([KEY_W, KEY_S])
				else:
					keys.erase(KEY_UP)
					keys.erase(KEY_DOWN)
			for code in keys:
				var move = code in [KEY_A, KEY_D, KEY_R, KEY_F, KEY_W, KEY_S] or (shift and code in [KEY_UP, KEY_DOWN])
				for fast in [false, true, false]:
					piece.global_transform = Transform3D.IDENTITY
					if fast:
						_key(KEY_META, true, true, false)
					if shift:
						_key(KEY_SHIFT, true, fast, true)
					_key(code, true, fast, shift)
					piece._physics_process(0.1)
					var actual = piece.position.length() if move else rad_to_deg(piece.quaternion.get_angle())
					var expected = (0.6 if move else 9.0) * (2 if fast else 1)
					if absf(actual - expected) > 0.001:
						push_error("Key %s fast %s shift %s expected %s got %s" % [code, fast, shift, expected, actual])
						quit(1)
						return
					_key(code, false, fast, shift)
					if shift:
						_key(KEY_SHIFT, false, fast, false)
					if fast:
						_key(KEY_META, false, false, false)
	print("Normal, Command and release speeds passed in both views")
	quit()
