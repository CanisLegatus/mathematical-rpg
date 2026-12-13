class_name RoomDungeon
extends RefCounted
## Seeded expedition floors: uncommon themed chambers linked by halls and galleries.
## DungeonMap remains the authority for walkability; catalog art never sets it.

# Counts refer to furnished, catalogued chambers only. Empty halls are deliberately
# independent of catalog caps and are not encounter-spawn locations.
const PHASE_COUNTS: Array[Vector2i] = [Vector2i(3, 4), Vector2i(3, 5), Vector2i(4, 6)]
const SPUR_DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const FEATURE_SIZE := Vector2i(2, 2)
const MISSING := Vector2i(-1, -1)
const EMPTY_TYPE := -1
const TOPOLOGY_META := &"expedition_topology"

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


## Default is empty for the unchanged catalog showcases and legacy maps.
static func topology(map: DungeonMap) -> Dictionary:
	return map.get_meta(TOPOLOGY_META) if map.has_meta(TOPOLOGY_META) else {}


static func generate(biome: int, floor_number: int, seed: int, showcase: bool = false,
		dice: Dictionary = {}, district_type := "") -> DungeonMap:
	biome = clampi(biome, 0, RoomCatalog.KEYS.size() - 1)
	var catalog: Array = RoomCatalog.get_rooms(biome)
	var phase := phase_for_floor(floor_number)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ ((biome + 1) * 0x5d588b65) ^ (floor_number * 0x6c078965)
	var mixed := not showcase and not dice.is_empty()
	var lots: Array[Dictionary] = []
	var types: Array[int] = []
	if not district_type.is_empty():
		lots = OutpostDistricts.lots(district_type, seed, bool(dice.get("introductory", false)))
		for lot in lots:
			types.append(lot["type"])
		dice = dice.duplicate()
		dice["spacing"] = minf(0.27, float(dice["spacing"]))
		dice["vacant"] = 0
		dice["junctions"] = 0
		dice["civic_rooms"] = lots.filter(func(lot: Dictionary) -> bool: return lot["id"] in OutpostDistricts.CIVIC).size()
	elif showcase:
		for type_id in range(catalog.size()):
			types.append(type_id)
	else:
		var count_limits := PHASE_COUNTS[phase]
		var furnished: int = dice["furnished"] if mixed else rng.randi_range(count_limits.x, count_limits.y)
		types = _draw_types(catalog, weights_for_floor(biome, floor_number), phase, furnished, rng)
	if types.is_empty() and not mixed:
		push_error("No eligible semantic rooms for biome %s, phase %s." % [biome, phase])
		return DungeonMap.new(Vector2i(1, 1))

	var halls: Dictionary[int, String] = {}
	if mixed:
		for i in range(int(dice["vacant"])):
			halls[types.size()] = "open_hall"
			types.append(EMPTY_TYPE)
	elif not showcase:
		_insert_halls(types, halls, phase, rng)
	var count := types.size()
	var columns := 4
	var sector := Vector2i(5, 5)
	var plans: Array[Dictionary] = []
	for i in range(count):
		var type_id := types[i]
		var profile: Dictionary
		if type_id == EMPTY_TYPE:
			profile = _mixed_hall_profile(dice, rng) if mixed else _hall_profile(halls.get(i, "open_hall"), rng)
		else:
			profile = RoomCatalog.geometry_profile(catalog[type_id])
		var plan := RoomGeometry.sample(profile, rng) if lots.is_empty() else OutpostDistricts.plan(profile, lots[i]["area"], rng)
		plans.append(plan)
		sector = sector.max(plan["size"])
	# Showcases keep their stable 4×4 reading order.
	sector += Vector2i(8, 8)
	var rows := ceili(float(count) / float(columns))
	var nodes: Array[Dictionary] = plans
	var order: Array[int] = []
	if mixed and lots.is_empty():
		# Place room footprints and corridor junctions in a common shuffled
		# growth order; an aisle anchor does not masquerade as an empty room.
		nodes = []
		for i in range(count + int(dice["junctions"])):
			order.append(i if i < count else -1)
		for i in range(order.size() - 1, 0, -1):
			var other := rng.randi_range(0, i)
			var stored: int = order[i]
			order[i] = order[other]
			order[other] = stored
		if bool(dice["introductory"]):
			var lobby := order.find(types.find(EMPTY_TYPE))
			if lobby >= 0:
				var stored: int = order[0]
				order[0] = order[lobby]
				order[lobby] = stored
		for room_index: int in order:
			nodes.append(plans[room_index] if room_index >= 0 else {"size": Vector2i.ONE})
	else:
		for i in range(count):
			order.append(i)
	var expedition := ExpeditionTopology.plan(nodes, RoomCatalog.KEYS[biome], phase, rng, dice) if not showcase else {}
	var extent: Vector2i = Vector2i(columns, rows) * sector + Vector2i(2, 2) if showcase else expedition["size"]
	var map := DungeonMap.new(extent)
	map.biome = biome
	map.room_types = types
	var room_cells: Array[Array] = []
	var room_lanes: Array[Dictionary] = []
	var doors: Dictionary[Vector2i, bool] = {}
	var edges: Array[Vector2i] = []
	if mixed:
		for i in range(count):
			room_cells.append([])
			room_lanes.append({})
			map.room_bounds.append(Rect2i())
		for node in range(order.size()):
			var room_index: int = order[node]
			var bounds: Rect2i = expedition["bounds"][node]
			if room_index < 0:
				map.carve(bounds.position)
				continue
			map.room_bounds[room_index] = bounds
			var lane: Dictionary[Vector2i, bool] = {}
			room_lanes[room_index] = lane
			room_cells[room_index] = _carve_room(map, bounds, room_index, plans[room_index], lane)
	for i in range(0 if mixed else count):
		var bounds: Rect2i
		if showcase:
			@warning_ignore("integer_division")
			var slot := Vector2i(i % columns, i / columns)
			var room_size: Vector2i = plans[i]["size"]
			var padded := (sector - room_size) / 2
			var origin := Vector2i.ONE + slot * sector + padded
			bounds = Rect2i(origin, room_size)
			if slot.x > 0:
				edges.append(Vector2i(i - 1, i))
			if slot.y > 0:
				edges.append(Vector2i(i - columns, i))
		else:
			bounds = expedition["bounds"][i]
		map.room_bounds.append(bounds)
		var lane: Dictionary[Vector2i, bool] = {}
		room_lanes.append(lane)
		room_cells.append(_carve_room(map, bounds, i, plans[i], lane))
	if showcase:
		_wire_showcase(map, edges, doors, columns, rng)
	else:
		var corridors: Array[Dictionary] = []
		var terminals: Array = expedition["terminals"]
		var slots: Array = expedition["slots"]
		for pair: Vector2i in expedition["links"]:
			var narrow := pair.x in terminals or pair.y in terminals
			corridors.append(_connect_expedition(map, pair, slots, expedition["bounds"],
				doors, narrow, rng, dice, expedition.get("bands", [])))
		expedition["corridors"] = corridors
		var spur_goal := roundi(lerpf(0.0, 8.0, float(dice["blind"]))) if mixed else rng.randi_range(2, 4)
		expedition["spurs"] = _carve_spurs(map, corridors, spur_goal, rng)
		if mixed:
			expedition[SectorLayouts.KEY] = dice.duplicate()
			expedition["node_rooms"] = order
			expedition["node_cells"] = _node_cells(expedition["bounds"])
			expedition.erase("bands")
		var maze_rng := RandomNumberGenerator.new()
		maze_rng.seed = rng.seed ^ 0x7d34eeb1
		expedition["maze"] = CorridorMaze.braid(
			map, corridors, expedition["spurs"], phase, RoomCatalog.KEYS[biome], maze_rng, dice)
		expedition["halls"] = halls.keys()
		expedition["hall_roles"] = halls
		expedition.erase("bounds") # map.room_bounds is authoritative after objects.
		map.set_meta(TOPOLOGY_META, expedition)

	for i in range(count):
		var type_id := types[i]
		var cells: Array = room_cells[i]
		var bounds: Rect2i = map.room_bounds[i]
		if type_id != EMPTY_TYPE:
			var row: Array = catalog[type_id]
			var motif := String(row[MOTIF])
			_place_feature(map, i, cells, motif, doors, room_lanes[i], int(plans[i]["clearance"]), rng)
			_apply_room_motif(map, type_id, bounds, cells, motif, float(row[COVERAGE]), rng)
		if not lots.is_empty() and lots[i]["id"] in ["library", "homes", "market"]:
			_furnish_outpost_lot(map, int(i), str(lots[i]["id"]), cells, room_lanes[i], doors, rng)
		map.rooms.append(_representative(map, cells, bounds.get_center()))
	if mixed:
		map.start = map.rooms[order[0]] if order[0] >= 0 else expedition["node_cells"][0]
	else:
		map.start = map.rooms[0]
	var distances := map.distances(map.start)
	map.exit = _pick_exit(map, distances)
	if not lots.is_empty():
		OutpostDistricts.classify(map, district_type, lots, expedition)
		_place_district_enemies(map, room_cells, distances, rng)
	elif not showcase:
		_place_enemies(map, room_cells, distances, order[0], phase, rng)
	if mixed and map.rooms.is_empty():
		_seed_corridor_encounters(map, distances, rng)
	return map


