class_name CombatTurnDial
extends Control

var _active := false
var _ratio := 0.0
var _caption := ""
var _tone := EngravedArenaStyle.GREEN

func _ready() -> void:
	custom_minimum_size = Vector2(49, 45)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func update_clock(active: bool, ratio: float, caption: String, tone: Color) -> void:
	_active = active
	_ratio = ratio
	_caption = caption
	_tone = tone
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	draw_arc(center, radius, 0, TAU, 48, Color("#625935") if _active else Color("#5b5030"), 3, true)
	if _active:
		draw_arc(center, radius, -PI * 0.5, TAU * _ratio - PI * 0.5, 48, _tone, 4, true)
	else:
		draw_arc(center, radius, -PI * 0.65, -PI * 0.35, 8, Color("#c5994f"), 3, true)
	var font := EngravedArenaStyle.SERIF
	var value := _caption.replace(".", ",") if _active else "—"
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, center + Vector2(-width * 0.5, 4.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, EngravedArenaStyle.IVORY)
