class_name CorridorMaze
extends RefCounted
## Braids the room skeleton with tile-level routes. Rooms and their entrance
## aprons are protected; a new route meets the existing network at two explicit
## corridor squares rather than cutting through a wall into a chamber.

const MAX_REACH := 27
const MIN_LENGTH := 6
const MIN_OLD_DISTANCE := 12
const SOURCE_ATTEMPTS := 6
const NEAREST_OPTIONS := 8
const UNKNOWN := -3
const SEALED := -2
const CLEAR := -1


static func braid(map: DungeonMap, corridors: Array[Dictionary], blind_alleys: Array,
		phase: int, biome_key: String, rng: RandomNumberGenerator, dice: Dictionary = {}) -> Dictionary:
	var anchors: Dictionary[int, int] = {}
	var protected: Dictionary[int, bool] = {}
	for arm: Array in blind_alleys:
		for cell: Vector2i in arm:
			protected[map.index(cell)] = true
	var mask := PackedByteArray()
	mask.resize(map.tiles.size())
	var interior := Rect2i(Vector2i(2, 2), map.size - Vector2i(4, 4))
	for room: Rect2i in map.room_bounds:
		var apron := room.grow(2).intersection(interior)
		for y in range(apron.position.y, apron.end.y):
			for x in range(apron.position.x, apron.end.x):
				mask[y * map.size.x + x] = 1
	for aisle in range(corridors.size()):
		var path: Array = corridors[aisle]["path"]
		for i in range(4, path.size() - 4):
			var cell: Vector2i = path[i]
			var id := map.index(cell)
			if not protected.has(id) and mask[id] == 0:
				anchors[id] = aisle
	var style := ""
	if dice.is_empty():
		var styles: Array[String] = ["rings", "switchbacks", "crossroads"]
		var roll := rng.randf()
		style = styles[rng.randi_range(0, styles.size() - 1)]
		if biome_key == "outcast" and roll < 0.65:
			style = "switchbacks"
		elif biome_key == "lumber" and roll < 0.65:
			style = "crossroads"
		elif (biome_key == "copper" or biome_key == "archive") and roll < 0.50:
			style = "rings"

	var links: Array[Dictionary] = []
	var goal := rng.randi_range(3, 5) + int(phase > 0) + int(phase == 2 and rng.randf() < 0.60)
	if not dice.is_empty():
		goal = roundi(float(dice["braid"]) * minf(10.0, 1.6 * corridors.size()))
	for link in range(goal):
		var cache := PackedInt32Array()
		cache.resize(map.tiles.size())
		cache.fill(UNKNOWN)
		var starts := anchors.keys()
		var best: Dictionary = {}
		var seen := {}
		var efforts := SOURCE_ATTEMPTS if dice.is_empty() else 3 + roundi(float(dice["braid"]) * 3.0)
		for attempt in range(mini(efforts + (4 if link == 0 else 0), starts.size())):
			if starts.is_empty():
				break
			var start: int = starts.pop_at(rng.randi_range(0, starts.size() - 1))
			var candidate := _seek(map, start, anchors, mask, cache, interior, style, seen, rng, dice)
			if not candidate.is_empty() and (best.is_empty() or candidate["score"] > best["score"]):
				best = candidate
		if best.is_empty():
			if link < 2 and (dice.is_empty() or float(dice["braid"]) > 0.58):
				# Exhaust remaining sources only on unusually tight layouts; do
				# not give up because the first few seeded picks were corners.
				var reserves := mini(starts.size(), 36)
				while reserves > 0 and not starts.is_empty() and best.is_empty():
					reserves -= 1
					var start: int = starts.pop_at(rng.randi_range(0, starts.size() - 1))
					best = _seek(map, start, anchors, mask, cache, interior, style, seen, rng, dice)
			if best.is_empty():
				break

		var path: Array[Vector2i] = best["path"]
		var start_id := map.index(path[0])
		var target_id := map.index(path[-1])
		# Spend junctions once; links can subsequently intersect a new link
		# at a different square, forming real secondary junctions.
		anchors.erase(start_id)
		anchors.erase(target_id)
		for i in range(1, path.size() - 1):
			map.carve(path[i])
			if i >= 3 and i <= path.size() - 4:
				anchors[map.index(path[i])] = corridors.size() + link
		best.erase("score")
		links.append(best)
	return {"style": style, "links": links} if dice.is_empty() else {"links": links}


