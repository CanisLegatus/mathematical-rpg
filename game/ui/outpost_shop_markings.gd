class_name OutpostShopMarkings
extends Node2D
## Faded floor paint and small trade marks. The map and fog remain authoritative.

const KINDS := {
	"merchant_magic": Color("#9a7c9f"),
	"merchant_knowledge": Color("#b09a66"),
	"merchant_weapons": Color("#ad755f"),
	"merchant_haberdashery": Color("#7d947a"),
}
var _shops: Array[Dictionary] = []
var _cell := 32.0

func setup(world: WorldState, tile_size: float) -> void:
	_cell = tile_size
	_shops.clear()
	for actor in world.enemies:
		if not KINDS.has(actor.outpost_role) or not actor.home_bounds.has_area():
			continue
		var bounds := actor.home_bounds
		var tiles: Array[Vector2i] = []
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				var tile := Vector2i(x, y)
				if world.map.is_surface(tile):
					tiles.append(tile)
		var center := bounds.get_center()
		var marker := center
		for dir: Vector2i in DungeonMap.DIRECTIONS:
			if world.map.doors.has(center + dir * 3):
				marker = center + dir * 2
				break
		_shops.append({"role": actor.outpost_role, "marker": marker, "tiles": tiles})
	queue_redraw()

func _draw() -> void:
	for shop in _shops:
		var color: Color = KINDS[shop["role"]]
		for tile: Vector2i in shop["tiles"]:
			var top_left := Vector2(tile) * _cell
			var wash := color
			wash.a = 0.18
			draw_rect(Rect2(top_left, Vector2.ONE * _cell), wash)
			wash.a = 0.20
			draw_rect(Rect2(top_left + Vector2.ONE, Vector2.ONE * (_cell - 2.0)), wash, false, 0.6)
		var p := (Vector2(shop["marker"]) + Vector2(0.5, 0.5)) * _cell
		var w := _cell * 0.24
		draw_circle(p, w * 1.33, Color("#201d1bd0"))
		draw_arc(p, w * 1.33, 0, TAU, 22, color, 1.0, true)
		match shop["role"]:
			"merchant_magic":
				draw_polyline(PackedVector2Array([p + Vector2(0, -w), p + Vector2(w * 0.69, 0), p + Vector2(0, w),
					p + Vector2(-w * 0.69, 0), p + Vector2(0, -w)]), color, 1.2, true)
			"merchant_knowledge":
				draw_polyline(PackedVector2Array([p + Vector2(-w, -w * 0.62), p - Vector2(0, w * 0.35),
					p + Vector2(w, -w * 0.62), p + Vector2(w, w * 0.56), p + Vector2(0, w * 0.80),
					p + Vector2(-w, w * 0.56), p + Vector2(-w, -w * 0.62)]), color, 1.2, true)
				draw_line(p - Vector2(0, w * 0.35), p + Vector2(0, w * 0.8), color, 1.0, true)
			"merchant_weapons":
				draw_line(p + Vector2(-w * 0.72, w * 0.72), p + Vector2(w * 0.75, -w * 0.75), color, 1.6, true)
				draw_line(p + Vector2(-w * 0.78, w * 0.1), p + Vector2(-w * 0.1, w * 0.78), color, 1.25, true)
			"merchant_haberdashery":
				draw_arc(p, w * 0.75, 0, TAU, 18, color, 1.3, true)
				for sx in [-1, 1]:
					for sy in [-1, 1]:
						draw_circle(p + Vector2(sx, sy) * w * 0.26, 0.8, color)
