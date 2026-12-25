extends Control
# Draws the dialogue panel: a dark band that fades out at the sides, with thin
# lines and a small diamond above and below.

@export var line_color := Color(0.6, 0.68, 0.95)
@export var back_color := Color(0.02, 0.023, 0.055, 0.93)


func _draw() -> void:
	var clear := Color(back_color, 0.0)
	var edge := size.x * 0.13
	_band(0.0, edge, clear, back_color)
	_band(edge, size.x - edge, back_color, back_color)
	_band(size.x - edge, size.x, back_color, clear)
	for y: float in [0.0, size.y]:
		_line(y, 2.5)
		_line(y + (7.0 if y == 0.0 else -7.0), 1.0, 0.45, 0.2)
		_diamond(Vector2(size.x / 2.0, y), 9.0)
		for side: float in [-1.0, 1.0]:
			_diamond(Vector2(size.x / 2.0 + side * 26.0, y), 4.0)


func _band(from: float, to: float, left: Color, right: Color) -> void:
	draw_polygon([Vector2(from, 0), Vector2(to, 0), Vector2(to, size.y), Vector2(from, size.y)], [left, right, right, left])


func _line(y: float, width: float, strength := 1.0, inset := 0.05) -> void:
	var clear := Color(line_color, 0.0)
	var full := Color(line_color, strength)
	draw_polyline_colors(
		[Vector2(size.x * inset, y), Vector2(size.x * 0.35, y), Vector2(size.x * 0.65, y), Vector2(size.x * (1.0 - inset), y)],
		[clear, full, full, clear], width, true)


func _diamond(center: Vector2, radius: float) -> void:
	draw_colored_polygon([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)], line_color)
