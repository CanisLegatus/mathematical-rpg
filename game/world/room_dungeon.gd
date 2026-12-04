class_name RoomDungeon
extends RefCounted
## A deterministic chain of themed chambers with branches and loops.
## DungeonMap remains the authority for walkability; catalog art never sets it.

const PHASE_COUNTS: Array[Vector2i] = [Vector2i(7, 10), Vector2i(9, 12), Vector2i(11, 14)]
const FEATURE_SIZE := Vector2i(2, 2)
const MISSING := Vector2i(-1, -1)

const NAME := 0
const SHAPE := 1
const WIDTH := 2
const HEIGHT := 3
const MOTIF := 4
const WEIGHTS := 5
const CAPS := 6
const COVERAGE := 7


static func phase_for_floor(floor_number: int) -> int:
	if floor_number <= 3:
		return 0
	return 1 if floor_number <= 7 else 2


## Initial ticket counts before per-type caps are consumed by preceding draws.
## The 12-floor triangular wave shifts the band weight by 82–118%, with a
## distinct phase for each room type and biome. Zero weights/caps stay zero.
static func weights_for_floor(biome: int, floor_number: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var catalog: Array = RoomCatalog.get_rooms(biome)
	var phase := phase_for_floor(floor_number)
	for type_id in range(catalog.size()):
		var row: Array = catalog[type_id]
		var base_weight := maxi(0, int(row[WEIGHTS][phase]))
		var wave := posmod(floor_number + 7 * type_id + 11 * biome, 12)
		var percentage := 82 + 6 * mini(wave, 12 - wave)
		result.append(base_weight * percentage if int(row[CAPS][phase]) > 0 else 0)
	return result


static func generate(biome: int, floor_number: int, seed: int, showcase: bool = false) -> DungeonMap:
	biome = clampi(biome, 0, RoomCatalog.KEYS.size() - 1)
	var catalog: Array = RoomCatalog.get_rooms(biome)
	var phase := phase_for_floor(floor_number)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ ((biome + 1) * 0x5d588b65) ^ (floor_number * 0x6c078965)
	var types: Array[int] = []
	if showcase:
		for type_id in range(catalog.size()):
			types.append(type_id)
	else:
		var count_limits := PHASE_COUNTS[phase]
		types = _draw_types(catalog, weights_for_floor(biome, floor_number), phase,
			rng.randi_range(count_limits.x, count_limits.y), rng)

	var count := types.size()
	if count == 0:
		push_error("No eligible semantic rooms for biome %s, phase %s." % [biome, phase])
		return DungeonMap.new(Vector2i(1, 1))
	var columns := 4 if showcase else ceili(sqrt(float(count)))
	var rows := ceili(float(count) / float(columns))
	var sector := Vector2i(5, 5)
	for type_id in types:
		sector = sector.max(_dimensions(catalog[type_id]))
	# Three or more cells around each maximally sized room for corridor turns.
	sector += Vector2i(8, 8)
	var map := DungeonMap.new(Vector2i(columns, rows) * sector + Vector2i(2, 2))
	map.biome = biome
	map.room_types = types
	var room_cells: Array[Array] = []
	var doors: Dictionary[Vector2i, bool] = {}
	var edges: Array[Vector2i] = []
	for i in range(count):
		@warning_ignore("integer_division")
		var slot := Vector2i(i % columns, i / columns)
		var room_size := _dimensions(catalog[types[i]])
		var padded := (sector - room_size) / 2
		var variation := Vector2i.ZERO if showcase else Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		var origin := Vector2i.ONE + slot * sector + padded + variation
		var bounds := Rect2i(origin, room_size)
		map.room_bounds.append(bounds)
		room_cells.append(_carve_room(map, bounds, i, String(catalog[types[i]][SHAPE]), rng))
		if slot.x > 0:
			edges.append(Vector2i(i - 1, i))
		if slot.y > 0:
			edges.append(Vector2i(i - columns, i))
	_wire_chambers(map, edges, doors, columns, phase, showcase, rng)

	for i in range(count):
		var type_id := types[i]
		var row: Array = catalog[type_id]
		var cells: Array = room_cells[i]
		var bounds: Rect2i = map.room_bounds[i]
		var motif := String(row[MOTIF])
		_place_feature(map, i, cells, motif, doors, rng)
		_apply_room_motif(map, type_id, bounds, cells, motif, float(row[COVERAGE]), rng)
		map.rooms.append(_representative(map, cells, bounds.get_center()))
	var start_index := 0 if showcase else rng.randi_range(0, count - 1)
	map.start = map.rooms[start_index]
	var distances := map.distances(map.start)
	map.exit = _pick_exit(map, distances)
	if not showcase:
		_place_enemies(map, room_cells, distances, start_index, phase, rng)
	return map


static func _dimensions(row: Array) -> Vector2i:
	return Vector2i(maxi(5, int(row[WIDTH])), maxi(5, int(row[HEIGHT])))


static func _draw_types(catalog: Array, initial_weights: PackedInt32Array, phase: int, count: int,
		rng: RandomNumberGenerator) -> Array[int]:
	var result: Array[int] = []
	var picks := PackedInt32Array()
	picks.resize(catalog.size())
	while result.size() < count:
		var weights := PackedInt32Array()
		var total := 0
		for i in range(catalog.size()):
			var row: Array = catalog[i]
			var weight := initial_weights[i] if picks[i] < int(row[CAPS][phase]) else 0
			weights.append(weight)
			total += weight
		if total == 0:
			break
		var ticket := rng.randi_range(1, total)
		for i in range(weights.size()):
			ticket -= weights[i]
			if ticket <= 0:
				result.append(i)
				picks[i] += 1
				break
	return result


static func _carve_room(map: DungeonMap, bounds: Rect2i, room_index: int, shape: String, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var flip_x := rng.randi_range(0, 1) == 1
	var flip_y := rng.randi_range(0, 1) == 1
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var sample := Vector2i(bounds.size.x - 1 - x if flip_x else x, bounds.size.y - 1 - y if flip_y else y)
			if not _shape_contains(shape, sample, bounds.size):
				continue
			var cell := bounds.position + Vector2i(x, y)
			map.carve(cell)
			map.room_at[cell] = map.room_types[room_index]
			map.room_index_at[cell] = room_index
			cells.append(cell)
	return cells


static func _shape_contains(shape: String, p: Vector2i, size: Vector2i) -> bool:
	@warning_ignore("integer_division")
	var center := (size - Vector2i.ONE) / 2
	var dx := absi(p.x - center.x)
	var dy := absi(p.y - center.y)
	match shape.to_lower():
		"alcove":
			var inset := clampi(floori(size.x * 0.22), 1, 3)
			return p.x >= inset or absi(p.y - mini(center.y + 1, size.y - 2)) <= 1
		"cross":
			return dx <= maxi(1, floori(size.x * 0.18)) or dy <= maxi(1, floori(size.y * 0.18))
		"l":
			return p.x >= maxi(1, floori(size.x * 0.40)) or p.y >= maxi(1, floori(size.y * 0.40))
		"narrow":
			if size.x >= size.y:
				return dy <= 1 or ((p.x < 2 or p.x >= size.x - 2) and dy <= 2)
			return dx <= 1 or ((p.y < 2 or p.y >= size.y - 2) and dx <= 2)
		"chamfer":
			var edge_x := mini(p.x, size.x - 1 - p.x)
			var edge_y := mini(p.y, size.y - 1 - p.y)
			return edge_x + edge_y >= clampi(floori(mini(size.x, size.y) * 0.24), 1, 3)
		"ring":
			var inset_x := clampi(floori(size.x * 0.25), 2, 3)
			var inset_y := clampi(floori(size.y * 0.25), 2, 3)
			return p.x < inset_x or p.x >= size.x - inset_x or p.y < inset_y or p.y >= size.y - inset_y
		_:
			return true


static func _wire_chambers(map: DungeonMap, edges: Array[Vector2i], doors: Dictionary[Vector2i, bool],
		columns: int, phase: int, showcase: bool, rng: RandomNumberGenerator) -> void:
	var groups := PackedInt32Array()
	for i in range(map.room_types.size()):
		groups.append(i)
	var spare: Array[Vector2i] = []
	while not edges.is_empty():
		var pair: Vector2i = edges.pop_at(rng.randi_range(0, edges.size() - 1))
		var before := groups[pair.x]
		var after := groups[pair.y]
		if before == after:
			spare.append(pair)
			continue
		_connect(map, pair, doors, columns, rng)
		for i in range(groups.size()):
			if groups[i] == after:
				groups[i] = before
	# Crypts branch more often, machinery has more walk-around loops.
	var density: float = [0.27, 0.22, 0.40, 0.55, 0.43][map.biome]
	var extras := mini(spare.size(), maxi(1, roundi(spare.size() * (density + phase * 0.08))))
	if showcase:
		extras = mini(spare.size(), 7)
	for i in range(extras):
		_connect(map, spare[i], doors, columns, rng)


static func _connect(map: DungeonMap, edge: Vector2i, doors: Dictionary[Vector2i, bool],
		columns: int, rng: RandomNumberGenerator) -> void:
	var horizontal := edge.y - edge.x != columns
	var a := _pick_port(map, map.room_bounds[edge.x], horizontal, true, rng)
	var b := _pick_port(map, map.room_bounds[edge.y], horizontal, false, rng)
	doors[a] = true
	doors[b] = true
	@warning_ignore("integer_division")
	var middle := ((a.x + b.x) if horizontal else (a.y + b.y)) / 2
	var first := Vector2i(middle, a.y) if horizontal else Vector2i(a.x, middle)
	var second := Vector2i(middle, b.y) if horizontal else Vector2i(b.x, middle)
	_carve_line(map, a, first)
	_carve_line(map, first, second)
	_carve_line(map, second, b)


static func _pick_port(map: DungeonMap, bounds: Rect2i, horizontal: bool, far_side: bool,
		rng: RandomNumberGenerator) -> Vector2i:
	var across_min := bounds.position.y if horizontal else bounds.position.x
	var across_max := bounds.end.y - 1 if horizontal else bounds.end.x - 1
	var depth_min := bounds.position.x if horizontal else bounds.position.y
	var depth_max := bounds.end.x - 1 if horizontal else bounds.end.y - 1
	var center := bounds.get_center()
	var across := clampi((center.y if horizontal else center.x) + rng.randi_range(-1, 1), across_min, across_max)
	var best := MISSING
	var best_score := 9999
	for cross_coord in range(across_min, across_max + 1):
		for i in range(depth_max - depth_min + 1):
			var depth := depth_max - i if far_side else depth_min + i
			var cell := Vector2i(depth, cross_coord) if horizontal else Vector2i(cross_coord, depth)
			if not map.room_at.has(cell):
				continue
			var score := absi(cross_coord - across) * 5 + i
			if score < best_score:
				best_score = score
				best = cell
			break
	return best


static func _carve_line(map: DungeonMap, start: Vector2i, end: Vector2i) -> void:
	var cell := start
	var step := (end - start).sign()
	while cell != end:
		map.carve(cell)
		cell += step
	map.carve(end)


static func _place_feature(map: DungeonMap, room_index: int, cells: Array, motif: String,
		doors: Dictionary[Vector2i, bool], rng: RandomNumberGenerator) -> void:
	var bounds: Rect2i = map.room_bounds[room_index]
	var type_id := map.room_types[room_index]
	var options: Array[Dictionary] = []
	var memberships: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		memberships[cell] = true
	for cell: Vector2i in cells:
		var p := Rect2i(cell, FEATURE_SIZE)
		var eligible := true
		for y in range(p.position.y, p.end.y):
			for x in range(p.position.x, p.end.x):
				var tile := Vector2i(x, y)
				if not memberships.has(tile) or doors.has(tile):
					eligible = false
					break
			if not eligible:
				break
		if eligible:
			var local := cell - bounds.position
			var object_motif := "center" if map.biome == RoomCatalog.Biome.SPACEX and motif in ["landing", "parking", "honeycomb"] else motif
			var score := _motif_score(object_motif, local, bounds.size, bounds.get_center() - bounds.position, 0)
			options.append({"cell": cell, "score": score * 16 + rng.randi_range(0, 15)})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) < int(b["score"]))
	for option in options:
		var p := Rect2i(option["cell"], FEATURE_SIZE)
		if _stays_connected(cells, memberships, p):
			_commit_feature(map, room_index, p)
			return
	# A min-size, heavily connected chamber may have every interior 2x2 cut its
	# circulation. Reserve a walkable side alcove, then occupy that space.
	for direction in DungeonMap.DIRECTIONS:
		var lateral := Vector2i(-direction.y, direction.x)
		for cell: Vector2i in cells:
			if not memberships.has(cell + lateral) or memberships.has(cell + direction) or memberships.has(cell + lateral + direction):
				continue
			var near := cell + direction
			var far := cell + direction * 2 + lateral
			var p := Rect2i(near.min(far), FEATURE_SIZE)
			var clear := true
			for y in range(p.position.y, p.end.y):
				for x in range(p.position.x, p.end.x):
					var tile := Vector2i(x, y)
					if not map.contains(tile) or map.is_floor(tile) or map.room_at.has(tile):
						clear = false
			if not clear:
				continue
			for y in range(p.position.y, p.end.y):
				for x in range(p.position.x, p.end.x):
					var tile := Vector2i(x, y)
					map.carve(tile)
					map.room_at[tile] = type_id
					map.room_index_at[tile] = room_index
			map.room_bounds[room_index] = bounds.merge(p)
			_commit_feature(map, room_index, p)
			return
	push_error("Could not safely reserve a feature for semantic room %s." % room_index)


