class_name OutpostArmProp
extends Node2D
## An independent thrown part, not a duplicate whole skeleton.

const INK := Color("#211b1b")
const BONE := Color("#dcc198")
const EDGE := Color("#ae875a")

var _art: Texture2D


func _ready() -> void:
	var path := "res://assets/woodcut/outpost/jester/arm.png"
	_art = load(path) as Texture2D if ResourceLoader.exists(path) else null


func _draw() -> void:
	if _art != null:
		var ratio := 55.0 / maxf(_art.get_width(), _art.get_height())
		var extent := _art.get_size() * ratio
		draw_texture_rect(_art, Rect2(-extent * 0.5, extent), false)
		return
	var arm := PackedVector2Array([Vector2(-24, -2), Vector2(-21,-6), Vector2(-15,-4),
		Vector2(-4,-2), Vector2(1,-6), Vector2(6,-5), Vector2(8,-1),
		Vector2(19,1), Vector2(25,-3), Vector2(28,1), Vector2(23,5),
		Vector2(17,7), Vector2(7,4), Vector2(1,4), Vector2(-4,3),
		Vector2(-16,1), Vector2(-21,4), Vector2(-25,2)])
	draw_colored_polygon(arm, BONE)
	var closed := arm.duplicate()
	closed.append(arm[0])
	draw_polyline(closed, INK, 2.0, true)
	draw_line(Vector2(-18,-1), Vector2(-5,1), EDGE, 1.5, true)
	draw_line(Vector2(7,1), Vector2(20,4), EDGE, 1.5, true)
	for i in range(3):
		draw_line(Vector2(21 + i * 1.9, 3.5 - i * 1.4), Vector2(29 + i, 4.5 - i * 2.1), BONE, 1.8, true)