static func _node_cells(bounds: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for rect: Rect2i in bounds:
		cells.append(rect.get_center())
	return cells


static func _mixed_hall_profile(dice: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var volume := clampf(float(dice["hall_volume"]) + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	var width := roundi(lerpf(6.5, 23.0, pow(volume, 1.7)))
	var height := roundi(lerpf(7.0, 17.0, pow(volume, 1.5)))
	var flip := rng.randf() < 0.32
	var row: Array = ["", "rect" if rng.randf() < 0.55 else "chamfer",
		height if flip else width, width if flip else height, "edge"]
	return RoomCatalog.geometry_profile(row)


static func _seed_corridor_encounters(map: DungeonMap, distances: PackedInt32Array,
		rng: RandomNumberGenerator) -> void:
	var candidates: Array[Vector2i] = []
	for i in range(distances.size()):
		if distances[i] < 12:
			continue
		@warning_ignore("integer_division")
		var here := Vector2i(i % map.size.x, i / map.size.x)
		if here != map.exit and _open_sides(map, here) >= 2:
			candidates.append(here)
	var quota := clampi(roundi(float(candidates.size()) / 42.0), 0, 6)
	while map.enemy_spawns.size() < quota and not candidates.is_empty():
		var here: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		var clear := true
		for earlier in map.enemy_spawns:
			if (earlier - here).length_squared() < 49:
				clear = false
				break
		if clear:
			map.enemy_spawns.append(here)


static func _insert_halls(types: Array[int], halls: Dictionary[int, String], phase: int,
		rng: RandomNumberGenerator) -> void:
	# Each floor makes space for two or three deliberately vacant chambers.
	# One can be the arrival; a terminal hall can end a route with no encounter.
	var count := 2 + int(rng.randf() < 0.45 + phase * 0.12)
	if rng.randf() < 0.76:
		types.push_front(EMPTY_TYPE)
		halls[0] = "lobby"
		count -= 1
	for i in range(count):
		var at := rng.randi_range(1 if halls.has(0) else 2, types.size() - 1)
		if i == count - 1 and rng.randf() < 0.55:
			at = types.size()
		for position in range(types.size() - 1, at - 1, -1):
			if halls.has(position):
				halls[position + 1] = halls[position]
				halls.erase(position)
		types.insert(at, EMPTY_TYPE)
		halls[at] = "open_hall"


static func _hall_profile(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var dimensions := Vector2i(rng.randi_range(9, 11), rng.randi_range(8, 9))
	if kind == "open_hall":
		dimensions += Vector2i(rng.randi_range(1, 2), rng.randi_range(0, 2))
	var row: Array = ["", "rect" if kind == "lobby" else "chamfer",
		dimensions.x, dimensions.y, "edge"]
	return RoomCatalog.geometry_profile(row)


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


static func _carve_room(map: DungeonMap, bounds: Rect2i, room_index: int, plan: Dictionary,
		lane: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var offset := Vector2i(x, y)
			var kind := RoomGeometry.classify(plan, offset)
			if kind == 0:
				continue
			var cell := bounds.position + offset
			map.carve(cell)
			map.room_at[cell] = map.room_types[room_index]
			map.room_index_at[cell] = room_index
			cells.append(cell)
			if kind == 2:
				lane[cell] = true
	return cells


static func _wire_showcase(map: DungeonMap, edges: Array[Vector2i], doors: Dictionary[Vector2i, bool],
		columns: int, rng: RandomNumberGenerator) -> void:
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
	for i in range(mini(spare.size(), 7)):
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


static func _connect_expedition(map: DungeonMap, edge: Vector2i, slots: Array, bounds: Array,
		doors: Dictionary[Vector2i, bool], narrow: bool, rng: RandomNumberGenerator,
		dice: Dictionary, bands: Array) -> Dictionary:
	var grid_a: Vector2i = slots[edge.x]
	var grid_b: Vector2i = slots[edge.y]
	var horizontal := grid_a.y == grid_b.y
	var swap_order := grid_a.x > grid_b.x if horizontal else grid_a.y > grid_b.y
	var left: Rect2i = bounds[edge.y if swap_order else edge.x]
	var right: Rect2i = bounds[edge.x if swap_order else edge.y]
	var a := left.position if left.size == Vector2i.ONE else _pick_port(map, left, horizontal, true, rng)
	var b := right.position if right.size == Vector2i.ONE else _pick_port(map, right, horizontal, false, rng)
	doors[a] = true
	doors[b] = true
	var gutter_a := left.end.x if horizontal else left.end.y
	var gutter_b := right.position.x if horizontal else right.position.y
	var path: Array[Vector2i] = []
	var middle := gutter_a if gutter_b - gutter_a <= 2 else rng.randi_range(gutter_a + 1, gutter_b - 2)
	# Two protected interior routing lanes allow a genuine dogleg independent
	# of the room-port offsets. Adjacent grid bands never share a routing lane.
	var bending := lerpf(0.10, 0.97, float(dice.get("bend", 0.76))) if not dice.is_empty() else 0.76
	if gutter_b - gutter_a >= 8 and rng.randf() < bending:
		var first_lane := rng.randi_range(gutter_a + 1, mini(middle, gutter_b - 5))
		var second_lane := rng.randi_range(maxi(first_lane + 2, mini(middle + 1, gutter_b - 2)), gutter_b - 2)
		var cross_a := a.y if horizontal else a.x
		var cross_b := b.y if horizontal else b.x
		var low := mini(left.position.y, right.position.y) if horizontal else mini(left.position.x, right.position.x)
		var high := maxi(left.end.y, right.end.y) if horizontal else maxi(left.end.x, right.end.x)
		if not bands.is_empty():
			var band: Rect2i = bands[edge.x]
			low = (band.position.y if horizontal else band.position.x) + 1
			high = (band.end.y if horizontal else band.end.x) - 1
		var offsets: Array[int] = []
		for cross in range(maxi(low, cross_a - 5), mini(high, cross_a + 6)):
			if absi(cross - cross_a) >= 2 and absi(cross - cross_b) >= 2:
				offsets.append(cross)
		if not offsets.is_empty():
			var turn := offsets[rng.randi_range(0, offsets.size() - 1)]
			var first := _in_lane(first_lane, cross_a, horizontal)
			var second := _in_lane(first_lane, turn, horizontal)
			var third := _in_lane(second_lane, turn, horizontal)
			var fourth := _in_lane(second_lane, cross_b, horizontal)
			_append_segment(path, a, first)
			_append_segment(path, first, second)
			_append_segment(path, second, third)
			_append_segment(path, third, fourth)
			_append_segment(path, fourth, b)
	if path.is_empty():
		var first := _in_lane(middle, a.y if horizontal else a.x, horizontal)
		var second := _in_lane(middle, b.y if horizontal else b.x, horizontal)
		_append_segment(path, a, first)
		_append_segment(path, first, second)
		_append_segment(path, second, b)
	var wide := ExpeditionTopology.wide_corridor_probability(RoomCatalog.KEYS[map.biome])
	if not dice.is_empty():
		wide = clampf(wide + (float(dice["width"]) - 0.5) * 0.70, 0.04, 0.93)
	var width := 1 if narrow or rng.randf() < 1.0 - wide else 2
	var shoulder_sign := 1 if rng.randi_range(0, 1) == 1 else -1
	for i in range(path.size()):
		var cell := path[i]
		map.carve(cell)
		if width > 1 and i > 2 and i < path.size() - 3 and not left.has_point(cell) and not right.has_point(cell):
			var along := cell - path[i - 1]
			var alternate := cell + Vector2i(-along.y, along.x) * shoulder_sign
			if map.contains(alternate) and not left.has_point(alternate) and not right.has_point(alternate):
				map.carve(alternate)
	return {"edge": edge, "path": path, "width": width}


static func _in_lane(depth: int, cross: int, horizontal: bool) -> Vector2i:
	return Vector2i(depth, cross) if horizontal else Vector2i(cross, depth)


# These are actual blind alleys, not graph nodes or tiny fake rooms. Grow
# straight or slightly bent arms only where the new floor cannot touch any
# preexisting floor except at their junction. Leave two border tiles intact.
static func _carve_spurs(map: DungeonMap, corridors: Array[Dictionary], goal: int,
		rng: RandomNumberGenerator) -> Array:
	var candidates: Array[Vector2i] = []
	for corridor in corridors:
		var path: Array = corridor["path"]
		for i in range(4, path.size() - 4):
			var cell: Vector2i = path[i]
			if not map.room_index_at.has(cell) and _open_sides(map, cell) == 2:
				candidates.append(cell)
	var spurs: Array = []
	while spurs.size() < goal and not candidates.is_empty():
		var origin: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		if _open_sides(map, origin) != 2:
			continue
		var offset := rng.randi_range(0, 3)
		for direction_index in range(4):
			var direction: Vector2i = SPUR_DIRECTIONS[(direction_index + offset) % 4]
			var arm: Array[Vector2i] = [origin]
			var cursor := origin
			var desired := rng.randi_range(3, 8)
			for i in range(desired):
				if i == 2 and rng.randf() < 0.68:
					var sideways := Vector2i(-direction.y, direction.x)
					if rng.randf() < 0.5:
						sideways = -sideways
					if _spur_cell_clear(map, cursor + sideways, origin):
						direction = sideways
					elif _spur_cell_clear(map, cursor - sideways, origin):
						direction = -sideways
				var next := cursor + direction
				if not _spur_cell_clear(map, next, origin if i == 0 else MISSING):
					break
				arm.append(next)
				cursor = next
			if arm.size() < 4:
				continue
			for i in range(1, arm.size()):
				map.carve(arm[i])
			spurs.append(arm)
			break
	return spurs


static func _open_sides(map: DungeonMap, cell: Vector2i) -> int:
	var count := 0
	for direction in SPUR_DIRECTIONS:
		count += int(map.is_floor(cell + direction))
	return count


static func _spur_cell_clear(map: DungeonMap, cell: Vector2i, junction: Vector2i) -> bool:
	if not Rect2i(Vector2i(2, 2), map.size - Vector2i(4, 4)).has_point(cell) \
			or map.room_index_at.has(cell) or map.is_floor(cell):
		return false
	for direction in SPUR_DIRECTIONS:
		var next := cell + direction
		if next != junction and map.is_floor(next):
			return false
	return true


static func _append_segment(path: Array[Vector2i], start: Vector2i, end: Vector2i) -> void:
	if path.is_empty():
		path.append(start)
	var cell := start
	var step := (end - start).sign()
	while cell != end:
		cell += step
		path.append(cell)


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
		doors: Dictionary[Vector2i, bool], lane: Dictionary[Vector2i, bool], clearance: int,
		rng: RandomNumberGenerator) -> void:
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
				if not memberships.has(tile) or doors.has(tile) or lane.has(tile):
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
			_commit_feature(map, room_index, p, lane.keys(), clearance)
			return
	# If all interior reservations cut circulation, a generated side alcove
	# may host the object, but may not enlarge the room outside its role.
	var role := RoomCatalog.geometry_profile(RoomCatalog.get_rooms(map.biome)[type_id])
	for direction in DungeonMap.DIRECTIONS:
		var lateral := Vector2i(-direction.y, direction.x)
		for cell: Vector2i in cells:
			if not memberships.has(cell + lateral) or memberships.has(cell + direction) or memberships.has(cell + lateral + direction):
				continue
			var near := cell + direction
			var far := cell + direction * 2 + lateral
			var p := Rect2i(near.min(far), FEATURE_SIZE)
			var extended := bounds.merge(p)
			var aspect := float(extended.size.x) / float(extended.size.y)
			if extended.size != extended.size.clamp(role["minimum"], role["maximum"]) \
					or aspect < float(role["aspect_min"]) or aspect > float(role["aspect_max"]):
				continue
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
			map.room_bounds[room_index] = extended
			_commit_feature(map, room_index, p, lane.keys(), clearance)
			return
	push_error("Could not safely reserve a feature for semantic room %s." % room_index)


static func _commit_feature(map: DungeonMap, room_index: int, footprint: Rect2i,
		lane: Array[Vector2i], clearance: int) -> void:
	map.add_object(FieldObject.new(map.biome, room_index, map.room_types[room_index], footprint))
	map.features.append({
		"cell": footprint.position,
		"type": map.room_types[room_index],
		"size": footprint.size,
		"room_index": room_index,
		"lane": lane,
		"clearance": clearance,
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
	if best == map.start and not map.room_at.has(map.start):
		for index in range(distances.size()):
			if distances[index] > longest:
				longest = distances[index]
				@warning_ignore("integer_division")
				best = Vector2i(index % map.size.x, index / map.size.x)
	return best


static func _place_enemies(map: DungeonMap, room_cells: Array[Array], distances: PackedInt32Array,
		start_index: int, phase: int, rng: RandomNumberGenerator) -> void:
	var candidates: Array[int] = []
	for i in range(room_cells.size()):
		if i != start_index and map.room_types[i] != EMPTY_TYPE:
			candidates.append(i)
	var count_goal := mini(candidates.size(), 5 + phase * 2 + rng.randi_range(0, 2))
	while map.enemy_spawns.size() < count_goal and not candidates.is_empty():
		var index: int = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		var positions: Array[Vector2i] = []
		for p: Vector2i in room_cells[index]:
			if map.is_floor(p) and p != map.exit and distances[map.index(p)] >= 6:
				positions.append(p)
		if not positions.is_empty():
			map.enemy_spawns.append(positions[rng.randi_range(0, positions.size() - 1)])


static func _place_district_enemies(map: DungeonMap, rooms: Array[Array], distances: PackedInt32Array,
		rng: RandomNumberGenerator) -> void:
	for cells in rooms:
		var positions: Array[Vector2i] = []
		for tile: Vector2i in cells:
			if map.district_at.get(tile, "") in DistrictRoutines.SKELETON and map.is_floor(tile) \
					and tile != map.exit and distances[map.index(tile)] >= 6:
				positions.append(tile)
		if not positions.is_empty():
			map.enemy_spawns.append(positions[rng.randi_range(0, positions.size() - 1)])


static func _furnish_outpost_lot(map: DungeonMap, index: int, district: String, cells: Array,
		lane: Dictionary, doors: Dictionary, rng: RandomNumberGenerator) -> void:
	var kind := FieldObject.HOME_BOOKSHELF if district == "library" else (
		FieldObject.HOME_BENCH if district == "market" else FieldObject.HOME_CHAIR)
	var free: Array[Vector2i] = []
	var membership: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		if map.is_floor(cell):
			free.append(cell)
			membership[cell] = true
	var candidates := free.duplicate()
	while not candidates.is_empty():
		var tile: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		if lane.has(tile) or doors.has(tile) or tile == map.room_bounds[index].get_center():
			continue
		var wall := false
		for delta in DungeonMap.DIRECTIONS:
			if not map.is_surface(tile + delta):
				wall = true
		if not wall or not _stays_connected(free, membership, Rect2i(tile, Vector2i.ONE)):
			continue
		map.add_object(FieldObject.new(map.biome, -1, kind, Rect2i(tile, Vector2i.ONE)))
		break
