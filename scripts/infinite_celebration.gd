extends Control

var progress := 0.0
const COLORS := [Color("ffda68"), Color("ff7250"), Color("8ce1c6"), Color("f7a2ce")]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func burst() -> void:
	progress = 0.001
	queue_redraw()
	var tween := create_tween()
	tween.tween_property(self, "progress", 1.0, 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.finished.connect(queue_redraw)


func _process(_delta: float) -> void:
	if progress > 0.0 and progress < 1.0:
		queue_redraw()


func _draw() -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	var origin := Vector2(size.x * 0.5, 210.0)
	for i in 32:
		var angle := TAU * float(i) / 32.0
		var reach := 70.0 + float((i * 53) % 90)
		var point := origin + Vector2(cos(angle), sin(angle)) * reach * progress
		point.y += 160.0 * progress * progress
		var color: Color = COLORS[i % COLORS.size()]
		color.a = 1.0 - progress
		draw_set_transform(point, angle + progress * 5.0)
		draw_rect(Rect2(-5.0, -3.0, 10.0, 6.0), color)
	draw_set_transform(Vector2.ZERO)
