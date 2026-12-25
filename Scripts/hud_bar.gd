extends Control
# A slanted bar split into parts. A part flashes white when lost, and a part that
# is still refilling stays dim until it is whole.

@export var dark_color := Color(0.45, 0.08, 0.42)
@export var bright_color := Color(1.0, 0.3, 0.75)
@export var frame_color := Color(0.6, 0.68, 0.95)
@export var back_color := Color(0.03, 0.034, 0.07, 0.85)
@export var slant := 0.55                 # sideways lean, as a share of the height
@export var gap := 9.0                    # space between parts, in pixels
@export var pulse_on_last_part := false

var parts := 3
var value := 3.0                          # how many parts are filled
var lost_flash: Array[float] = []         # one per part, fades from 1 to 0
var gain_flash: Array[float] = []
var warning := 0.0
var time := 0.0


func setup(part_count: int, start_value: float) -> void:
	parts = maxi(part_count, 1)
	value = start_value
	lost_flash.resize(parts)
	lost_flash.fill(0.0)
	gain_flash.resize(parts)
	gain_flash.fill(0.0)
	queue_redraw()


func set_value(new_value: float) -> void:
	new_value = clampf(new_value, 0.0, parts)
	for part in lost_flash.size():
		var was_full := value >= part + 1 - 0.001
		var is_full := new_value >= part + 1 - 0.001
		if was_full and not is_full:
			lost_flash[part] = 1.0
		elif is_full and not was_full:
			gain_flash[part] = 1.0
	value = new_value


func warn() -> void:
	warning = 1.0


func _process(delta: float) -> void:
	time += delta
	for part in lost_flash.size():
		lost_flash[part] = move_toward(lost_flash[part], 0.0, 2.4 * delta)
		gain_flash[part] = move_toward(gain_flash[part], 0.0, 3.5 * delta)
	warning = move_toward(warning, 0.0, 2.6 * delta)
	queue_redraw()


func _draw() -> void:
	var lean := size.y * slant
	var part_width := (size.x - lean - gap * (parts - 1)) / parts
	for part in lost_flash.size():
		_draw_part(part, part * (part_width + gap), part_width)


func _draw_part(part: int, left: float, width: float) -> void:
	_draw_section(left, width, back_color, back_color)

	var fill := clampf(value - part, 0.0, 1.0)
	if fill > 0.999:
		var pulse := 0.0
		if pulse_on_last_part and value < 1.001:
			pulse = 0.5 + 0.5 * sin(time * 7.0)
		var white := maxf(gain_flash[part] * 0.8, pulse * 0.35)
		_draw_section(left, width, dark_color.lerp(bright_color, 0.35).lerp(Color.WHITE, white), bright_color.lerp(Color.WHITE, white))
		_draw_section(left, width, Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.3), 0.12, 0.42)
	elif fill > 0.01:
		var dim := dark_color.lerp(bright_color, 0.3)
		_draw_section(left, width * fill, Color(dim, 0.65), Color(dim, 0.65))

	if lost_flash[part] > 0.0:
		var white := Color(1.0, 0.95, 0.9, lost_flash[part])
		_draw_section(left, width, white, white)

	var outline := _corners(left, width, 0.0, 1.0)
	outline.append(outline[0])
	draw_polyline(outline, frame_color.lerp(Color(1.0, 0.25, 0.35), warning), 3.0 + warning * 2.0, true)


func _corners(left: float, width: float, top: float, bottom: float) -> PackedVector2Array:
	var top_shift := size.y * slant * (1.0 - top)
	var bottom_shift := size.y * slant * (1.0 - bottom)
	return PackedVector2Array([
		Vector2(left + top_shift, size.y * top), Vector2(left + width + top_shift, size.y * top),
		Vector2(left + width + bottom_shift, size.y * bottom), Vector2(left + bottom_shift, size.y * bottom),
	])


func _draw_section(left: float, width: float, from: Color, to: Color, top := 0.0, bottom := 1.0) -> void:
	draw_polygon(_corners(left, width, top, bottom), PackedColorArray([from, to, to, from]))
