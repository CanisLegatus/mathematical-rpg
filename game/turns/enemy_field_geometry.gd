class_name EnemyFieldGeometry
extends RefCounted
## Footprints are anchored at their top-left tile. Diagonal motion performs
## both cardinal sweeps so a large body never clips the inner corner of a wall.

static func cells(anchor: Vector2i, extent: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(extent):
		for x in range(extent):
			result.append(anchor + Vector2i(x, y))
	return result


static func may_occupy(map: DungeonMap, anchor: Vector2i, extent: int, occupied: Dictionary,
		ignore := Rect2i(), allow := Vector2i(-1, -1)) -> bool:
	for tile in cells(anchor, extent):
		if not map.is_floor(tile) or (occupied.has(tile) and tile != allow and not ignore.has_point(tile)):
			return false
		if extent > 1 and (map.portals.has(tile) or tile == map.exit):
			return false
	return true


static func can_step(map: DungeonMap, origin: Vector2i, destination: Vector2i, extent: int,
		occupied: Dictionary, allow := Vector2i(-1, -1)) -> bool:
	if extent == 1:
		return map.can_step(origin, destination, occupied, destination == allow)
	var delta := destination - origin
	if not DungeonMap.MOVE_DIRECTIONS.has(delta):
		return false
	var body := Rect2i(origin, Vector2i(extent, extent))
	if not may_occupy(map, destination, extent, occupied, body, allow):
		return false
	return delta.x == 0 or delta.y == 0 or (
		may_occupy(map, origin + Vector2i(delta.x, 0), extent, occupied, body, allow)
		and may_occupy(map, origin + Vector2i(0, delta.y), extent, occupied, body, allow))


static func contact_direction(map: DungeonMap, body: Vector2i, extent: int, target: Vector2i,
		occupied: Dictionary) -> Vector2i:
	if Rect2i(body, Vector2i(extent, extent)).has_point(target):
		return Vector2i.ZERO
	if extent == 1:
		return target - body if map.can_step(body, target, occupied, true) else Vector2i.ZERO
	# Clamping to the nearest body tile distinguishes a front-edge hit
	# from a corner hit. The full swept body must fit behind that hit.
	var nearest := target.clamp(body, body + Vector2i.ONE * (extent - 1))
	var step := (target - nearest).sign()
	if (target - nearest).length_squared() > 2:
		return Vector2i.ZERO
	if can_step(map, body, body + step, extent, occupied, target):
		return step
	# Tangential contact still permits an ordinary melee interaction even
	# if the body cannot follow the victim through a narrow doorway.
	for tile in cells(body, extent):
		if map.can_step(tile, target, occupied, true):
			return target - tile
	return Vector2i.ZERO


static func nearest_tile(actor: EnemyState, toward: Vector2i) -> Vector2i:
	return toward.clamp(actor.cell, actor.cell + Vector2i.ONE * (actor.field_footprint() - 1))
