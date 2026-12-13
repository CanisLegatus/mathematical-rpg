class_name MentorHome
extends RefCounted
## A small, independently seeded annex carved off the existing start network.
## Rooms, furniture, door and routine use the normal field grid.

enum Room { HALL, BEDROOM, KITCHEN, TOILET, LOUNGE }

const ABSENT := Vector2i(-1, -1)
const ROUTINE: Array[int] = [FieldObject.HOME_STOVE, FieldObject.HOME_LATRINE,
	FieldObject.HOME_DESK, FieldObject.HOME_BED, FieldObject.HOME_BOOKSHELF]
const DWELL: Array[int] = [5, 2, 6, 9, 4]
const SETS := {
	Room.BEDROOM: [FieldObject.HOME_BED, FieldObject.HOME_BOOKSHELF],
	Room.KITCHEN: [FieldObject.HOME_STOVE, FieldObject.HOME_PREP_TABLE],
	Room.TOILET: [FieldObject.HOME_LATRINE],
	Room.LOUNGE: [FieldObject.HOME_DESK, FieldObject.HOME_CHAIR, FieldObject.HOME_BENCH],
}


static func install(map: DungeonMap, seed: int) -> Dictionary[Vector2i, bool]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x4ee91635
	var width := rng.randi_range(9, 12)
	var height := rng.randi_range(9, 12)
	var hall := rng.randi_range(4, height - 5)
	var dimensions := Vector2i(width, height)
	var gate_clearance: Dictionary[Vector2i, bool] = {}
	for gate in map.portals:
		gate_clearance[gate] = true
		for dir in DungeonMap.DIRECTIONS:
			gate_clearance[gate + dir] = true
	var site := _find_site(map, dimensions, hall, rng, gate_clearance)
	if site.is_empty() or int(site.get("travel", 0)) > 12:
		var bent := _rock_site(map, dimensions, hall, int(site.get("travel", 100000)), gate_clearance)
		if not bent.is_empty():
			site = bent
	assert(not site.is_empty(), "A generated starting floor has an exterior.")
	if site.has("size"):
		_grow(map, site["size"])
	map.mentor_home_connector.assign(site["branch"])
	for tile in map.mentor_home_connector:
		map.carve(tile)

	var origin: Vector2i = site["origin"]
	var forward: Vector2i = site["forward"]
	var side := Vector2i(-forward.y, forward.x)
	var door: Vector2i = site["link"]
	map.add_door(DungeonDoor.new(door, forward))
	var paint: Dictionary[Vector2i, int] = {}
	for x in range(width):
		var tile := _tile(origin, forward, side, Vector2i(x, hall))
		map.carve(tile)
		paint[tile] = Room.HALL
	map.mentor_home_entry = door
	map.mentor_home_foyer = door + forward

	# Two wings share a straight hall, but independent split, dimensions and
	# door positions make the rooms vary rather than rotate a single stamp.
	var lounge := rng.randf() < 0.62
	var single_side := -1 if lounge else rng.randi_range(0, 1)
	var room_kinds: Array[int] = [Room.BEDROOM, Room.KITCHEN, Room.TOILET]
	if lounge:
		room_kinds.append(Room.LOUNGE)
	for i in range(room_kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value := room_kinds[i]
		room_kinds[i] = room_kinds[j]
		room_kinds[j] = value
	for wing in range(2):
		var y := 0 if wing == 0 else hall + 2
		var deep := hall - 1 if wing == 0 else height - y
		var split := rng.randi_range(3, width - 4)
		var spans: Array[Vector2i] = [Vector2i(0, width)]
		if single_side != wing:
			spans.assign([Vector2i(0, split), Vector2i(split + 1, width - split - 1)])
		for span in spans:
			var kind: int = room_kinds.pop_back()
			var bounds := Rect2i(Vector2i(span.x, y), Vector2i(span.y, deep))
			_build_room(map, paint, bounds, hall, wing, kind, origin, forward, side, rng)
	map.mentor_home_floor = paint
	var route: Dictionary[Vector2i, bool] = {}
	var distance := map.distances(map.start)
	var cell := map.mentor_home_foyer
	while cell != map.start:
		route[cell] = true
		var reached := false
		for dir in DungeonMap.DIRECTIONS:
			var next := cell + dir
			if map.is_floor(next) and distance[map.index(next)] == distance[map.index(cell)] - 1:
				cell = next
				reached = true
				break
		if not reached:
			break
	return route


static func _build_room(map: DungeonMap, paint: Dictionary[Vector2i, int], local: Rect2i,
		hall: int, wing: int, purpose: int, origin: Vector2i, forward: Vector2i,
		side: Vector2i, rng: RandomNumberGenerator) -> void:
	var corridor_edge := local.end.y - 1 if wing == 0 else local.position.y
	var outside_edge := local.position.y if wing == 0 else local.end.y - 1
	var jamb := rng.randi_range(local.position.x + 1, local.end.x - 2)
	var trim_left := rng.randf() < 0.43
	var trim_right := rng.randf() < 0.43
	var cells: Dictionary[Vector2i, bool] = {}
	var candidates: Array[Vector2i] = []
	for y in range(local.position.y, local.end.y):
		for x in range(local.position.x, local.end.x):
			if y == outside_edge and ((trim_left and x == local.position.x) or (trim_right and x == local.end.x - 1)):
				continue
			var tile := _tile(origin, forward, side, Vector2i(x, y))
			map.carve(tile)
			paint[tile] = purpose
			cells[tile] = true
			if y == outside_edge or ((x == local.position.x or x == local.end.x - 1) and y != corridor_edge):
				candidates.append(tile)
	var threshold := _tile(origin, forward, side, Vector2i(jamb, hall + (-1 if wing == 0 else 1)))
	map.carve(threshold)
	paint[threshold] = Room.HALL
	var entrance := _tile(origin, forward, side, Vector2i(jamb, corridor_edge))
	var furnishing: Array = SETS[purpose]
	for item: int in furnishing:
		var installed := false
		for attempt in range(candidates.size()):
			var index := rng.randi_range(0, candidates.size() - 1)
			var tile: Vector2i = candidates.pop_at(index)
			if not _circulates(map, cells, entrance, tile):
				continue
			map.add_object(FieldObject.new(map.biome, -1, item, Rect2i(tile, Vector2i.ONE)))
			installed = true
			break
		# A 3×3 room with both outside corners cut can run out of edge
		# candidates. Retry every remaining free cell before giving up.
		if not installed:
			for tile in cells:
				if tile != entrance and map.is_floor(tile) and _circulates(map, cells, entrance, tile):
					map.add_object(FieldObject.new(map.biome, -1, item, Rect2i(tile, Vector2i.ONE)))
					break


static func _circulates(map: DungeonMap, cells: Dictionary[Vector2i, bool], entrance: Vector2i, prop: Vector2i) -> bool:
	var available := 0
	for tile in cells:
		if tile != prop and map.is_floor(tile):
			available += 1
	var seen := {entrance: true}
	var open: Array[Vector2i] = [entrance]
	var head := 0
	while head < open.size():
		var tile := open[head]
		head += 1
		for dir in DungeonMap.DIRECTIONS:
			var next := tile + dir
			if next != prop and cells.has(next) and not seen.has(next) and map.is_floor(next):
				seen[next] = true
				open.append(next)
	if seen.size() != available:
		return false
	# Previously placed objects must also keep a standing position next to
	# them, not become reachable only by clipping furniture corners.
	for tile in cells:
		if tile != prop and map.object_at(tile) == null:
			continue
		var adjacent := false
		for dir in DungeonMap.DIRECTIONS:
			adjacent = adjacent or seen.has(tile + dir)
		if not adjacent:
			return false
	return true


static func _tile(origin: Vector2i, forward: Vector2i, side: Vector2i, local: Vector2i) -> Vector2i:
	return origin + forward * local.x + side * local.y


static func _find_site(map: DungeonMap, extent: Vector2i, hall: int, rng: RandomNumberGenerator,
		gate_clearance: Dictionary[Vector2i, bool]) -> Dictionary:
	var travel := map.distances(map.start)
	var ranked: Array[Dictionary] = []
	for i in range(travel.size()):
		if travel[i] < 0 or travel[i] > 28:
			continue
		@warning_ignore("integer_division")
		var at := Vector2i(i % map.size.x, i / map.size.x)
		if map.portals.has(at) or map.doors.has(at):
			continue
		for forward in DungeonMap.DIRECTIONS:
			if not map.contains(at + forward) or map.is_surface(at + forward):
				continue
			ranked.append({"at": at, "dir": forward, "rank": travel[i] * 10 + rng.randi_range(0, 8)})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) < int(b["rank"]))
	for pick in ranked:
		var at: Vector2i = pick["at"]
		var forward: Vector2i = pick["dir"]
		var side := Vector2i(-forward.y, forward.x)
		var link := at + forward * 2
		if gate_clearance.has(at + forward) or gate_clearance.has(link):
			continue
		var origin := link + forward - side * hall
		if not _space_clear(map, origin, forward, side, extent):
			continue
		return {"origin": origin, "forward": forward, "link": link,
			"branch": [at + forward, link], "travel": travel[map.index(at)] + 2}
	return {}


