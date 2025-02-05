extends Node

var stackable_scene = preload("res://obj_x.tscn")
@onready var drop_button = $MobileUI/DropButton 

func _ready():
	await get_tree().process_frame  # Ensure everything loads
	var new_object = create_stackable_object()
	drop_button.connect("pressed", Callable(new_object, "_on_drop_button_pressed"))

	if !OS.has_feature("mobile"):
		pass
		#var mobile_ui = $MobileUI
		#mobile_ui.visible = false


func create_stackable_object():
	var new_object = stackable_scene.instantiate()
	new_object.set_camera($CameraPivot/Camera3D) 
	add_child(new_object)
	return new_object
