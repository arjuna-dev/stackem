extends Node2D

# Artwork uses a 480 × 400 design grid. Keep the head and mug pivots separate
# so the rim meets the mouth and both arms follow the cup.
const BODY = preload("res://art/turtle/shell.svg")
const HEAD = preload("res://art/turtle/head.svg")
const CUP = preload("res://art/turtle/mug.svg")
const ART := Rect2(-240, -200, 480, 400)
const INK := Color("172d31")
const GOLD := Color("ffdc67")
const DURATION := 2.65
var board
var elapsed := 0.0
var latched := false


func _init(game) -> void:
	board = game


func _ready() -> void:
	hide()
	var title := Label.new()
	title.text = "CAFFEINATED TURTLE"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-240, 192)
	title.size = Vector2(480, 52)
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	title.add_theme_color_override("font_outline_color", Color("071219"))
	title.add_theme_constant_override("outline_size", 5)
	add_child(title)
	reset()


func both_held() -> bool:
	return Input.is_action_pressed("caffeinated_mode") and Input.is_action_pressed("turtle_time")


func reset() -> void:
	hide()
	elapsed = 0.0
	# Board replacements (including multiplayer turns) aren't fresh presses.
	latched = both_held()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED]:
		reset()


func _process(delta: float) -> void:
	if board.game_over or not DisplayServer.window_is_focused() or get_viewport().get_meta("menu_blocks_piece_input", false):
		reset()
		return
	var held := both_held()
	if held and not latched:
		elapsed = 0.0
		show()
	latched = held
	if not visible:
		return
	elapsed += delta
	if elapsed >= DURATION:
		hide()
		return
	var view := get_viewport_rect()
	position = view.get_center()
	var pop := 0.65 + 0.43 * smoothstep(0, 0.19, elapsed) - 0.08 * smoothstep(0.19, 0.32, elapsed)
	scale = Vector2.ONE * minf(view.size.x * 0.27 / 480.0, view.size.y * 0.48 / 450.0) * pop
	modulate.a = smoothstep(0, 0.13, elapsed) * (1.0 - smoothstep(2.25, DURATION, elapsed))
	queue_redraw()


func _draw() -> void:
	var t := elapsed
	var sip := smoothstep(0.33, 0.8, t) - smoothstep(1.22, 1.51, t)
	var rush := smoothstep(1.38, 1.54, t) - smoothstep(1.98, 2.32, t)
	var shake := Vector2(sin(t * 81.0) * 5.0, cos(t * 66.0) * 3.0) * rush
	var origin := shake + Vector2(0, sin(t * 6.0) * 3.0)
	var mug := Transform2D(-0.20 * sip, origin + Vector2(12 * sip, 16 - 58 * sip))
	mug.origin += Vector2(95, 46) - mug.basis_xform(Vector2(95, 46))
	draw_set_transform(origin)
	draw_texture_rect(BODY, ART, false)
	# Far arm sits behind the head. Near arm ends under the gripping fingers.
	_arm(Vector2(29, 58), mug * Vector2(182, 90) - origin, Color("40ab58"))
	draw_set_transform(origin + Vector2(3 * sip, 6 * sip - 8 * rush), 0.04 * sip)
	draw_texture_rect(HEAD, ART, false)
	_eye(Vector2(93, -92), 35, sip, rush)
	_eye(Vector2(1, -82), 44, sip, rush)
	draw_set_transform(origin)
	_arm(Vector2(-39, 66), mug * Vector2(21, 91) - origin, Color("80db59"))
	draw_set_transform_matrix(mug)
	draw_texture_rect(CUP, ART, false)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		_steam(mug * Vector2(104 + 19 * i, 35), fmod(t * 1.25 + i * 0.32, 1.0))
	if rush > 0:
		for side in [-1, 1]:
			for i in 3:
				var ray := Vector2(side, -0.4).rotated(side * (i - 1) * 0.29)
				var start := Vector2(33, -84) + ray * (151 if side < 0 else 135)
				draw_line(start, start + ray * 24 * rush, INK, 12 * rush, true)
				draw_line(start, start + ray * 24 * rush, GOLD, 6 * rush, true)


func _arm(shoulder: Vector2, hand: Vector2, color: Color) -> void:
	var elbow := shoulder.lerp(hand, 0.45) + Vector2(0, 14)
	for radius in [25, 18]:
		var shade := INK if radius == 25 else color
		for joint in [shoulder, elbow, hand]:
			draw_circle(joint, radius, shade, true, -1, true)
		draw_polyline(PackedVector2Array([shoulder, elbow, hand]), shade, radius * 2, true)
	draw_circle(shoulder + Vector2(-6, -5), 5, Color("b8f36b"), true, -1, true)


func _eye(center: Vector2, radius: float, sip: float, rush: float) -> void:
	var blink := smoothstep(0.58, 0.91, sip)
	var r := radius + 5 * rush
	var opening := 1.0 - blink
	var brow := center - Vector2(0, r + 9 + rush * 7)
	draw_arc(brow + Vector2(0, 24), 27, 4.09, 5.24, 20, INK, 6, true)
	if opening < 0.15:
		draw_arc(center + Vector2(0, 26), r * 0.93, 3.85, 5.68, 24, INK, 8, true)
		return
	var pupil := center + Vector2(8 - rush * 4, (11 - rush * 10) * opening)
	var size := r * lerpf(0.57, 0.28, rush)
	_oval(center, r, opening, INK)
	_oval(center, r - 6, opening, Color("fffdee"))
	_oval(pupil, size, opening, Color("142535"))
	_oval(pupil + Vector2(-0.24, -0.36 * opening) * size, size * 0.34, opening, Color.WHITE)
	_oval(pupil + Vector2(0.42, 0.18 * opening) * size, size * 0.14, opening, Color("a4f8ec"))


func _oval(center: Vector2, radius: float, height: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 48:
		points.append(center + Vector2.from_angle(i * TAU / 48.0) * Vector2(radius, radius * height))
	draw_colored_polygon(points, color)


func _steam(start: Vector2, phase: float) -> void:
	var line := PackedVector2Array()
	for i in 18:
		var u := i / 17.0
		line.append(start + Vector2(sin(phase * TAU + u * 5) * 6 + u * 10, -phase * 48 - u * 43))
	var steam := Color(Color("fff8dc"), sin(phase * PI) * 0.9)
	draw_polyline(line, Color(INK, steam.a * 0.42), 9, true)
	draw_polyline(line, steam, 5, true)
