extends Button

func _ready():
	self.connect("pressed", _on_button_pressed)

func _on_button_pressed():
	print("Button was pressed!")
