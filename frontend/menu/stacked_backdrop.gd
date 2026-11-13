extends Control

const INK = Color("0b1417")
const GRID = Color(0.38, 0.49, 0.49, 0.11)
const ORANGE = Color("e95831")
const PAPER = Color("e9d9b8")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	_draw_grid()
	_draw_stack(Vector2(size.x * 0.78, size.y * 0.78), 1.0)
	_draw_stack(Vector2(size.x * 0.12, size.y * 0.92), 0.58)
	draw_circle(Vector2(size.x * 0.82, size.y * 0.19), minf(size.x, size.y) * 0.08, Color(0.91, 0.32, 0.17, 0.08))


func _draw_grid() -> void:
	var spacing = clampf(minf(size.x, size.y) / 11.0, 54.0, 108.0)
	var diagonal = size.x + size.y
	var offset = fmod(size.x * 0.07, spacing)
	var line_count = ceili(diagonal / spacing) + 2
	for index in range(-line_count, line_count):
		var position = index * spacing + offset
		draw_line(Vector2(position, 0.0), Vector2(position - size.y, size.y), GRID, 1.0)


func _draw_stack(origin: Vector2, scale_factor: float) -> void:
	var block_size = Vector2(150.0, 46.0) * scale_factor
	for index in 8:
		var lean = sin(index * 1.7) * 24.0 * scale_factor
		var center = origin + Vector2(lean, -index * 48.0 * scale_factor)
		var rotation = deg_to_rad(sin(index * 2.1) * 6.0)
		draw_set_transform(center, rotation, Vector2.ONE)
		var rect = Rect2(-block_size * 0.5, block_size)
		var fill = Color(ORANGE, 0.09 + index * 0.009) if index % 3 == 0 else Color(PAPER, 0.055)
		draw_rect(rect, fill)
		draw_rect(rect, Color(PAPER, 0.10), false, maxf(1.0, scale_factor * 1.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
