extends SceneTree

const Draw = preload("res://scripts/piece_draw.gd")

func _initialize():
	var catalog := {}
	for family in Draw.FAMILIES:
		for shape in Draw.Groups.data[family]:
			var model := Draw.Parts.build({"shape":shape,"scale":Vector3.ONE,"angle":0.0})
			var points := PackedVector3Array()
			for part in model.get_children():
				if not part.name.ends_with("-convcolonly"):
					continue
				var faces: PackedVector3Array = part.mesh.get_faces()
				for f in range(0, faces.size()-2, 3):
					var a: Vector3 = part.transform * faces[f]
					var b: Vector3 = part.transform * faces[f+1]
					var c: Vector3 = part.transform * faces[f+2]
					for u in 5:
						for v in 5-u:
							var point := a + (b-a)*u/4.0 + (c-a)*v/4.0
							if not points.has(point):
								points.append(point)
			model.free()
			# Spread samples over the surface, including tips and edges.
			var selected := PackedVector3Array()
			var distances := PackedFloat64Array()
			distances.resize(points.size())
			distances.fill(INF)
			var index := 0
			for step in mini(48, points.size()):
				var p := points[index]
				selected.append(p)
				var farthest := -1.0
				for i in points.size():
					distances[i] = minf(distances[i], points[i].distance_squared_to(p))
					if distances[i] > farthest:
						farthest = distances[i]
						index = i
			var rows := []
			for p in selected:
				rows.append([p.x,p.y,p.z])
			catalog[shape] = rows
	var file := FileAccess.open("res://placement_samples.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(catalog))
	quit()
