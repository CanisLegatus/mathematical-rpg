class_name DistrictRoutines
extends RefCounted
## Ordinary movement is stricter than pursuit, alarm and reinforcements.
## No path cache is required in a save: goal rotation depends on the world clock.

const INVALID := Vector2i(-1, -1)
const CIVIL := ["homes", "market", "library", "road", "convoy"]
const WATCH := ["military", "homes", "market", "library", "road", "convoy", "cistern"]
const SKELETON := ["waste", "ruins", "catacombs", "crypt"]
const RAT := ["waste", "ruins", "catacombs", "crypt", "pasture", "cistern"]
const DROWNED := ["waste", "ruins", "catacombs"]
const SEARCH_LIMIT := 1600
const ROUTE := &"district_routine"
const RETRY_DELAY := 7


static func habitat(kind: int) -> Array:
	match kind:
		EnemyProfile.Kind.RAT: return RAT
		EnemyProfile.Kind.DROWNED: return DROWNED
		_: return SKELETON


static func footprint_allowed(map: DungeonMap, position: Vector2i, extent: int, zone_types: Array) -> bool:
	if map.district_type.is_empty():
		return true
	for y in range(extent):
		for x in range(extent):
			if map.district_at.get(position + Vector2i(x, y), "") not in zone_types:
				return false
	return true


static func step_allowed(map: DungeonMap, start: Vector2i, finish: Vector2i,
		extent: int, zone_types: Array, occupied: Dictionary) -> bool:
	if not EnemyFieldGeometry.can_step(map, start, finish, extent, occupied):
		return false
	if not footprint_allowed(map, finish, extent, zone_types):
		return false
	var delta := finish - start
	return delta.x == 0 or delta.y == 0 or (footprint_allowed(map, start + Vector2i(delta.x, 0), extent, zone_types)
		and footprint_allowed(map, start + Vector2i(0, delta.y), extent, zone_types))


static func home_step(map: DungeonMap, actor: EnemyState, occupied: Dictionary,
		zone_types: Array, may_open: bool) -> Vector2i:
	if footprint_allowed(map, actor.cell, actor.field_footprint(), zone_types):
		return actor.cell
	# Combat may leave a body outside its ordinary habitat. Return to the
	# nearest reachable habitat, using unrestricted paths only on the way back.
	var route := _route(map, actor, occupied, zone_types, {}, true, may_open)
	return actor.cell if route.is_empty() else route[0]


static func routine_step(world: WorldState, actor: EnemyState, occupied: Dictionary) -> Vector2i:
	var map := world.map
	if actor.is_shopkeeper():
		return actor.cell # the shop has the existing bounds-based routine
	var watch := OutpostPopulation.is_watch(actor)
	var types := WATCH if watch else CIVIL
	if not footprint_allowed(map, actor.cell, 1, types):
		return home_step(map, actor, occupied, types, true)
	var destinations: Array[Vector2i] = []
	for kind: String in (["military", "military", "market", "convoy", "road"] if watch else ["homes", "homes", "market", "library", "convoy"]):
		for point: Vector2i in map.district_anchors.get(kind, []):
			destinations.append(point)
	if destinations.is_empty():
		return actor.cell
	@warning_ignore("integer_division")
	var phase := (map.patrol_turns + (0 if watch else actor.outpost_squad * 5)) / 44
	var index := posmod(hash([world.seed_value, world.coordinates, actor.outpost_squad, phase]), destinations.size())
	var selected := destinations[index]
	if actor.cell.distance_squared_to(selected) <= 1:
		return actor.cell
	var goals: Dictionary[Vector2i, bool] = {}
	for shift: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var tile := selected + shift
		if not occupied.has(tile) and footprint_allowed(map, tile, 1, types):
			goals[tile] = true
	var route_state: Dictionary = actor.get_meta(ROUTE, {})
	var planned: Array[Vector2i] = []
	if route_state.get("goal") == selected:
		planned.assign(route_state.get("steps", []))
		if not planned.is_empty() and planned[0] == actor.cell:
			planned.pop_front()
		if not planned.is_empty() and not _available(map, actor.cell, planned[0], occupied):
			planned.clear()
			route_state["retry_at"] = map.patrol_turns + 1
	if planned.is_empty() and map.patrol_turns >= int(route_state.get("retry_at", 0)):
		if not goals.has(actor.cell):
			planned = _route(map, actor, occupied, types, goals, false, true)
		route_state["retry_at"] = map.patrol_turns + RETRY_DELAY if planned.is_empty() else 0
	route_state["goal"] = selected
	route_state["steps"] = planned
	actor.set_meta(ROUTE, route_state)
	if planned.is_empty() and not goals.has(actor.cell):
		# If the regional anchor is behind a hostile/blocked passage, patrol
		# the connected local streets without punching a hole in permissions.
		var best := actor.cell
		var heading := DungeonMap.DIRECTIONS[posmod(index + map.patrol_turns, 4)]
		for shift: Vector2i in [actor.patrol_heading, heading, DungeonMap.DIRECTIONS[(index + 2) % 4]]:
			if shift == Vector2i.ZERO or map.portals.has(actor.cell + shift) or actor.cell + shift == map.exit:
				continue
			if step_allowed(map, actor.cell, actor.cell + shift, 1, types, occupied):
				best = actor.cell + shift
				break
		return best
	return actor.cell if planned.is_empty() else planned[0]


static func _available(map: DungeonMap, origin: Vector2i, next: Vector2i, occupied: Dictionary) -> bool:
	if not DungeonMap.DIRECTIONS.has(next - origin) or occupied.has(next):
		return false
	var door := map.door_at(next)
	return map.can_step(origin, next, occupied) or (door != null and door.allows(DungeonDoor.Action.OPEN))


static func _route(map: DungeonMap, actor: EnemyState, occupied: Dictionary, types: Array,
		goals: Dictionary, returning: bool, may_open: bool) -> Array[Vector2i]:
	var origin := actor.cell
	var extent := actor.field_footprint()
	var direction_count := DungeonMap.DIRECTIONS if may_open else DungeonMap.MOVE_DIRECTIONS
	var queue: Array[Vector2i] = [origin]
	var previous: Dictionary[Vector2i, Vector2i] = {origin: origin}
	var head := 0
	var blockers := occupied.duplicate() if extent > 1 else occupied
	if extent > 1:
		for tile in actor.occupied_cells():
			blockers.erase(tile)
	while head < queue.size() and head < SEARCH_LIMIT:
		var tile := queue[head]
		head += 1
		for delta: Vector2i in direction_count:
			var next := tile + delta
			if previous.has(next) or map.portals.has(next) or next == map.exit:
				continue
			var allowed := footprint_allowed(map, next, extent, types)
			if not returning and not allowed:
				continue
			var door := map.door_at(next) if may_open and extent == 1 else null
			var openable := door != null and door.allows(DungeonDoor.Action.OPEN) and not blockers.has(next)
			if not openable and not (EnemyFieldGeometry.can_step(map, tile, next, extent, blockers) if returning
					else step_allowed(map, tile, next, extent, types, blockers)):
				continue
			previous[next] = tile
			if (returning and allowed) or goals.has(next):
				var steps: Array[Vector2i] = [next]
				var from := tile
				while from != origin:
					steps.append(from)
					from = previous[from]
				steps.reverse()
				return steps
			queue.append(next)
	return []