static func _commit_feature(map: DungeonMap, room_index: int, footprint: Rect2i) -> void:
	map.add_object(FieldObject.new(map.biome, room_index, map.room_types[room_index], footprint))
	map.features.append({
		"cell": footprint.position,
		"type": map.room_types[room_index],
		"size": footprint.size,
		"room_index": room_index,
	})


static func _stays_connected(cells: Array, membership: Dictionary[Vector2i, bool], blocked: Rect2i) -> bool:
	var start := MISSING
	for p: Vector2i in cells:
		if not blocked.has_point(p):
			start = p
			break
	if start == MISSING:
		return false
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for direction in DungeonMap.DIRECTIONS:
			var next := cell + direction
			if membership.has(next) and not seen.has(next) and not blocked.has_point(next):
				seen[next] = true
				queue.append(next)
	return seen.size() == cells.size() - blocked.get_area()


static func _apply_room_motif(map: DungeonMap, type_id: int, bounds: Rect2i, cells: Array,
		motif: String, coverage: float, rng: RandomNumberGenerator) -> void:
	var ranked: Array[Dictionary] = []
	var variant := rng.randi_range(0, 1023)
	var anchor := bounds.get_center() - bounds.position
	if motif in ["patch", "cluster"]:
		anchor += Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
	for cell: Vector2i in cells:
		if not map.is_floor(cell):
			continue
		var local := cell - bounds.position
		var score := _motif_score(motif, local, bounds.size, anchor, variant)
		if motif == "edge":
			for direction in DungeonMap.DIRECTIONS:
				if not map.room_at.has(cell + direction):
					score = 0
		ranked.append({"cell": cell, "score": score * 16 + rng.randi_range(0, 15)})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) < int(b["score"]))
	var limit := roundi(ranked.size() * clampf(coverage, 0.0, 100.0) / 100.0)
	for i in range(limit):
		map.room_floor_motifs[ranked[i]["cell"]] = type_id


