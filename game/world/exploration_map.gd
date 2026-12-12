class_name ExplorationMap
extends RefCounted

const NAMES: PackedStringArray = [
	"Старая застава", "Соляная крипта", "Корневой архив", "Медный лабиринт", "SpaceX: Орбита × Земля", "Бобры: Подплотье", "Лесорубы: Вырубка", "Изгои: Гнилая мгла",
]
const KEYS: PackedStringArray = RoomCatalog.KEYS
const INVALID := Vector2i(-1, -1)

# Hand-laid sample floors. Isolated from the seeded run and its combat state.
static func build(biome: int) -> DungeonMap:
	if biome >= RoomCatalog.Biome.SPACEX:
		return RoomDungeon.generate(biome, 1, 20261204, true)
	var map := DungeonMap.new(Vector2i(23, 24))
	var rooms: Array[Rect2i] = []
	var passages: Array[PackedVector2Array] = []
	match biome:
		0:
			rooms = [Rect2i(2, 4, 6, 6), Rect2i(9, 8, 5, 6), Rect2i(16, 5, 4, 5),
				Rect2i(4, 16, 6, 5), Rect2i(15, 16, 5, 4)]
			passages = [
				PackedVector2Array([Vector2(7, 7), Vector2(11, 7), Vector2(11, 8)]),
				PackedVector2Array([Vector2(13, 10), Vector2(17, 10), Vector2(17, 9)]),
				PackedVector2Array([Vector2(11, 13), Vector2(11, 18), Vector2(9, 18)]),
				PackedVector2Array([Vector2(11, 17), Vector2(15, 17)]),
			]
			map.start = Vector2i(4, 6)
			map.exit = Vector2i(18, 18)
		1:
			rooms = [Rect2i(8, 3, 7, 5), Rect2i(2, 8, 6, 7), Rect2i(16, 8, 5, 7),
				Rect2i(9, 10, 5, 5), Rect2i(6, 18, 11, 4)]
			passages = [
				PackedVector2Array([Vector2(11, 7), Vector2(11, 18)]),
				PackedVector2Array([Vector2(7, 12), Vector2(16, 12)]),
			]
			map.start = Vector2i(11, 12)
			map.exit = Vector2i(11, 4)
		2:
			rooms = [Rect2i(2, 3, 7, 6), Rect2i(14, 3, 7, 6), Rect2i(2, 12, 6, 7),
				Rect2i(15, 12, 6, 7), Rect2i(9, 17, 5, 5)]
			passages = [
				PackedVector2Array([Vector2(11, 5), Vector2(11, 17)]),
				PackedVector2Array([Vector2(8, 6), Vector2(14, 6)]),
				PackedVector2Array([Vector2(7, 15), Vector2(15, 15)]),
			]
			map.start = Vector2i(11, 20)
			map.exit = Vector2i(18, 5)
		3:
			rooms = [Rect2i(2, 6, 5, 10), Rect2i(9, 3, 5, 5), Rect2i(8, 9, 7, 5),
				Rect2i(16, 5, 5, 5), Rect2i(16, 15, 5, 6), Rect2i(8, 18, 6, 4)]
			passages = [
				PackedVector2Array([Vector2(6, 10), Vector2(8, 10)]),
				PackedVector2Array([Vector2(11, 7), Vector2(11, 18)]),
				PackedVector2Array([Vector2(14, 11), Vector2(18, 11), Vector2(18, 9)]),
				PackedVector2Array([Vector2(18, 11), Vector2(18, 15)]),
			]
			map.start = Vector2i(10, 19)
			map.exit = Vector2i(11, 4)
	for room in rooms:
		map.rooms.append(room.position + room.size / 2)
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				map.carve(Vector2i(x, y))
	for points in passages:
		for i in range(1, points.size()):
			var cell := Vector2i(points[i - 1])
			var end := Vector2i(points[i])
			var step := (end - cell).sign()
			while cell != end:
				map.carve(cell)
				cell += step
			map.carve(end)
	return map


