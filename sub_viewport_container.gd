extends SubViewportContainer
##
#@onready var portrait_viewport = $MobileSubViewport
#@onready var landscape_viewport = $DesktopSubViewport
#
#func _ready():
	##landscape_viewport.size = get_window().size
	##update_viewport()
#
##func update_viewport():
	##if is_mobile():
		### Mobile mode (Android/iOS) -> Force Portrait
		##portrait_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		##landscape_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		##DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		##DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	##else:
		### Desktop mode -> Landscape
		###portrait_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		##landscape_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
#
#func is_mobile():
	#return OS.get_name() in ["Android", "iOS"]
