class_name CombatGroundTelemetry
extends Control

const Art = preload("res://game/ui/engraved_arena_style.gd")
var _items: Array[Dictionary] = []
var _age := 0.0

func update_fighters(items: Array[Dictionary]) -> void:
	_items = items
	queue_redraw()

func _process(delta: float) -> void:
	_age = fmod(_age + delta, TAU * 8.0)

func _draw() -> void:
	for item: Dictionary in _items:
		var point: Vector2 = item["feet"]
		var width: float = item["width"]
		var hue: Color = Art.GREEN if item["friendly"] else Art.RED
		var amount := int(item["hp"])
		var max_hp := int(item["max_hp"])
		if amount <= 0 or max_hp <= 0:
			continue
		var grow := 0.85 + sin(_age * 3.0) * 0.15
		if item["selected"]:
			var loop := PackedVector2Array()
			for i in range(41):
				var t := TAU * i / 40.0
				loop.append(point + Vector2(cos(t) * width * 0.67, sin(t) * width * 0.15))
			draw_polyline(loop, Color(hue, 0.12 * grow), 7.0, true)
			draw_polyline(loop, Color(hue, 0.31 * grow), 4.0, true)
			draw_polyline(loop, Color(hue, grow), 1.6, true)
		var bar := Rect2(point + Vector2(-width * 0.5, 6), Vector2(width, 5))
		draw_style_box(_bar_style(Color("#100f0b"), Color("#96774e")), bar.grow(1.0))
		var fill := bar.grow(-1.0)
		fill.size.x *= clampf(float(amount) / max_hp, 0.0, 1.0)
		if fill.size.x > 0.0:
			draw_style_box(_bar_style(hue, hue), fill)
		if item["selected"] and not String(item["title"]).is_empty():
			var font := Art.SERIF
			var headline := String(item["title"])
			var hp := "%d/%d" % [amount, max_hp]
			var box_w := maxf(76.0, font.get_string_size(headline, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16)
			var pin_y := maxf(42.0, float(item["top"]) - 4.0)
			var box := Rect2(Vector2(clampf(point.x - box_w * 0.5, 3.0, size.x - box_w - 3.0), pin_y - 40), Vector2(box_w, 36))
			draw_style_box(Art.frame("panel", 2), box)
			draw_colored_polygon(PackedVector2Array([Vector2(point.x - 4, pin_y - 4), Vector2(point.x + 4, pin_y - 4), Vector2(point.x, pin_y + 2)]), Art.GOLD)
			_text_center(font, headline, box.get_center().x, box.position.y + 14, 13, Art.IVORY)
			_text_center(font, hp, box.get_center().x, box.position.y + 29, 11, hue)

func _text_center(font: Font, value: String, x: float, y: float, px: int, hue: Color) -> void:
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(x - w * 0.5, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, hue)

var _styles: Dictionary = {}
func _bar_style(fill: Color, edge: Color) -> StyleBoxFlat:
	if not _styles.has(fill):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = edge
		style.set_border_width_all(1)
		style.set_corner_radius_all(2)
		style.anti_aliasing = true
		_styles[fill] = style
	return _styles[fill]