# A living enemy can be picked explicitly for an encounter, but not walked through.
static func route(world: WorldState, target: Vector2i) -> Array[Vector2i]:
	# A gateway is only entered when picked as the destination, never as an
	# intermediate tile. It remains free terrain beside a diagonal.
	return path(world.map, world.player.cell, target, world.traversal_occupancy(), true, world.map.portals)


# Mobile taps plan only over explored cells, and don't route around
# invisible actors as if the player already knew where they stood.
static func charted_route(world: WorldState, target: Vector2i) -> Array[Vector2i]:
	if world.global_map == null:
		return route(world, target)
	var spotted := {}
	if world.map.mentor_cell != INVALID:
		spotted[world.map.mentor_cell] = true
		if target == world.map.mentor_cell:
			return []
	for enemy in world.enemies:
		if enemy.hp > 0 and world.visible_cells().has(enemy.cell):
			spotted[enemy.cell] = true
	return path(world.map, world.player.cell, target, spotted, true, world.map.portals, world.explored_cells())


# Find a legal interaction tile, not the resident's occupied tile. Only
# currently visible actors are considered for planning; movement still checks
# the authoritative blockers before each committed step.
static func resident_route(world: WorldState, target: Vector2i, mentor: bool) -> Array[Vector2i]:
	var sector := world.map
	var visible := world.visible_cells()
	var occupied := {target: true}
	for enemy in world.enemies:
		if enemy.hp <= 0:
			continue
		for tile in enemy.occupied_cells():
			if world.global_map == null or visible.has(tile):
				occupied[tile] = true
	if sector.is_floor(sector.mentor_cell):
		occupied[sector.mentor_cell] = true
	var gates := {sector.exit: true}
	for gate: Vector2i in sector.portals:
		gates[gate] = true
	var knowledge: Variant = world.explored_cells() if world.global_map != null else null
	var directions := DungeonMap.DIRECTIONS if mentor else DungeonMap.MOVE_DIRECTIONS
	var goals := {}
	for side: Vector2i in directions:
		var candidate := target + side
		if occupied.has(candidate) or gates.has(candidate) or not sector.can_step(candidate, target, occupied, true):
			continue
		goals[candidate] = true
	return _path_to_any(sector, world.player.cell, goals, occupied, false, gates, knowledge)


# Each permitted step consumes one turn, diagonal or cardinal. Stable
# direction order breaks ties; either type can be selected in a shortest route.
static func path(map: DungeonMap, start: Vector2i, target: Vector2i, occupied: Dictionary = {},
		allow_occupied_goal := false, forbidden_intermediate: Dictionary = {}, knowledge: Variant = null) -> Array[Vector2i]:
	if not map.is_floor(target):
		return []
	return _path_to_any(map, start, {target: true}, occupied, allow_occupied_goal, forbidden_intermediate, knowledge)


static func _path_to_any(map: DungeonMap, start: Vector2i, goals: Dictionary, occupied: Dictionary,
		allow_occupied_goal: bool, forbidden_intermediate: Dictionary, knowledge: Variant) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if goals.is_empty() or goals.has(start):
		return result
	var parent: Dictionary = {start: INVALID}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for dir in DungeonMap.MOVE_DIRECTIONS:
			var next := cell + dir
			if parent.has(next):
				continue
			if knowledge != null:
				if not knowledge.has(next):
					continue
				if dir.x != 0 and dir.y != 0 and (not knowledge.has(cell + Vector2i(dir.x, 0))
						or not knowledge.has(cell + Vector2i(0, dir.y))):
					continue
			var goal := goals.has(next)
			if not goal and forbidden_intermediate.has(next):
				continue
			if not map.can_step(cell, next, occupied, allow_occupied_goal and goal):
				continue
			parent[next] = cell
			if goal:
				var step := next
				while step != start:
					result.append(step)
					step = parent[step]
				result.reverse()
				return result
			queue.append(next)
	return result
