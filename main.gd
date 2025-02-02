extends Node

func _ready():
	await get_tree().process_frame  # Ensure everything loads

	#var ui_scene
	if OS.has_feature("mobile"):
		pass
	else:
		var mobile_ui = $MobileUI
		#mobile_ui.visible = false
