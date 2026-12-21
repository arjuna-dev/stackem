extends SceneTree

# Rebuild the shared selection groups after editing the reference catalog.
const Parts = preload("res://scripts/architecture_parts.gd")
const Faces = preload("res://scripts/infinite_faces.gd")
const Catalog = preload("res://native_piece_catalog.gd")


static func classify(shape: String) -> String:
	if shape in ["Rectangular slab","Hexagonal slab","Octagonal slab"]:
		return "Plates"
	if Parts.builder(shape):
		return "Structures"
	var model := Parts.base_model(shape)
	var profile := Faces.profile(model)
	var area := 0.0
	var longest := 0.0
	var triangles := 0
	# Opposite contact patches cover alternative resting orientations.
	# Measure the largest actual planar face as well, including off-centre faces.
	for part in model.get_children():
		if not part.name.ends_with("-convcolonly"):
			continue
		var vertices: PackedVector3Array = part.mesh.get_faces()
		var patches := {}
		for i in range(0,vertices.size(),3):
			var edge := vertices[i+1]-vertices[i]
			var other := vertices[i+2]-vertices[i]
			var normal := edge.cross(other)
			var key := (normal.normalized()*1000).round()
			patches[key] = patches.get(key,0.0)+normal.length()*0.5
			area = maxf(area,patches[key])
			longest = maxf(longest,maxf(edge.length(),other.length()))
			triangles += 1
	model.free()
	var lower := shape.to_lower()
	if lower in ["sphere","egg","ellipsoid","pear","lens","capsule","pill","teardrop","pebble","cone","hemisphere","quarter sphere","tetrahedron","octahedron","oblate spheroid","prolate spheroid"] or ("pyramid" in lower and not "truncated" in lower):
		return "Space takers"
	if profile.radius < 0.17 and area < 0.75 and longest < 1.65:
		return "Space takers"
	return "Complex" if triangles > 48 or profile.radius < 0.42 else "Simple"


func _initialize():
	var groups := {"Structures":[],"Simple":[],"Complex":[],"Space takers":[],"Plates":[]}
	var names := Parts.EXTRA.duplicate()
	for entry in Catalog.PIECES:
		names.append(entry.name)
	for shape in names:
		groups[classify(shape)].append(shape)
	var file := FileAccess.open("res://architecture_groups.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(groups,"  ")+"\n")
	file.close()
	for group in groups:
		print(group," ",groups[group].size())
	quit()
