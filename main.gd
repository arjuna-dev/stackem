extends Node3D

const AVAILABLE_OBJECTS = preload("res://utils/available_objects.gd")
const BASE_URL = "https://storage.googleapis.com/stackable-objects"
var asset_index = 0
var current_asset = AVAILABLE_OBJECTS.OBJECTS[asset_index]

var current_stackable = null
var stackable_scene = preload("res://obj_x.tscn")
@onready var drop_button = $MobileUI/DropButton 
@onready var start_button = $StartButton  # Assuming a StartButton node exists in MobileUI
const SAVE_PATH = "user://animal_model.glb"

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

	# Read the GLB file as a buffer
	var snd_file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	var fileBytes = snd_file.get_buffer(snd_file.get_length())

	# Use GLTFDocument to load the buffer
	var gltf = GLTFDocument.new()
	var gltf_state = GLTFState.new()
	var err = gltf.append_from_buffer(fileBytes, "", gltf_state, 8)

	if err != OK:
		print("GLTF Load failed with error code:", err)
		return

	# Generate the scene from GLTF
	var node = gltf.generate_scene(gltf_state)

	if node:
		if current_stackable:
			current_stackable.set_downloaded_model(node)
			print("Remote asset set on stackable object successfully!")
		else:
			print("No stackable object available to attach the remote asset!")
	else:
		print("Failed to generate scene from GLB")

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
