extends Node3D

const ASSETS = [
	"res://assets/asset1.glb",
	"res://assets/asset2.glb",
	"res://assets/asset3.glb"
]  # Add paths to your 3D assets.

var upcoming_assets = []

func _ready():
	generate_upcoming_assets()

func generate_upcoming_assets():
	upcoming_assets.clear()
	for i in range(5):  # Generate 5 upcoming assets.
		var asset_path = ASSETS[randi() % ASSETS.size()]
		var asset = load(asset_path)
		upcoming_assets.append(asset)
	update_conveyer()

func update_conveyer():
	for i in range(upcoming_assets.size()):
		var placeholder = $"Placeholder{i}"
		if placeholder:
			placeholder.mesh = upcoming_assets[i].instance()