static func _space_clear(map: DungeonMap, origin: Vector2i, forward: Vector2i, side: Vector2i, extent: Vector2i) -> bool:
	for local in [Vector2i(-1, -1), Vector2i(extent.x, extent.y),
			Vector2i(-1, extent.y), Vector2i(extent.x, -1)]:
		if not map.contains(_tile(origin, forward, side, local)):
			return false
	for y in range(-1, extent.y + 1):
		for x in range(-1, extent.x + 1):
			if map.is_surface(_tile(origin, forward, side, Vector2i(x, y))):
				return false
	return true


## Weight rock routes by how far the player already has to walk on
## existing ground. The nearest wall on a long route is not a good porch.
static func _rock_site(map: DungeonMap, extent: Vector2i, hall: int, limit: int,
		gate_clearance: Dictionary[Vector2i, bool]) -> Dictionary:
	var travel := map.distances(map.start)
	var buckets := {}
	var previous: Dictionary[Vector2i, Vector2i] = {}
	var distance: Dictionary[Vector2i, int] = {}
	var ceiling := limit - 1
	for i in range(travel.size()):
		if travel[i] < 0 or travel[i] >= limit:
			continue
		@warning_ignore("integer_division")
		var at := Vector2i(i % map.size.x, i / map.size.x)
		if map.portals.has(at) or map.doors.has(at):
			continue
		var cost := travel[i] + 1
		for dir in DungeonMap.DIRECTIONS:
			var next := at + dir
			if map.contains(next) and not map.is_surface(next) and not gate_clearance.has(next) \
					and cost < distance.get(next, 100000):
				_queue_rock(buckets, previous, distance, next, at, cost)
	var best: Dictionary = {}
	var depth := 1
	while not buckets.is_empty() and depth <= ceiling:
		var ready: Array = buckets.get(depth, [])
		buckets.erase(depth)
		for tile: Vector2i in ready:
			if distance[tile] != depth:
				continue
			var from := previous[tile]
			var forward := tile - from
			var side := Vector2i(-forward.y, forward.x)
			var origin := tile + forward - side * hall
			if _space_clear(map, origin, forward, side, extent):
				var branch := _rock_path(map, previous, tile)
				var clean := true
				var apron := Rect2i(Vector2i(-1, -1), extent + Vector2i(2, 2))
				for step in branch:
					if step == tile:
						continue
					var delta := step - origin
					if apron.has_point(Vector2i(delta.x * forward.x + delta.y * forward.y, delta.x * side.x + delta.y * side.y)):
						clean = false
						break
				if clean:
					return {"origin": origin, "forward": forward, "link": tile, "branch": branch, "travel": depth}
			# Resort to growing an empty eastern/southern margin. Leave the
			# existing west/north origin unchanged so all saved coordinates,
			# transitions and catalog layout indices are still authoritative.
			var out := Vector2i.RIGHT if tile.x == map.size.x - 1 and tile.y >= hall + 1 else Vector2i.ZERO
			if out == Vector2i.ZERO and tile.y == map.size.y - 1 and tile.x >= extent.y - hall:
				out = Vector2i.DOWN
			if out != Vector2i.ZERO and best.is_empty() and depth + 1 < limit:
				var outside := tile + out
				var transverse := Vector2i(-out.y, out.x)
				var outside_origin := outside + out - transverse * hall
				var far_corner := _tile(outside_origin, out, transverse, extent)
				var side_corner := _tile(outside_origin, out, transverse, Vector2i(0, extent.y))
				var end := far_corner.max(side_corner).max(outside_origin + out * extent.x) + Vector2i.ONE
				var branch := _rock_path(map, previous, tile)
				branch.append(outside)
				best = {"origin": outside_origin, "forward": out, "link": outside, "branch": branch,
					"size": map.size.max(end), "travel": depth + 1}
				ceiling = mini(ceiling, depth + 5)
			for dir in DungeonMap.DIRECTIONS:
				var next := tile + dir
				if map.contains(next) and not map.is_surface(next) and not gate_clearance.has(next) \
						and depth + 1 < distance.get(next, 100000):
					_queue_rock(buckets, previous, distance, next, tile, depth + 1)
		depth += 1
	return best


