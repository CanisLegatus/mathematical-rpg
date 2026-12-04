class_name RoomMarkings
extends Node2D
## Painted deck lines and physical channels derived from actual room surfaces.
## This layer is cosmetic. Every path is clipped at the room boundary.

const BAY := Color("#dcbc6887")
const SERVICE := Color("#a0b7c37a")
const PLATFORM := Color("#ebc875aa")
const CYAN := Color("#87c8d694")
const DRAIN := Color("#0c151bbd")
const CHANNEL := Color("#849eab69")
const CELL := 32.0

# Only natural surface treatments from the legacy 4x4 sheets. No runes, rings,
# compass marks, circuitry glyphs, calligraphy or repeated painted symbols.
const MATERIALS := [
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 8, 2, 1, 0, 13, 14, 3],
	[1, 1, 1, 1, 4, 14, 1, 1, 1, 14, 1, 13, 1, 1, 14, 13],
	[3, 9, 7, 3, 9, 7, 9, 8, 8, 12, 10, 7, 9, 12, 14, 7],
	[7, 1, 10, 13, 12, 13, 12, 7, 13, 1, 7, 1, 12, 13, 10, 8],
	[], # SpaceX is drawn with continuous geometric deck markings.
	[3, 1, 4, 5, 10, 6, 9, 1, 2, 7, 8, 12, 9, 10, 13, 15],
	[11, 7, 5, 4, 8, 10, 6, 13, 7, 14, 9, 1, 4, 3, 2, 15],
	[4, 8, 11, 5, 13, 8, 14, 10, 15, 8, 12, 6, 3, 9, 11, 13],
]

var _map: DungeonMap
var _paths: Array[Dictionary] = []


static func material_index(biome: int, room_kind: int) -> int:
	if biome < 0 or biome >= MATERIALS.size() or room_kind < 0 or room_kind >= MATERIALS[biome].size():
		return -1
	return MATERIALS[biome][room_kind]


func setup(map: DungeonMap) -> void:
	_map = map
	_paths.clear()
	for object in _map.objects:
		var r := object.room_index
		if r < 0 or r >= _map.room_bounds.size():
			continue
		var b := _map.room_bounds[r]
		var at := (Vector2(object.footprint.position) + Vector2(object.footprint.size) * 0.5) * CELL
		match _map.biome:
			RoomCatalog.Biome.STARTER:
				if object.kind == 9:
					_channel(r, b, at, DRAIN)
			RoomCatalog.Biome.SALT:
				if object.kind == 14:
					_channel(r, b, at, DRAIN)
			RoomCatalog.Biome.ARCHIVE:
				if object.kind == 10:
					_channel(r, b, at, DRAIN)
			RoomCatalog.Biome.COPPER:
				match object.kind:
					0, 1, 7, 10:
						_channel(r, b, at, DRAIN)
					4, 12:
						_long_line(r, b, -(CELL * 1.15), BAY, 1.7)
						_long_line(r, b, CELL * 1.15, BAY, 1.7)
					_:
						pass
			RoomCatalog.Biome.SPACEX:
				_space_markings(object, at, b)
	queue_redraw()


func _space_markings(object: FieldObject, at: Vector2, bounds: Rect2i) -> void:
	var r := object.room_index
	match object.kind:
		0:
			_landing_ring(r, at)
		1, 4, 8:
			_long_line(r, bounds, -CELL * 1.2, BAY, 2.0)
			_long_line(r, bounds, CELL * 1.2, BAY, 2.0)
		6, 7:
			_service_bay(r, at, Vector2(49.0, 33.0) if object.kind == 6 else Vector2(37.0, 26.0))
		9:
			# Platform follows the actual vehicle rather than stamping arrows.
			var limits := Rect2(Vector2(bounds.position) * CELL, Vector2(bounds.size) * CELL)
			var left := limits.position.x + 8.0
			var right := limits.end.x - 8.0
			var line_y := at.y - 28.0
			_segment(r, Vector2(left, line_y), Vector2(right, line_y), PLATFORM, 3.0)
			_segment(r, Vector2(left, line_y - 6.0), Vector2(right, line_y - 6.0), SERVICE, 1.5)
		5, 11:
			_channel(r, bounds, at, Color("#0b1720ce"))
		15:
			_service_bay(r, at, Vector2(40.0, 28.0), SERVICE)
		_:
			pass


