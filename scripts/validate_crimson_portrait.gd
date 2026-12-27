extends SceneTree

const Developer = preload("res://frontend/menu/developer_portrait.gd")
const Portrait = preload("res://frontend/menu/starter_portrait.gd")

func _initialize():
	run.call_deferred()

func run():
	var solid: Dictionary = Developer.geometry(Developer.CRIMSON)
	var face: PackedInt32Array = solid.faces[0]
	var a: Vector3 = solid.vertices[face[0]]
	var b: Vector3 = solid.vertices[face[1]]
	var c: Vector3 = solid.vertices[face[2]]
	var normal := (b - a).cross(c - a).normalized()
	assert(normal.dot(Vector3.BACK) > 0.999, "Crimson face must face forward")
	assert(Developer.face_visible(Basis.IDENTITY))
	assert(not Developer.face_visible(Basis(Vector3.UP, PI)), "Face must hide when turned away")
	var rotated := Basis(Vector3.UP, 0.5)
	assert(Developer.face_visible(rotated))
	var surface: Vector3 = solid.vertices[face[0]]
	assert(is_equal_approx((rotated * surface).length(), surface.length()))
	var portrait := Portrait.new()
	root.add_child(portrait)
	portrait.build(Developer.CRIMSON)
	var pivot := portrait.head.get_node_or_null("DeveloperBodyPivot")
	assert(pivot != null, "Crimson body and face need a shared pivot")
	assert(pivot.get_node_or_null("CrimsonFace") != null, "Crimson face must move with body")
	assert(pivot.get_node_or_null("DeveloperAvatarBody") != null)
	var feature: Node3D = pivot.get_node("CrimsonFace")
	pivot.rotation.y = 0.5
	assert(feature.global_basis.is_equal_approx(pivot.global_basis), "Face must inherit body rotation")
	portrait.queue_free()
	print("Crimson portrait passed")
	quit()