static func _seek(map: DungeonMap, start: int, anchors: Dictionary[int, int],
		mask: PackedByteArray, cache: PackedInt32Array, interior: Rect2i,
		style: String, seen: Dictionary, rng: RandomNumberGenerator, dice: Dictionary) -> Dictionary:
	var width := map.size.x
	var steps: Array[int] = [1, width, -1, -width]
	var offset := rng.randi_range(0, 3)
	var back := PackedInt32Array()
	back.resize(map.tiles.size())
	back.fill(-1)
	var lengths := PackedInt32Array()
	lengths.resize(map.tiles.size())
	var queue := PackedInt32Array()
	var sx := start % width
	@warning_ignore("integer_division")
	var sy := start / width
	for d in range(4):
		var next := start + steps[(d + offset) % 4]
		var point := _cell(next, width)
		if interior.has_point(point) and _wall_status(map, next, cache, mask, steps) == start:
			back[next] = start
			lengths[next] = 1
			queue.append(next)
	if queue.is_empty():
		return {}
	var candidates: Array[Vector2i] = []
	var goals: Dictionary[int, bool] = {}
	var cursor := 0
	while cursor < queue.size():
		var current := queue[cursor]
		cursor += 1
		var distance := lengths[current] + 1
		if distance >= MAX_REACH:
			continue
		for d in range(4):
			var next: int = current + steps[(d + offset) % 4]
			if back[next] >= 0:
				continue
			var point := _cell(next, width)
			if not interior.has_point(point):
				continue
			var status := _wall_status(map, next, cache, mask, steps)
			if status == CLEAR:
				back[next] = current
				lengths[next] = distance
				queue.append(next)
			elif (status >= 0 and status != start and distance >= MIN_LENGTH - 1
					and anchors.has(status) and not goals.has(status)):
				var pair := Vector2i(mini(start, status), maxi(start, status))
				if seen.has(pair):
					continue
				goals[status] = true
				back[next] = current
				lengths[next] = distance
				candidates.append(Vector2i(next, status))
		if candidates.size() >= NEAREST_OPTIONS:
			break
	if candidates.is_empty():
		return {}

	var existing := map.distances(Vector2i(sx, sy))
	var best: Dictionary = {}
	var best_score := -999
	for candidate: Vector2i in candidates:
		var target := candidate.y
		var previous := existing[target]
		var distance := lengths[candidate.x] + 1
		var cross: bool = anchors[start] != anchors[target]
		if previous < MIN_OLD_DISTANCE or previous + distance < 24:
			continue
		if previous <= distance / 2.0:
			continue
		seen[Vector2i(mini(start, target), maxi(start, target))] = true
		var turns := 0
		var path: Array[Vector2i] = [_cell(target, width)]
		var tile := candidate.x
		while tile != start:
			path.append(_cell(tile, width))
			tile = back[tile]
		path.append(Vector2i(sx, sy))
		if not _isolated_interior(map, path):
			continue
		for i in range(2, path.size()):
			if path[i] - path[i - 1] != path[i - 1] - path[i - 2]:
				turns += 1
		var gain := previous - distance
		var score := 5 * turns + rng.randi_range(0, 14)
		if dice.is_empty():
			match style:
				"rings": score += (10 if not cross else 0) + mini(previous + distance, 54) - roundi(absi(gain) / 2.0)
				"switchbacks": score += 3 * turns + distance + (6 if cross else 0) + clampi(gain, -12, 20)
				_: score += (14 if cross else 0) + clampi(gain, -20, 42)
		else:
			var shortcut: float = dice["shortcut"]
			score += roundi(lerpf(0.15, 1.25, shortcut) * clampi(gain, -20, 42))
			score += roundi((1.0 - shortcut) * minf(previous + distance, 54.0) * 0.40)
			score += roundi(float(dice["bend"]) * (turns * 4.0 + distance * 0.35))
			score += roundi(10.0 * shortcut) if cross else 0
		if score > best_score:
			best_score = score
			best = {
				"path": path,
				"prior_distance": previous,
				"cross_aisle": cross,
				"new_junction": maxi(anchors[start], anchors[target]),
				"turns": turns,
				"score": score,
			}
	return best


static func _isolated_interior(map: DungeonMap, path: Array[Vector2i]) -> bool:
	var new_cells: Dictionary[Vector2i, bool] = {}
	for i in range(1, path.size() - 1):
		new_cells[path[i]] = true
	for cell: Vector2i in new_cells:
		var adjacency := 0
		for axis: Vector2i in DungeonMap.DIRECTIONS:
			var neighbor := cell + axis
			adjacency += int(new_cells.has(neighbor) or map.is_surface(neighbor))
		if adjacency != 2:
			return false
	return true


static func _cell(index: int, width: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(index % width, index / width)


static func _wall_status(map: DungeonMap, id: int, cache: PackedInt32Array,
		mask: PackedByteArray, steps: Array[int]) -> int:
	if cache[id] != UNKNOWN:
		return cache[id]
	var status := CLEAR
	if mask[id] != 0 or map.tiles[id] != 0:
		status = SEALED
	else:
		for step: int in steps:
			if map.tiles[id + step] != 0:
				if status != CLEAR:
					status = SEALED
					break
				status = id + step
	cache[id] = status
	return status
