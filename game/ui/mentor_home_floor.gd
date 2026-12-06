class_name MentorHomeFloor
extends Node2D
## Field-only treatment over the ordinary terrain, under props and fog.
## Geometry remains untouched. Stripe offsets flow across tile boundaries.

var _floor: Dictionary[Vector2i, int] = {}
var _cell := 32.0


func setup(map: DungeonMap, cell_size: float) -> void:
	_floor = map.mentor_home_floor
	_cell = cell_size
	queue_redraw()


func _draw() -> void:
	for tile in _floor:
		var at := Vector2(tile) * _cell
		var point := Rect2(at, Vector2.ONE * _cell)
		var pattern := int(posmod(hash(tile), 7))
		var purpose := _floor[tile]
		match purpose:
			MentorHome.Room.KITCHEN, MentorHome.Room.TOILET:
				var kitchen := purpose == MentorHome.Room.KITCHEN
				var lime := Color("#a8875d") if kitchen else Color("#729188")
				lime.a = 0.18 + pattern * 0.012
				draw_rect(point, lime)
				var joint := Color(0.13, 0.10, 0.10, 0.24)
				draw_line(at + Vector2(0, _cell * 0.49), at + Vector2(_cell, _cell * 0.49), joint, 0.7)
				draw_line(at + Vector2(_cell * 0.46, 0), at + Vector2(_cell * 0.46, _cell), joint, 0.7)
			_:
				var wood := Color("#995d31")
				wood.a = 0.30 + pattern * 0.014 if purpose != MentorHome.Room.HALL else 0.25
				draw_rect(point, wood)
				for row in range(3):
					var y := (float(row) + 0.22) * _cell / 3.0
					draw_line(at + Vector2(0, y), at + Vector2(_cell, y), Color(0.20, 0.11, 0.07, 0.42), 0.90)
					draw_line(at + Vector2(0, y + 1), at + Vector2(_cell, y + 1), Color(0.90, 0.68, 0.35, 0.10), 0.70)
				if purpose == MentorHome.Room.LOUNGE:
					draw_rect(point.grow(-1), Color(0.39, 0.15, 0.13, 0.23))
		for direction in DungeonMap.DIRECTIONS:
			if _floor.get(tile + direction, -1) == purpose:
				continue
			var edge_center := point.get_center() + Vector2(direction) * (_cell * 0.47)
			var lateral := Vector2(-direction.y, direction.x) * (_cell * 0.50)
			draw_line(edge_center - lateral, edge_center + lateral, Color(0.60, 0.44, 0.27, 0.30), 0.7)