static func _motif_score(motif: String, p: Vector2i, size: Vector2i, anchor: Vector2i, variant: int) -> int:
	var d := (p - anchor).abs()
	var e := p.min(size - Vector2i.ONE - p)
	var long_x := size.x >= size.y
	var along := p.x if long_x else p.y
	var across := p.y if long_x else p.x
	var offset := d.y if long_x else d.x
	match motif:
		"landing":
			var radius := float(mini(size.x, size.y)) * 0.33
			return roundi(absf(Vector2(d).length() - radius) * 7.0)
		"honeycomb":
			return d.length_squared() + posmod(p.x + p.y * 2, 3) * 5
		"parking":
			return absi(offset - 2) * 7 + posmod(along, 3) * 2
		"slalom":
			var next_lane := -2 if posmod(along, 4) < 2 else 2
			return absi(across - (anchor.y if long_x else anchor.x) - next_lane) * 6
		"transit":
			return absi(offset - 1) * 7
		"axis":
			return offset * 4 + posmod(along + variant, 3)
		"edge":
			return mini(e.x, e.y) * 5
		"patch":
			return d.length_squared()
		"ring":
			return absi(mini(e.x, e.y) - 1) * 6 + posmod(along + variant, 3)
		"rails":
			return absi(offset - 2) * 5 + posmod(along + variant, 3)
		"library":
			return posmod(across + variant, 3) * 4 + int(e.x == 0 or e.y == 0) * 3
		"conduit":
			return mini(offset, absi(along - 2)) * 6 + posmod(along + variant, 2)
		"water":
			var wave := roundi(sin(float(along) * 0.60 + float(variant) * 0.01) * 1.5)
			return absi(across - (anchor.y if long_x else anchor.x) - wave) * 4
		"cluster":
			var secondary := size - Vector2i.ONE - anchor
			return mini(d.length_squared(), (p - secondary).length_squared() + 2)
		"corners":
			return e.x + e.y
		"center":
			return d.length_squared()
		_:
			return mini(e.x, e.y) * 4


