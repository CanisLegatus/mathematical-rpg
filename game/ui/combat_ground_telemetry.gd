class_name CombatGroundTelemetry
extends Control
## Interface telemetry only. All positions, focus and damage remain supplied
## by the original stage. The reticle uses no world lights or actor materials.

const Art = preload("res://game/ui/engraved_arena_style.gd")
const LIME := Color("#b5d234")
const EMBER := Color("#d56546")
var _items: Array[Dictionary] = []
var _age := 0.0
var _styles: Dictionary = {}
var _target_plate: StyleBoxTexture

func _ready() -> void:
	_target_plate = Art.skin("button", 0)

func update_fighters(items: Array[Dictionary]) -> void:
	_items = items
	queue_redraw()

func _process(delta: float) -> void:
	_age = fmod(_age + delta, TAU * 8.0)

func _draw() -> void:
	for item: Dictionary in _items:
		var point: Vector2 = item["feet"]
		var width: float = float(item["width"]) * 0.92
		var hue: Color = LIME if item["friendly"] else EMBER
		var amount := int(item["hp"])
		var max_hp := int(item["max_hp"])
		if amount <= 0 or max_hp <= 0:
			continue
		var ratio := clampf(float(amount) / max_hp, 0.0, 1.0)
		if item["selected"]:
			_reticle(point, width, hue, 0.87 + sin(_age * 3.0) * 0.13)
		var bar := Rect2(point + Vector2(-width * 0.5, 6), Vector2(width, 7))
		_health(bar, ratio, hue)
		if item["selected"] and not String(item["title"]).is_empty():
			var font := Art.SERIF
			var headline := String(item["title"])
			var hp := "%d/%d" % [amount, max_hp]
			var box_w := maxf(83.0, font.get_string_size(headline, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16)
			var pin_y := maxf(57.0, float(item["top"]) - 3.0)
			var box := Rect2(Vector2(clampf(point.x - box_w * 0.5, 2.0, size.x - box_w - 2.0), pin_y - 51.0), Vector2(box_w, 45))
			draw_style_box(_target_plate, box)
			var pointer := PackedVector2Array([Vector2(point.x - 5, pin_y - 7), Vector2(point.x + 5, pin_y - 7), Vector2(point.x, pin_y + 1)])
			draw_colored_polygon(pointer, Color("#14180c"))
			draw_polyline(PackedVector2Array([pointer[0], pointer[2], pointer[1]]), Art.GOLD, 1, true)
			_text_center(font, headline, box.get_center().x, box.position.y + 14, 13, Art.IVORY)
			_text_center(font, hp, box.get_center().x, box.position.y + 28, 12, Art.IVORY)
			_health(Rect2(box.position + Vector2(8, 33), Vector2(box_w - 16, 6)), ratio, EMBER)

func _health(rect: Rect2, ratio: float, hue: Color) -> void:
	draw_style_box(_bar_style(Color("#100f0a"), Color("#251a0e")), rect)
	var empty := rect.grow(-1.5)
	draw_style_box(_bar_style(hue.darkened(0.73), Color.TRANSPARENT), empty)
	var ink := empty
	ink.size.x *= ratio
	if ink.size.x > 0.0:
		draw_style_box(_bar_style(hue, Color.TRANSPARENT), ink)
		if ink.size.x >= 4:
			draw_line(ink.position + Vector2(2, 0.5), ink.position + Vector2(ink.size.x - 2, 0.5), hue.lightened(0.2), 1.0, true)

func _reticle(point: Vector2, width: float, hue: Color, pulse: float) -> void:
	var loop := PackedVector2Array()
	for i in range(49):
		var t := TAU * i / 48.0
		loop.append(point + Vector2(cos(t) * width * 0.82, sin(t) * width * 0.18))
	draw_polyline(loop, Color(hue, 0.09 * pulse), 10.0, true)
	draw_polyline(loop, Color(hue, 0.19 * pulse), 6.0, true)
	draw_polyline(loop, Color(hue, 0.37 * pulse), 3.5, true)
	draw_polyline(loop, Color(hue.lightened(0.28), pulse), 1.8, true)

func _text_center(font: Font, value: String, x: float, y: float, px: int, hue: Color) -> void:
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(x - w * 0.5, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, hue)

func _bar_style(fill: Color, edge: Color) -> StyleBoxFlat:
	if not _styles.has(fill):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = edge
		style.set_border_width_all(1 if edge.a > 0 else 0)
		style.set_corner_radius_all(3)
		style.anti_aliasing = true
		_styles[fill] = style
	return _styles[fill]