func _inside_room(world_pixel: Vector2, room_index: int) -> bool:
	var cell := Vector2i((world_pixel / CELL).floor())
	return _map.is_surface(cell) and _map.room_index_at.get(cell, -1) == room_index


func _ring_points(at: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(97):
		pts.append(at + Vector2.from_angle(float(i) * TAU / 96.0) * radius)
	return pts


func _landing_ring(index: int, at: Vector2) -> void:
	# Leave discernible pavement around the physical capsule. If a tight room
	# can't contain the ring, retain its small flush bay instead of clipping it.
	for radius: float in [104.0, 86.0, 70.0, 57.0]:
		var points := _ring_points(at, radius)
		var fits := true
		for point in points:
			if not _inside_room(point + (point - at).normalized() * 3.0, index):
				fits = false
				break
		if fits:
			_paths.append({"points": points, "color": CYAN, "width": 2.6})
			return
	_service_bay(index, at, Vector2(39.0, 29.0), CYAN)


func _service_bay(index: int, at: Vector2, half: Vector2, tint: Color = BAY) -> void:
	# Three continuous sides; the open side is the direction a vehicle enters.
	var p := PackedVector2Array([
		at + Vector2(-half.x, -half.y), at + Vector2(half.x, -half.y),
		at + Vector2(half.x, half.y), at + Vector2(-half.x, half.y),
	])
	for i in range(1, p.size()):
		_segment(index, p[i - 1], p[i], tint, 2.0)


func _channel(index: int, b: Rect2i, at: Vector2, tint: Color) -> void:
	var limits := Rect2(Vector2(b.position) * CELL, Vector2(b.size) * CELL)
	var a: Vector2
	var end: Vector2
	var rim: Vector2
	if b.size.x >= b.size.y:
		a = Vector2(limits.position.x + 8.0, at.y + CELL)
		end = Vector2(limits.end.x - 8.0, a.y)
		rim = Vector2(0, -3.1)
	else:
		a = Vector2(at.x + CELL, limits.position.y + 8.0)
		end = Vector2(a.x, limits.end.y - 8.0)
		rim = Vector2(-3.1, 0)
	_segment(index, a, end, tint, 7.0)
	_segment(index, a + rim, end + rim, CHANNEL, 1.0)


func _long_line(index: int, b: Rect2i, offset: float, tint: Color, width: float) -> void:
	var limits := Rect2(Vector2(b.position) * CELL, Vector2(b.size) * CELL)
	var center := limits.get_center()
	if b.size.x >= b.size.y:
		_segment(index, Vector2(limits.position.x + 10.0, center.y + offset),
			Vector2(limits.end.x - 10.0, center.y + offset), tint, width)
	else:
		_segment(index, Vector2(center.x + offset, limits.position.y + 10.0),
			Vector2(center.x + offset, limits.end.y - 10.0), tint, width)


func _segment(index: int, start: Vector2, finish: Vector2, tint: Color, width: float) -> void:
	var distance := start.distance_to(finish)
	if distance < 1.0:
		return
	var steps := ceili(distance / 3.0)
	var norm := (finish - start).orthogonal().normalized() * (width * 0.5 + 0.8)
	var first := Vector2.INF
	var last := Vector2.INF
	for step in range(steps + 1):
		var p := start.lerp(finish, float(step) / float(steps))
		if _inside_room(p + norm, index) and _inside_room(p - norm, index):
			if first == Vector2.INF:
				first = p
			last = p
		elif first != Vector2.INF:
			_save_segment(first, last, tint, width)
			first = Vector2.INF
	if first != Vector2.INF:
		_save_segment(first, last, tint, width)


func _save_segment(a: Vector2, b: Vector2, tint: Color, width: float) -> void:
	if a.distance_squared_to(b) >= 16.0:
		_paths.append({"points": PackedVector2Array([a, b]), "color": tint, "width": width})


func _draw() -> void:
	for path in _paths:
		draw_polyline(path["points"], path["color"], path["width"], true)
