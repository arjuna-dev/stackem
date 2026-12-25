extends RefCounted

const Factory = preload("res://native_piece_factory.gd")
const EXTRA = ["Hexagonal slab","Octagonal slab","Long girder","Wide platform","Round platform",
	"Shim","H frame","Y junction","Bridge","Fork","Steps","Offset deck","Inverted pedestal",
	"Spool","Cradle","Saddle","Pedestal","Elbow beam","Split terrace","Pebble"]
const BUILDERS = ["Beam","Rectangular slab","Brick","Cube","arch","table piece","hook piece",
	"tripod","dumbbell","Torus","thin ring","horn torus","jack","Helix","serpentine block",
	"wedge block","ramp block","star prism","hexagrammic prism"]
const DECKS = ["Rectangular slab","Hexagonal slab","Octagonal slab","Cube","Brick","Beam",
	"Long girder","Wide platform","Round platform","Shim","Bridge","arch","table piece",
	"tripod","Offset deck","Split terrace","Steps","Pedestal","Spool","Fork","H frame",
	"Y junction","Elbow beam"]


static func builder(shape: String) -> bool:
	return shape in BUILDERS or (shape in EXTRA and shape != "Pebble") or not Factory._symbol_profile(shape.to_lower()).is_empty()


static func box(root: Node3D, dimensions: Vector3, center: Vector3, turn := 0.0, deck := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var key := ("deck_" if deck else "part_") + str(root.get_child_count())
	Factory._add_part(root,mesh,Transform3D(Basis(Vector3.UP,turn),center),key)


static func disc(root: Node3D, radius: float, height: float, y: float, deck := false) -> void:
	var mesh := Factory._build_prism(32,radius,height)
	Factory._add_part(root,mesh,Transform3D(Basis.IDENTITY,Vector3.UP*y),("deck_" if deck else "part_")+str(root.get_child_count()))


static func base_model(shape: String) -> Node3D:
	var root := Node3D.new()
	root.name = shape
	match shape:
		"Long girder","Wide platform","Shim":
			var dims := Vector3(6.5,0.55,0.85)
			if shape == "Wide platform":
				dims = Vector3(4.8,0.46,3.6)
			elif shape == "Shim":
				dims = Vector3(2.6,0.16,1.35)
			box(root,dims,Vector3.ZERO,0,true)
		"Round platform":
			disc(root,1.85,0.34,0,true)
		"H frame","Fork":
			for side in [-1,1]:
				box(root,Vector3(0.55,0.58,3.6),Vector3(side*1.3,0,0),0,true)
			box(root,Vector3(2.05,0.58,0.6),Vector3(0,0,1.5 if shape=="Fork" else 0.0),0,true)
		"Y junction","Elbow beam":
			var arms := 3 if shape=="Y junction" else 2
			for i in arms:
				var yaw := i*TAU/3
				box(root,Vector3(2.55,0.55,0.8),Vector3.RIGHT.rotated(Vector3.UP,yaw)*1.12,yaw,true)
		"Bridge","tripod","Offset deck","Pedestal":
			box(root,Vector3(4.8,0.4,2.2),Vector3(0,0.8,0),0,true)
			if shape == "tripod":
				for i in 3:
					box(root,Vector3(0.42,1.8,0.42),Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3)*Vector3(1.6,0,0.9)+Vector3.DOWN*0.3)
			elif shape == "Bridge":
				for side in [-1,1]:
					box(root,Vector3(0.45,1.8,2.2),Vector3(side*2,-0.3,0))
			else:
				box(root,Vector3(1.0,1.8,1.25),Vector3(-0.78 if shape=="Offset deck" else 0.0,-0.3,0))
				box(root,Vector3(3.1,0.35,2.15),Vector3(0,-1.375,0))
		"Steps","Split terrace":
			var steps := 4 if shape=="Steps" else 2
			for i in steps:
				var height := 0.52 + i*0.52
				box(root,Vector3(4.0/steps,height,2.2),Vector3((i+0.5)*4/steps-2,height/2-1,0),0,true)
		"Inverted pedestal":
			Factory._add_part(root,Factory._build_frustum(4,0.75,1.95,1.6),Transform3D.IDENTITY,"plinth")
		"Spool":
			disc(root,1.5,0.32,-0.96)
			disc(root,0.55,1.6,0)
			disc(root,1.5,0.32,0.96,true)
		"Cradle","Saddle":
			box(root,Vector3(3.2,0.4,2),Vector3(0,-0.6,0))
			for side in [-1,1]:
				var mesh := BoxMesh.new()
				mesh.size = Vector3(0.44,1.6,2.0 if shape=="Cradle" else 1.1)
				Factory._add_part(root,mesh,Transform3D(Basis(Vector3.BACK,-side*0.5),Vector3(side*1.06,0.23,0)),"side_"+str(side))
			if shape=="Saddle":
				for side in [-1,1]:
					box(root,Vector3(1.35,0.32,0.8),Vector3(0,-0.24,side*1.0))
		"Pebble":
			var data := Factory._icosahedron_data()
			for i in data.vertices.size():
				data.vertices[i] *= 0.86 + (i*7%11)*0.025
			var mesh := Factory._mesh_from_faces(data.vertices,data.faces)
			Factory._add_part(root,mesh,Transform3D(Basis.from_scale(Vector3(1.1,0.65,0.83)),Vector3.ZERO),"stone")
		_:
			root.free()
			root = Factory.create_infinite(shape)
			if shape in ["Torus","thin ring","horn torus"]:
				_rim(root)
			var profile := Factory._symbol_profile(shape.to_lower())
			if not profile.is_empty() and shape != "cross prism":
				# Triangular prisms cover the filled polygon, leaving each cutout open.
				for part in root.get_children():
					if part.name.ends_with("-convcolonly"):
						part.free()
				var triangles := Geometry2D.triangulate_polygon(profile)
				for i in range(0,triangles.size(),3):
					var tri := PackedVector2Array()
					for j in 3:
						tri.append(profile[triangles[i+j]])
					Factory._add_collision(root,Factory._build_extruded_profile(tri,0.7),Transform3D.IDENTITY,"cell_"+str(i))
	return root


