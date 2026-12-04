class_name FieldEdges
extends Node2D
## Static shadows follow the exact floor/wall topology rather than a random tile.
var _map: DungeonMap
var _cell := 32.0
var _shadow := Color("#12101a")


func setup(map: DungeonMap, cell_size: float, hue: Color) -> void:
	_map = map
	_cell = cell_size
	_shadow = hue
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	for y in range(_map.size.y):
		for x in range(_map.size.x):
			var cell := Vector2i(x, y)
			if not _map.is_surface(cell):
				continue
			var center := (Vector2(cell) + Vector2(0.5, 0.5)) * _cell
			for dir in DungeonMap.DIRECTIONS:
				if _map.is_surface(cell + dir):
					continue
				var normal := Vector2(dir)
				var axis := Vector2(-normal.y, normal.x) * _cell * 0.5
				var edge := center + normal * _cell * 0.5
				var reach := normal * (7.5 if dir == Vector2i.UP else 5.5)
				var dark := Color(_shadow, 0.42 if dir == Vector2i.UP else 0.30)
				var clear := Color(_shadow, 0.0)
				draw_polygon(
					PackedVector2Array([edge - axis, edge + axis, edge + axis - reach, edge - axis - reach]),
					PackedColorArray([dark, dark, clear, clear])
				)
