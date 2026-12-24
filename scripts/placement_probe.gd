extends RefCounted

const Samples = preload("res://placement_samples.json")
const POSES := [
	Vector3.ZERO, Vector3(90,0,0), Vector3(0,0,90),
	Vector3(180,0,0), Vector3(0,0,180), Vector3(-90,45,0)
]


# Approximate a vertical drop using surface samples and real tower ray hits.
# The contact hull must contain the projected center of the sampled bounds.
static func assess(board, spec: Dictionary) -> Dictionary:
	var raw: Array = Samples.data.get(spec.shape, [])
	if raw.is_empty():
		return {"passed":false, "reason":"missing geometry", "poses":0}
	var space: PhysicsDirectSpaceState3D = board.get_world_3d().direct_space_state
	var exclude: Array[RID] = [board.get_node("Ground").get_rid()]
	var top := -INF
	var centers := []
	for body in board.stackable_objects:
		if not body.is_dropped:
			exclude.append(body.get_rid())
		if body.is_dropped and body.credited:
			top = maxf(top, body.get_world_top_y())
			centers.append(body.global_position)
	if centers.is_empty():
		return {"passed":false, "reason":"no support", "poses":0}
	var best := -INF
	var tested := 0
	for angles in POSES:
		var rotation := Basis.from_euler(angles * (PI/180.0))
		# Orient the candidate in several accessible resting directions.
		var basis: Basis = rotation * spec.basis
		var points := PackedVector3Array()
		var bounds := AABB()
		for row in raw:
			var p := Vector3(row[0],row[1],row[2])
			p.y += p.x * tan(deg_to_rad(float(spec.angle)))
			p = basis * (p * Vector3(spec.scale))
			bounds = bounds.expand(p) if not points.is_empty() else AABB(p,Vector3.ZERO)
			points.append(p)
		for center in centers.slice(maxi(0, centers.size()-3)):
			for shift in [Vector3.ZERO, Vector3(0.3,0,0), Vector3(-0.3,0,0)]:
				tested += 1
				var hits := []
				var height := -INF
				var origin: Vector3 = Vector3(center.x,0,center.z) + shift
				for point in points:
					var xz: Vector3 = origin + point
					var query := PhysicsRayQueryParameters3D.create(
						Vector3(xz.x, top + bounds.size.length()*3 + 2, xz.z),
						Vector3(xz.x, top - bounds.size.length()*3 - 4, xz.z))
					query.exclude = exclude
					var hit := space.intersect_ray(query)
					if hit.is_empty() or not hit.collider.get("is_dropped"):
						continue
					var level: float = hit.position.y - point.y
					height = maxf(height, level)
					hits.append({"level":level, "point":Vector2(point.x,point.z)})
				if hits.size() < 3:
					continue
				var contacts := PackedVector2Array()
				var tolerance := maxf(0.035, bounds.size.length()*0.025)
				var com3 := bounds.get_center()
				var com := Vector2(com3.x,com3.z)
				for hit in hits:
					if height - float(hit.level) <= tolerance:
						contacts.append(hit.point)
				if contacts.size() < 3:
					continue
				var hull := Geometry2D.convex_hull(contacts)
				if hull.size() < 4 or not Geometry2D.is_point_in_polygon(com,hull):
					continue
				var margin := INF
				for i in hull.size()-1:
					margin = minf(margin, com.distance_to(Geometry2D.get_closest_point_to_segment(com,hull[i],hull[i+1])))
				best = maxf(best, margin)
				if margin >= maxf(0.02, bounds.size.length()*0.015):
					return {"passed":true, "reason":"sampled support polygon", "poses":tested, "margin_m":margin,
						"rotation":basis.get_euler(), "origin":Vector3(origin.x,height,origin.z)}
	return {"passed":false, "reason":"no supported pose found", "poses":tested, "margin_m":best if is_finite(best) else 0.0}