static func build(spec: Dictionary) -> Node3D:
	var root := base_model(spec.shape)
	root.set_meta("recipe",spec)
	var scale: Vector3 = spec.scale
	var slope := tan(deg_to_rad(float(spec.angle)))
	for part in root.get_children():
		var mesh: Mesh = part.mesh
		var pose: Transform3D = part.transform
		var bounds := mesh.get_aabb()
		# A rotated beam has a different run after the X and Z stretch.
		var gradient := (pose.basis.x.normalized()/scale).length()
		var incline := 0.0
		if spec.shape in ["arch","table piece"]:
			if pose.origin.y > 0:
				incline = slope
		elif part.name.begins_with("deck_") or spec.shape not in EXTRA or spec.shape.ends_with("slab"):
			incline = slope
		incline /= gradient*scale.y
		if spec.shape=="Split terrace" and pose.origin.x < 0:
			incline *= -0.5
		# Bake scale into vertices. Nonuniform physics node scales distort hulls.
		var output := ArrayMesh.new()
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals = arrays[Mesh.ARRAY_NORMAL]
			for i in vertices.size():
				var v := vertices[i]
				var derivative := Basis.IDENTITY
				if incline != 0:
					# Keep the underside flat and raise the top away from the thin edge.
					var t := (v.y-bounds.position.y)/bounds.size.y
					var rise := absf(incline)*(bounds.size.x/2 + signf(incline)*(v.x-bounds.get_center().x))
					v.y += t*rise
					derivative.x.y = t*incline
					derivative.y.y += rise/bounds.size.y
				vertices[i] = (pose*v)*scale
				if normals != null:
					normals[i] = ((pose.basis*derivative).inverse().transposed()*normals[i]/scale).normalized()
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			var primitive := Mesh.PRIMITIVE_LINES if part.name.ends_with("_edge_lines") else Mesh.PRIMITIVE_TRIANGLES
			output.add_surface_from_arrays(primitive,arrays)
		part.transform = Transform3D.IDENTITY
		part.mesh = output
	return root


# The original torus uses debug wireframes as hulls. Closed rim cells also
# provide volume and a centroid without ever covering the central hole.
static func _rim(root: Node3D) -> void:
	var mesh: TorusMesh
	for node in root.get_children():
		if node.mesh is TorusMesh:
			mesh = node.mesh
		elif node.name.ends_with("-convcolonly"):
			node.free()
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var n := mesh.ring_segments
	for ring in mesh.rings:
		var points: Array[Vector3] = []
		var faces: Array[PackedInt32Array] = []
		for side in 2:
			var cap := PackedInt32Array()
			for j in n:
				points.append(vertices[(ring+side)*(n+1)+j])
				cap.append(side*n+j)
			faces.append(cap)
		for j in n:
			var k := (j+1)%n
			faces.append(PackedInt32Array([j,k,k+n,j+n]))
		Factory._add_collision(root,Factory._mesh_from_faces(points,faces),Transform3D.IDENTITY,"rim_%d"%ring)

