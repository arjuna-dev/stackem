extends Control	# Joystick is a UI element

@export var joystick_range: float = 50	# How far the joystick can move
var start_position: Vector2	# Initial position
var drag_position: Vector2	# Current drag position
var is_touching: bool = false

@onready var joystick_ball = $Joystick/Base/TextureRect	# Make sure this path is correct!

func _ready():
	start_position = joystick_ball.position	# Store initial position

func _input(event):
	if event is InputEventScreenTouch:
		is_touching = event.pressed
		if not is_touching:
			joystick_ball.position = start_position	# Reset joystick

	if event is InputEventScreenDrag and is_touching:
		drag_position = (event.position - start_position).limit_length(joystick_range)
		joystick_ball.position = start_position + drag_position

func get_direction() -> Vector2:
	return drag_position / joystick_range	# Normalize movement