static func _queue_rock(buckets: Dictionary, previous: Dictionary[Vector2i, Vector2i],
		distance: Dictionary[Vector2i, int], next: Vector2i, from: Vector2i, cost: int) -> void:
	if not buckets.has(cost):
		buckets[cost] = []
	buckets[cost].append(next)
	previous[next] = from
	distance[next] = cost


static func _rock_path(map: DungeonMap, previous: Dictionary[Vector2i, Vector2i], stop: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var cell := stop
	while not map.is_surface(cell):
		path.push_front(cell)
		cell = previous[cell]
	return path


static func _grow(map: DungeonMap, size: Vector2i) -> void:
	var old_size := map.size
	var old := map.tiles
	var expanded := PackedByteArray()
	expanded.resize(size.x * size.y)
	for y in range(old_size.y):
		for x in range(old_size.x):
			expanded[y * size.x + x] = old[y * old_size.x + x]
	map.size = size
	map.tiles = expanded


## The idle clock advances only without combat obligations. Arriving at
## furniture triggers a real pause, not an idle pose loop at a fixed spawn.
static func idle_step(map: DungeonMap, occupied: Dictionary, may_move: bool) -> Vector2i:
	if map.mentor_home_floor.is_empty():
		return ABSENT
	if map.mentor_home_wait > 0:
		map.mentor_home_wait -= 1
		return ABSENT
	var useful: FieldObject
	for attempt in range(ROUTINE.size()):
		var kind := ROUTINE[map.mentor_home_stage]
		for item in map.objects:
			if item.kind == kind and map.mentor_home_floor.has(item.footprint.position):
				useful = item
				break
		if useful != null:
			break
		map.mentor_home_stage = (map.mentor_home_stage + 1) % ROUTINE.size()
	if useful == null:
		return ABSENT
	var here := map.mentor_cell
	if useful.is_adjacent(here):
		map.mentor_home_activity = useful.kind
		map.mentor_home_wait = DWELL[map.mentor_home_stage]
		map.mentor_home_stage = (map.mentor_home_stage + 1) % ROUTINE.size()
		return ABSENT
	map.mentor_home_activity = -1
	if not may_move:
		return ABSENT
	var blocked := occupied.duplicate()
	blocked.erase(here)
	var queue: Array[Vector2i] = [here]
	var first: Dictionary[Vector2i, Vector2i] = {here: here}
	var head := 0
	# Only this NPC searches, at most once per world turn. Most rounds are a
	# short route inside the annex; the cap leaves distant fights unaffected.
	while head < queue.size() and head < 900:
		var tile := queue[head]
		head += 1
		for dir in DungeonMap.MOVE_DIRECTIONS:
			var next := tile + dir
			var entry := map.door_at(map.mentor_home_entry)
			var opens := next == map.mentor_home_entry and entry != null and entry.allows(DungeonDoor.Action.OPEN) \
				and dir in DungeonMap.DIRECTIONS and not blocked.has(next)
			if first.has(next) or map.portals.has(next) or (not opens and not map.can_step(tile, next, blocked)):
				continue
			var stride: Vector2i = next if tile == here else first[tile]
			if useful.is_adjacent(next):
				return stride
			first[next] = stride
			queue.append(next)
	return ABSENT