static func _representative(map: DungeonMap, cells: Array, center: Vector2i) -> Vector2i:
	var best := MISSING
	var score := 999999
	for cell: Vector2i in cells:
		var distance := (cell - center).length_squared()
		if map.is_floor(cell) and distance < score:
			score = distance
			best = cell
	return best


static func _pick_exit(map: DungeonMap, distances: PackedInt32Array) -> Vector2i:
	var best := map.start
	var longest := -1
	for p: Vector2i in map.room_at:
		if map.is_floor(p) and distances[map.index(p)] > longest:
			best = p
			longest = distances[map.index(p)]
	return best


static func _place_enemies(map: DungeonMap, room_cells: Array[Array], distances: PackedInt32Array,
		start_index: int, phase: int, rng: RandomNumberGenerator) -> void:
	var candidates: Array[int] = []
	for i in range(room_cells.size()):
		if i != start_index:
			candidates.append(i)
	var count_goal := mini(map.rooms.size() - 1, 5 + phase * 2 + rng.randi_range(0, 2))
	while map.enemy_spawns.size() < count_goal and not candidates.is_empty():
		var index: int = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		var positions: Array[Vector2i] = []
		for p: Vector2i in room_cells[index]:
			if map.is_floor(p) and p != map.exit and distances[map.index(p)] >= 6:
				positions.append(p)
		if not positions.is_empty():
			map.enemy_spawns.append(positions[rng.randi_range(0, positions.size() - 1)])
