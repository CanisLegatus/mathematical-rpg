class_name CombatTurnDial
extends Control

var _active := false
var _ratio := 0.0
var _caption := ""
var _tone := EngravedArenaStyle.GREEN

func _ready() -> void:
	custom_minimum_size = Vector2(57, 48)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func update_clock(active: bool, ratio: float, caption: String, tone: Color) -> void:
	_active = active
	_ratio = ratio
	_caption = caption
	_tone = tone
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.46
	draw_arc(center, radius, 0, TAU, 64, Color("#6a6231") if _active else Color("#4b462b"), 5.5, true)
	if _active:
		var color := Color("#a5c332") if _tone.is_equal_approx(EngravedArenaStyle.CYAN) or _ratio > 0.7 else _tone
		if _ratio > 0.001:
			draw_arc(center, radius, -PI * 0.5, TAU * _ratio - PI * 0.5, 64, color, 5.5, true)
	var font := EngravedArenaStyle.SERIF
	var value := _caption.replace(".", ",").replace(" с", "с") if _active else "—"
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(font, center + Vector2(-width * 0.5, 5.5), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, EngravedArenaStyle.IVORY)
