class_name FieldAggro
extends RefCounted
## Faction-agnostic recruitment of a visible target. Distance is a walkable
## route to striking range, not coordinate distance or the player's fog.

const EXPLORERS := &"explorers"
const MARAUDERS := &"marauders"
const ROUTE_LIMIT := 15
const TRAIL_TURNS := 28

class Target:
	var id: int
	var cell: Vector2i
	var faction: StringName
	var body: Variant

	func _init(key: int, position: Vector2i, allegiance: StringName, actor: Variant = null) -> void:
		id = key
		cell = position
		faction = allegiance
		body = actor


class Choice:
	var target: Target
	var step: Vector2i
	var distance: int

	func _init(candidate: Target, first_step: Vector2i, cost: int) -> void:
		target = candidate
		step = first_step
		distance = cost


static func hostile(relations: Dictionary, source: StringName, target: StringName) -> bool:
	return source != target and target in relations.get(source, [])


static func _target_tiles(target: Target) -> Array[Vector2i]:
	if target.body is EnemyState:
		return target.body.occupied_cells()
	return [target.cell]


static func can_contact(map: DungeonMap, origin: Vector2i, extent: int, target: Target, occupied: Dictionary) -> bool:
	for tile in _target_tiles(target):
		if EnemyFieldGeometry.contact_direction(map, origin, extent, tile, occupied) != Vector2i.ZERO:
			return true
	return false


static func can_see(world: WorldState, origin: Vector2i, extent: int, target: Target, sight: int) -> bool:
	for aim in _target_tiles(target):
		var source := aim.clamp(origin, origin + Vector2i.ONE * (extent - 1))
		var delta := (aim - source).abs()
		if aim != source and maxi(delta.x, delta.y) <= sight and world.map.is_floor(aim) and world._visible_from(source, aim):
			return true
	return false


static func pick(world: WorldState, origin: Vector2i, faction: StringName, sight: int,
		candidates: Array[Target], occupied: Dictionary, preferred := 0, extent := 1) -> Choice:
	var sector := world.map
	if not sector.is_floor(origin):
		return null
	var visible: Array[Target] = []
	for candidate in candidates:
		if not hostile(sector.field_hostilities, faction, candidate.faction):
			continue
		if can_see(world, origin, extent, candidate, sight):
			visible.append(candidate)
	if visible.is_empty():
		return null
	var blockers := occupied.duplicate()
	for here in EnemyFieldGeometry.cells(origin, extent):
		blockers.erase(here)
	for candidate in visible:
		for tile in _target_tiles(candidate):
			blockers[tile] = true
	var directions := DungeonMap.MOVE_DIRECTIONS
	if extent > 1:
		directions = directions.duplicate()
		var aim := visible[0].cell
		for candidate in visible:
			if candidate.id == preferred:
				aim = candidate.cell
				break
			if candidate.cell.distance_squared_to(origin) < aim.distance_squared_to(origin):
				aim = candidate.cell
		# Equal length routes prefer running towards the target instead of a
		# sideways jog just because a cardinal direction was enumerated first.
		var delta := (Vector2(aim - origin) - Vector2.ONE * (float(extent - 1) * 0.5)).normalized()
		directions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).normalized().dot(delta) > Vector2(b).normalized().dot(delta))
	# Breadth-first to the first reachable striking ring. Check every equal
	# distance candidate before committing; keep the old focus on a tie.
	var queue: Array[Vector2i] = [origin]
	var depth: Dictionary[Vector2i, int] = {origin: 0}
	var first: Dictionary[Vector2i, Vector2i] = {origin: origin}
	var head := 0
	var best: Choice
	while head < queue.size():
		var tile := queue[head]
		head += 1
		var cost := depth[tile]
		if best != null and cost > best.distance:
			break
		for candidate in visible:
			if not can_contact(sector, tile, extent, candidate, blockers):
				continue
			if best == null or candidate.id == preferred and best.target.id != preferred:
				best = Choice.new(candidate, first[tile], cost)
		if best != null or cost >= ROUTE_LIMIT:
			continue
		for delta in directions:
			var next := tile + delta
			if depth.has(next) or sector.portals.has(next) or next == sector.exit \
					or not EnemyFieldGeometry.can_step(sector, tile, next, extent, blockers):
				continue
			depth[next] = cost + 1
			first[next] = next if cost == 0 else first[tile]
			queue.append(next)
	return best


## Record only observed positions. Once a search starts, patrol_target remains
## the actual last sighting, never a guess or the hidden quarry's current cell.
static func observe(actor: EnemyState, focus: int, sighting: Vector2i) -> void:
	if actor.field_focus != focus or actor.patrol_memory <= 0 or actor.trail_searching:
		actor.trail_heading = Vector2i.ZERO
	elif actor.patrol_target != sighting:
		actor.trail_heading = (sighting - actor.patrol_target).sign()
	actor.field_focus = focus
	actor.patrol_target = sighting
	actor.patrol_memory = TRAIL_TURNS
	actor.trail_searching = false


static func forget(actor: EnemyState) -> void:
	actor.field_focus = 0
	actor.patrol_memory = 0
	actor.patrol_target = Vector2i(-1, -1)
	actor.trail_heading = Vector2i.ZERO
	actor.trail_searching = false


## Once per world turn, not once per step of a fast actor.
static func age_trail(actor: EnemyState) -> bool:
	if actor.patrol_memory <= 1:
		forget(actor)
		return false
	actor.patrol_memory -= 1
	return true


## At the last sighting continue the observed motion, falling back to the
## approach vector. Follow bends by choosing the smallest legal turn.
static func search_step(map: DungeonMap, actor: EnemyState, occupied: Dictionary) -> Vector2i:
	actor.trail_searching = true
	var heading := actor.trail_heading if actor.trail_heading != Vector2i.ZERO else actor.patrol_heading
	var best := actor.cell
	var alignment := -INF
	for direction in DungeonMap.MOVE_DIRECTIONS:
		var next := actor.cell + direction
		var score := Vector2(heading).dot(Vector2(direction).normalized())
		if score <= alignment or map.portals.has(next) or next == map.exit:
			continue
		if EnemyFieldGeometry.can_step(map, actor.cell, next, actor.field_footprint(), occupied):
			best = next
			alignment = score
	if best != actor.cell:
		actor.trail_heading = best - actor.cell
	return best
