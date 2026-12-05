class_name FieldAggro
extends RefCounted
## Faction-agnostic recruitment of a visible target. Distance is a walkable
## route to striking range, not coordinate distance or the player's fog.

const EXPLORERS := &"explorers"
const MARAUDERS := &"marauders"
const ROUTE_LIMIT := 15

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


static func pick(world: WorldState, origin: Vector2i, faction: StringName, sight: int,
		candidates: Array[Target], occupied: Dictionary, preferred := 0) -> Choice:
	var sector := world.map
	if not sector.is_floor(origin):
		return null
	var visible: Array[Target] = []
	for candidate in candidates:
		var delta := (candidate.cell - origin).abs()
		if candidate.cell != origin and maxi(delta.x, delta.y) <= sight \
				and hostile(sector.field_hostilities, faction, candidate.faction) \
				and sector.is_floor(candidate.cell) and world._visible_from(origin, candidate.cell):
			visible.append(candidate)
	if visible.is_empty():
		return null
	var blockers := occupied.duplicate()
	blockers.erase(origin)
	for candidate in visible:
		blockers[candidate.cell] = true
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
			if not sector.can_step(tile, candidate.cell, blockers, true):
				continue
			if best == null or candidate.id == preferred and best.target.id != preferred:
				best = Choice.new(candidate, first[tile], cost)
		if best != null or cost >= ROUTE_LIMIT:
			continue
		for delta in DungeonMap.MOVE_DIRECTIONS:
			var next := tile + delta
			if depth.has(next) or sector.portals.has(next) or next == sector.exit or not sector.can_step(tile, next, blockers):
				continue
			depth[next] = cost + 1
			first[next] = next if cost == 0 else first[tile]
			queue.append(next)
	return best
