extends Node3D

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const BASE_URL = "https://storage.googleapis.com/stackable-objects"
var asset_index = 0
var current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]

var current_stackable = null
var stackable_scene = preload("res://obj_x.tscn")
@onready var drop_button = $MobileUI/DropButton 
@onready var start_button = $StartButton  # Assuming a StartButton node exists in MobileUI
# const SAVE_PATH = "user://animal_model.glb"
const SAVE_PATH = "user://downloaded_model.tscn"

func _ready():
	await get_tree().process_frame 
	start_button.connect("pressed", self._on_start_button_pressed)
	if !OS.has_feature("mobile"):
		pass
		#var mobile_ui = $MobileUI
		#mobile_ui.visible = false

func create_stackable_object():
	print("create_stackable_object called")
	var new_object = stackable_scene.instantiate()
	new_object.set_camera($CameraPivot/Camera3D) 
	add_child(new_object)
	return new_object

func find_node_by_type(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for child in node.get_children():
		var found = find_node_by_type(child, type)
		if found:
			return found
	return null

func download_remote_asset():
	var asset_url = BASE_URL + "/" + current_asset
	print("download_remote_asset() called with URL: ", asset_url)
	var http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(self._on_download_complete)
	
	var error = http_request.request(asset_url)
	if error != OK:
		push_error("An error occurred in the HTTP request.")

func _on_download_complete(result, response_code, headers, body):
	print("_on_download_complete called")

	if response_code != 200:
		print("Download failed, status:", response_code)
		return

	# Save file locally
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		print("Failed to open file for writing!")
		return
	
	file.store_buffer(body)
	file.close()

	# Confirm file exists
	if not FileAccess.file_exists(SAVE_PATH):
		print("File was not saved correctly!")
		return

	print("File saved successfully:", SAVE_PATH)

	var loaded_scene = load(SAVE_PATH)
	if loaded_scene and current_stackable and current_stackable.is_inside_tree():
		var instance = loaded_scene.instantiate()
		add_child(instance)
		
		
		# Transfer children while maintaining their relative transforms
		for child in instance.get_children():
			print("Transferring child: ", child.name)
			instance.remove_child(child)
			current_stackable.add_child(child)
			child.owner = current_stackable
			
			# Ensure collision shapes are enabled
			if child is CollisionShape3D:
				child.disabled = false
				print("Enabled collision shape: ", child.name)
			
			# If the child is a MeshInstance3D, ensure it's visible
			if child is MeshInstance3D:
				child.visible = true
				print("Ensured mesh visibility: ", child.name)
		
		instance.queue_free()
		
		# Find MeshInstance3D and CollisionShape3D in the loaded scene
		# var mesh_instance = find_node_by_type(instance, "MeshInstance3D")
		# var collision_shape = find_node_by_type(instance, "CollisionShape3D")
		
		# if mesh_instance and collision_shape:
		# 	print("Found MeshInstance3D: ", mesh_instance.name)
		# 	print("Found CollisionShape3D: ", collision_shape.name)
			
		# 	# Unset the owner before reparenting
		# 	mesh_instance.owner = null
		# 	collision_shape.owner = null
			
		# 	# Remove from original parent but keep in scene
		# 	if mesh_instance.get_parent():
		# 		mesh_instance.get_parent().remove_child(mesh_instance)
		# 	if collision_shape.get_parent():
		# 		collision_shape.get_parent().remove_child(collision_shape)
			
		# 	# Add to new parent
		# 	current_stackable.add_child(mesh_instance)
		# 	current_stackable.add_child(collision_shape)
			
		# 	# Set new owner
		# 	mesh_instance.owner = current_stackable
		# 	collision_shape.owner = current_stackable
			
		# 	print("TSCN components added to stackable object successfully!")
		# else:
		# 	print("Could not find required nodes in the loaded scene!")
		
		# instance.queue_free()  # Clean up the temporary instance
	else:
		print("Failed to load TSCN scene or stackable object not ready")

	# # Read the GLB file as a buffer
	# var snd_file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	# var fileBytes = snd_file.get_buffer(snd_file.get_length())

	# # Use GLTFDocument to load the buffer
	# var gltf = GLTFDocument.new()
	# var gltf_state = GLTFState.new()
	# var err = gltf.append_from_buffer(fileBytes, "", gltf_state, 8)

	# if err != OK:
	# 	print("GLTF Load failed with error code:", err)
	# 	return

	# # Generate the scene from GLTF
	# var node = gltf.generate_scene(gltf_state)

	# if node:
	# 	if current_stackable:
	# 		current_stackable.set_downloaded_model(node)
	# 		print("Remote asset set on stackable object successfully!")
	# 	else:
	# 		print("No stackable object available to attach the remote asset!")
	# else:
	# 	print("Failed to generate scene from GLB")

func _on_start_button_pressed() -> void:
	print("_on_start_button_pressed invoked")
	start_button.hide()
	if not current_stackable:
		current_stackable = create_stackable_object()
		var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
		if not drop_button.is_connected("pressed", drop_callable):
			drop_button.connect("pressed", drop_callable)
		# Use Callable correctly to connect the dropped signal.
		current_stackable.connect("dropped", Callable(self, "_on_object_dropped"))
	download_remote_asset()

func _on_object_dropped() -> void:
	print("_on_object_dropped invoked")
	await get_tree().create_timer(0.5).timeout
	asset_index = (asset_index + 1) % AVAILABLE_OBJECTS.OBJECTS.size()
	current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]
	current_stackable = null
	current_stackable = create_stackable_object()
	var drop_callable = Callable(current_stackable, "_on_drop_button_pressed")
	if not drop_button.is_connected("pressed", drop_callable):
		drop_button.connect("pressed", drop_callable)
	current_stackable.connect("dropped", Callable(self, "_on_object_dropped"))
	download_remote_asset()
