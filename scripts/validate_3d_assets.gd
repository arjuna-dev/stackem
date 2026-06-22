extends SceneTree

const COLLISION_SUFFIX = "-convcolonly"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var paths = OS.get_cmdline_user_args()
	if paths.is_empty():
		push_error("No GLB paths were provided")
		quit(1)
		return

	var failed = false
	for path in paths:
		if not _validate_asset(path):
			failed = true
	await process_frame
	await process_frame
	quit(1 if failed else 0)


func _validate_asset(path: String) -> bool:
	var document = GLTFDocument.new()
	var state = GLTFState.new()
	var error = document.append_from_file(path, state)
	if error != OK:
		push_error("%s: GLB parse failed: %s" % [path, error_string(error)])
		return false

	var scene = document.generate_scene(state)
	if scene == null:
		push_error("%s: GLB scene generation failed" % path)
		return false

	var counts = {"visuals": 0, "collisions": 0, "invalid_shapes": 0, "null_meshes": 0}
	_inspect_node(scene, counts)

	if counts.visuals == 0:
		push_error("%s: no visible meshes found" % path)
		scene.free()
		return false
	if counts.collisions == 0:
		push_error("%s: no collision hull meshes found" % path)
		scene.free()
		return false
	if counts.invalid_shapes > 0:
		push_error("%s: %d hulls could not create convex shapes" % [
			path,
			counts.invalid_shapes,
		])
		scene.free()
		return false
	if counts.null_meshes > 0:
		push_error("%s: %d MeshInstance3D nodes have no mesh" % [
			path,
			counts.null_meshes,
		])
		scene.free()
		return false

	print("[godot validate] %s: %d visual meshes, %d collision hulls" % [
		path,
		counts.visuals,
		counts.collisions,
	])
	scene.free()
	return true


func _inspect_node(node: Node, counts: Dictionary) -> void:
	if node is MeshInstance3D:
		if node.mesh == null:
			counts.null_meshes += 1
			print("[godot validate] null mesh node: ", node.get_path())
			return
		if node.name.to_lower().ends_with(COLLISION_SUFFIX):
			counts.collisions += 1
			if node.mesh == null or node.mesh.create_convex_shape() == null:
				counts.invalid_shapes += 1
		else:
			counts.visuals += 1

	for child in node.get_children():
		_inspect_node(child, counts)
