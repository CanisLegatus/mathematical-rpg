class_name DungeonGate
extends Node2D
## A top-down gateway mark on its actual traversable terrain cell.

var direction: Vector3i


func _draw() -> void:
	var brass := Color("#ebc78e")
	var rim := Color("#312418")
	if direction.z != 0:
		var step := Vector2(0, -1 if direction.z < 0 else 1)
		draw_rect(Rect2(-10, -11, 20, 22), Color("#1b2025e8"))
		draw_rect(Rect2(-10, -11, 20, 22), brass, false, 1)
		for y in range(-6, 9, 5):
			draw_line(Vector2(-7, y), Vector2(7, y), Color("#987950"), 1.0, true)
		_arrow(Vector2.ZERO, step, brass)
		return
	var face := Vector2(direction.x, direction.y)
	var axis := Vector2(-face.y, face.x)
	var edge := face * 8.0
	draw_line(edge - axis * 10, edge + axis * 10, rim, 8.5, true)
	draw_line(edge - axis * 9, edge + axis * 9, brass, 2.4, true)
	for side in [-1, 1]:
		var post: Vector2 = edge + axis * 10.0 * float(side)
		draw_circle(post, 3.5, rim, true, -1.0, true)
		draw_circle(post, 2.0, brass, true, -1.0, true)
	_arrow(-face * 3.0, face, brass)


func _arrow(center: Vector2, axis: Vector2, brass: Color) -> void:
	var wing := Vector2(-axis.y, axis.x)
	var point := center + axis * 4.0
	var a := center - axis * 2.0 + wing * 3.5
	var b := center - axis * 2.0 - wing * 3.5
	draw_polyline(PackedVector2Array([a, point, b]), Color("#191513"), 4.0, true)
	draw_polyline(PackedVector2Array([a, point, b]), brass, 2.0, true)
