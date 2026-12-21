extends RefCounted

# A level stack isolates compaction, turn handoff and restore physics from
# the player's choice of where to put a wedge, sphere or offset platform.
static func settings() -> Dictionary:
	var options := preload("res://scripts/piece_draw.gd").OPTIONS.duplicate(true)
	options.weights = [0,0,0,0,1]
	options.stretch = 0
	options.sizes = [[0,0.3,0.3],[0,0.5,0.5],[1,1,1],[0,1,1],[0,2,2]]
	options.angles = [[1,0,0],[0,0,0],[0,0,0],[0,0,0],[0,0,0]]
	return options
