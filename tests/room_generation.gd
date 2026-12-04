extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var total := 0
	for biome in range(RoomCatalog.KEYS.size()):
		var catalog := RoomCatalog.get_rooms(biome)
		_check(catalog.size() == 16, "Every biome has all 16 catalog entries")
		if catalog.is_empty():
			continue
		_assert_geometry_profiles(catalog)
		var showcase := RoomDungeon.generate(biome, 1, 20261204, true)
		_assert_map(showcase, catalog, 0, true)
		total += 1
		var copy := RoomDungeon.generate(biome, 1, 20261204, true)
		_check(_same_map(showcase, copy), "Showcase replay is deterministic")
		_check(RoomDungeon.topology(showcase).is_empty(), "Showcase stays independent of expedition topology")
		var biome_key: String = RoomCatalog.KEYS[biome]
		var seen_styles: Dictionary[String, int] = {}
		var seen_lengths: Dictionary[int, bool] = {}
		var main_corridors := 0
		var broad_main_corridors := 0
		var crossroads := 0
		var seen_widths: Dictionary[int, bool] = {}
		var seen_halls := false
		var seen_no_halls := false
		var seen_cycle := false
		var seen_empty_plan_space := false
		for phase in range(3):
			var floor_number: int = [1, 4, 8][phase]
			_check(RoomDungeon.phase_for_floor(floor_number) == phase, "floor selects the correct phase")
			var weights := RoomDungeon.weights_for_floor(biome, floor_number)
			var next_weights := RoomDungeon.weights_for_floor(biome, floor_number + 1)
			for i in range(catalog.size()):
				var base: int = catalog[i][RoomCatalog.WEIGHTS][phase]
				var cap: int = catalog[i][RoomCatalog.CAPS][phase]
				if base == 0 or cap == 0:
					_check(weights[i] == 0 and next_weights[i] == 0, "Floor modulation preserves excluded types")
				else:
					_check(weights[i] >= base * 82 and weights[i] <= base * 118, "Floor modulation remains inside ±18%")
					_check(weights[i] != next_weights[i], "Adjacent floors within one phase have different weights")
			var seen_counts: Dictionary[int, bool] = {}
			var seen_type_orders: Dictionary[int, bool] = {}
			for seed_number in range(16):
				var seed_value := -99887 + seed_number * 81920503
				var map := RoomDungeon.generate(biome, floor_number, seed_value)
				total += 1
				_assert_map(map, catalog, phase, false)
				var network := _assert_topology(map)
				var style: String = network.get("style", "")
				seen_styles[style] = seen_styles.get(style, 0) + 1
				var halls: Array = network.get("halls", [])
				var links: Array = network.get("links", [])
				var terminals: Array = network.get("terminals", [])
				var degrees: Dictionary[int, int] = {}
				for link: Vector2i in links:
					degrees[link.x] = degrees.get(link.x, 0) + 1
					degrees[link.y] = degrees.get(link.y, 0) + 1
				crossroads += degrees.values().count(4)
				seen_halls = seen_halls or not halls.is_empty()
				seen_no_halls = seen_no_halls or halls.is_empty()
				seen_cycle = seen_cycle or links.size() >= map.rooms.size()
				seen_empty_plan_space = seen_empty_plan_space or _unused_grid_space(network.get("slots", []))
				for hall_path: Dictionary in network.get("corridors", []):
					var path: Array = hall_path["path"]
					seen_lengths[path.size()] = true
					var width: int = hall_path["width"]
					seen_widths[width] = true
					var edge: Vector2i = hall_path["edge"]
					if edge.x not in terminals and edge.y not in terminals:
						main_corridors += 1
						broad_main_corridors += int(width == 2)
				seen_counts[map.room_types.size()] = true
				seen_type_orders[hash(map.room_types)] = true
				if seed_number < 2:
					_check(_same_map(map, RoomDungeon.generate(biome, floor_number, seed_value)), "Normal replay is deterministic")
			_check(seen_counts.size() >= 2, "Procedural runs vary their room count")
			_check(seen_type_orders.size() >= 8, "Procedural runs vary their weighted layouts")
		_check(seen_styles.size() >= 2 and seen_empty_plan_space, "Expeditions have varied, non-rectangular room graphs")
		_check(seen_lengths.size() >= 3 and seen_widths.size() >= 2, "Corridors vary in both length and physical width")
		_check(seen_halls and seen_no_halls, "Empty halls are present on some seeds but not required on all")
		_check(seen_cycle, "Some expeditions contain true alternate routes")
		if biome_key == "lumber" or biome_key == "outcast":
			var broad_rate := float(broad_main_corridors) / float(maxi(main_corridors, 1))
			if biome_key == "lumber":
				_check(seen_styles.get("junctions", 0) > seen_styles.get("meander", 0) and crossroads > 0,
					"Lumberjack expeditions favor actual crossroads over winding tracks")
				_check(broad_rate > 0.60, "Lumberjack main hauling routes are usually broad")
			else:
				_check(seen_styles.get("meander", 0) > seen_styles.get("junctions", 0) and seen_styles.get("detour", 0) > 0,
					"Outcast expeditions favor winding branches but also generate loop detours")
				_check(broad_rate < 0.30, "Outcast main routes are usually narrow")
			print("%s topology: styles=%s crossroads=%s wide mains=%s/%s" %
				[biome_key, seen_styles, crossroads, broad_main_corridors, main_corridors])
	if _failures == 0:
		print("SEMANTIC_ROOMS_OK: %s checks in %s maps" % [_checks, total])
	quit(1 if _failures else 0)


func _same_map(a: DungeonMap, b: DungeonMap) -> bool:
	return a.biome == b.biome and a.tiles == b.tiles and a.size == b.size and a.room_types == b.room_types \
		and a.room_bounds == b.room_bounds and a.room_at == b.room_at and a.features == b.features \
		and a.room_floor_motifs == b.room_floor_motifs and a.room_index_at == b.room_index_at \
		and RoomDungeon.topology(a) == RoomDungeon.topology(b) \
		and a.start == b.start and a.exit == b.exit and a.enemy_spawns == b.enemy_spawns


func _assert_map(map: DungeonMap, catalog: Array, phase: int, showcase: bool) -> void:
	var stamp := "biome=%s phase=%s showcase=%s" % [map.biome, phase, showcase]
	if not _check(map.is_floor(map.start) and map.is_floor(map.exit), "Walkable endpoints: " + stamp):
		return
	_check(map.start != map.exit, "The endpoints differ: " + stamp)
	var distances := map.distances(map.start)
	var traversable := true
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			if map.is_floor(cell) and distances[map.index(cell)] == -1:
				traversable = false
				break
		if not traversable:
			break
	_check(traversable, "No floor tile is isolated: " + stamp)
	_check(map.room_bounds.size() == map.room_types.size() and map.rooms.size() == map.room_types.size(), "Room metadata aligned: " + stamp)
	var hall_count := map.room_types.count(RoomDungeon.EMPTY_TYPE)
	var semantic_count := map.room_types.size() - hall_count
	_check(map.features.size() == semantic_count, "Only semantic chambers receive solid features: " + stamp)
	var types: Dictionary[int, int] = {}
	var expected := 0
	for i in range(map.room_types.size()):
		var type_id: int = map.room_types[i]
		if type_id == RoomDungeon.EMPTY_TYPE:
			_check(not showcase and map.is_floor(map.rooms[i]), "An optional empty hall is walkable but never appears in the showcase")
			continue
		var row: Array = catalog[type_id]
		var profile := RoomCatalog.geometry_profile(row)
		var size := map.room_bounds[i].size
		var aspect := float(size.x) / float(size.y)
		_check(size == size.clamp(profile["minimum"], profile["maximum"]) and aspect >= float(profile["aspect_min"]) \
			and aspect <= float(profile["aspect_max"]), "Actual room keeps dimensional and aspect constraints")
		types[type_id] = types.get(type_id, 0) + 1
		_check(map.is_floor(map.rooms[i]) and map.room_index_at.get(map.rooms[i], -1) == i, "Room center is walkable")
		if showcase:
			_check(type_id == expected, "Showcase preserves catalog order")
		else:
			_check(row[RoomCatalog.WEIGHTS][phase] > 0 and types[type_id] <= row[RoomCatalog.CAPS][phase], "Weights and caps are enforced")
		expected += 1
	var room_decor_counts: Dictionary[int, int] = {}
	for cell: Vector2i in map.room_floor_motifs:
		_check(map.is_floor(cell) and map.room_at.get(cell, -1) == map.room_floor_motifs[cell], "Floor motif is on eligible room floor")
		var index: int = map.room_index_at.get(cell, -1)
		room_decor_counts[index] = room_decor_counts.get(index, 0) + 1
	var room_floor_counts: Dictionary[int, int] = {}
	for cell: Vector2i in map.room_index_at:
		var index := map.room_index_at[cell]
		if map.room_types[index] == RoomDungeon.EMPTY_TYPE:
			_check(map.is_floor(cell) and map.object_at(cell) == null and not map.room_floor_motifs.has(cell), "Vacant hall cells have no prop or semantic floor paint")
		if map.is_floor(cell):
			room_floor_counts[index] = room_floor_counts.get(index, 0) + 1
	for i in range(map.room_types.size()):
		if map.room_types[i] == RoomDungeon.EMPTY_TYPE:
			_check(room_floor_counts.get(i, 0) >= 30, "Empty halls are actual open rooms, not single corridor stamps")
			continue
		var coverage: int = catalog[map.room_types[i]][RoomCatalog.COVERAGE]
		var floor_count: int = room_floor_counts.get(i, 0)
		var expected_count := roundi(float(floor_count * coverage) / 100.0)
		_check(room_decor_counts.get(i, 0) == expected_count, "Room floor accents honor configured percentage")
		if coverage > 0:
			_check(room_decor_counts.get(i, 0) >= 2, "Coverage stamps multiple eligible cells per room")

	var feature_rooms: Dictionary = {}
	for feature in map.features:
		var feature_cell: Vector2i = feature["cell"]
		var index: int = feature["room_index"]
		var footprint: Vector2i = feature["size"]
		var type_id: int = feature["type"]
		_check(not feature_rooms.has(index), "No room receives two solid features")
		feature_rooms[index] = true
		_check(footprint == Vector2i(2, 2), "Feature footprint is truly 2 by 2")
		var lane: Array = feature["lane"]
		var clearance: int = feature["clearance"]
		_check(clearance >= 2 and lane.size() >= 10, "Room has a meaningful protected travel lane")
		_check(_lane_permits_square_steps(lane, clearance), "The protected route continuously supports its declared clearance")
		for cell: Vector2i in lane:
			_check(map.is_floor(cell) and not Rect2i(feature_cell, footprint).has_point(cell), "Travel lane remains separate from solid furniture")
		for y in range(footprint.y):
			for x in range(footprint.x):
				var cell := feature_cell + Vector2i(x, y)
				_check(map.contains(cell) and not map.is_floor(cell) and map.room_at.get(cell, -1) == type_id \
					and map.room_index_at.get(cell, -1) == index, "Feature occupies four blocked cells owned by the correct room")
	var spawns: Dictionary = {}
	for spawn in map.enemy_spawns:
		_check(map.is_floor(spawn) and distances[map.index(spawn)] >= 6 and spawn != map.exit and not spawns.has(spawn), "Adversary spawn on unique reachable floor away from arrival")
		_check(map.room_at.get(spawn, RoomDungeon.EMPTY_TYPE) != RoomDungeon.EMPTY_TYPE, "Empty halls do not silently spawn foes")
		spawns[spawn] = true
	if showcase:
		_check(map.room_types.size() == 16 and types.size() == 16 and map.enemy_spawns.is_empty(), "Showcase has 16 types and no enemies")
	else:
		var limits: Vector2i = RoomDungeon.PHASE_COUNTS[phase]
		_check(semantic_count >= limits.x and semantic_count <= limits.y, "Phase determines weighted room-count range independently of halls")
		_check(not map.enemy_spawns.is_empty(), "Regular floors have enemy spawns")


func _assert_topology(map: DungeonMap) -> Dictionary:
	var net := RoomDungeon.topology(map)
	var links: Array = net.get("links", [])
	var corridors: Array = net.get("corridors", [])
	var terminals: Array = net.get("terminals", [])
	var n := map.room_types.size()
	_check(n > 0 and links.size() >= n - 1 and corridors.size() == links.size() and terminals.size() >= 2,
		"Every expedition describes connected links, real corridors, and terminal branches")
	var degree: Array[int] = []
	degree.resize(n)
	degree.fill(0)
	var pairs: Dictionary[Vector2i, bool] = {}
	for edge: Vector2i in links:
		_check(edge.x != edge.y and not pairs.has(edge), "Every link connects two distinct chambers once")
		pairs[edge] = true
		degree[edge.x] += 1
		degree[edge.y] += 1
	for corridor: Dictionary in corridors:
		var edge: Vector2i = corridor["edge"]
		var path: Array = corridor["path"]
		_check(pairs.has(edge) and path.size() >= 2, "Corridor path belongs to an actual connection")
		var start_room: int = map.room_index_at.get(path[0], -1)
		var end_room: int = map.room_index_at.get(path[-1], -1)
		_check(Vector2i(mini(start_room, end_room), maxi(start_room, end_room)) == edge, "Door-to-door path meets both declared chambers")
		for i in range(path.size()):
			var cell: Vector2i = path[i]
			_check(map.is_floor(cell), "Actual corridor center remains open after furniture placement")
			if i > 0:
				var previous: Vector2i = path[i - 1]
				var step := (cell - previous).abs()
				_check(step.x + step.y == 1, "Corridor centerlines consist of cardinal movement")
	var genuine := 0
	for terminal: int in terminals:
		_check(degree[terminal] == 1, "A reserved endpoint is a graph dead end")
		if _physical_neighbors(map, terminal).size() == 1:
			genuine += 1
	_check(genuine >= 2, "At least two actual dead ends survive corridor carving")
	_check(degree.max() >= 3, "The expedition isn't a single unbranched path")
	return net


func _physical_neighbors(map: DungeonMap, indexed_room: int) -> Dictionary[int, bool]:
	var neighbors: Dictionary[int, bool] = {}
	var seen: Dictionary[Vector2i, bool] = {}
	var scan: Array[Vector2i] = []
	var room: Rect2i = map.room_bounds[indexed_room]
	for y in range(room.position.y, room.end.y):
		for x in range(room.position.x, room.end.x):
			var cell := Vector2i(x, y)
			if not map.is_floor(cell) or map.room_index_at.get(cell, -1) != indexed_room:
				continue
			for direction in DungeonMap.DIRECTIONS:
				var p := cell + direction
				if map.is_floor(p) and not seen.has(p):
					seen[p] = true
					scan.append(p)
	var cursor := 0
	while cursor < scan.size():
		var p := scan[cursor]
		cursor += 1
		var other: int = map.room_index_at.get(p, -1)
		if other >= 0:
			if other != indexed_room:
				neighbors[other] = true
			continue
		for dir in DungeonMap.DIRECTIONS:
			var q := p + dir
			if not seen.has(q) and map.is_floor(q):
				seen[q] = true
				scan.append(q)
	return neighbors


func _unused_grid_space(slots: Array) -> bool:
	if slots.is_empty():
		return false
	var lo: Vector2i = slots[0]
	var hi: Vector2i = slots[0]
	for p: Vector2i in slots:
		lo = lo.min(p)
		hi = hi.max(p)
	var size := hi - lo + Vector2i.ONE
	return size.x * size.y > slots.size()


func _lane_permits_square_steps(lane: Array, clearance: int) -> bool:
	var floor: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in lane:
		floor[cell] = true
	# Erode the lane by its declared square clearance. A contiguous set of
	# square placements means no one-cell bottleneck on the protected route.
	var placements: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in lane:
		var fits := true
		for y in range(clearance):
			for x in range(clearance):
				if not floor.has(cell + Vector2i(x, y)):
					fits = false
		if fits:
			placements[cell] = true
	if placements.size() < 3:
		return false
	var starts := placements.keys()
	var reached: Dictionary[Vector2i, bool] = {starts[0]: true}
	var queue: Array[Vector2i] = [starts[0]]
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		for direction in DungeonMap.DIRECTIONS:
			var next := here + direction
			if placements.has(next) and not reached.has(next):
				reached[next] = true
				queue.append(next)
	return reached.size() == placements.size()


func _assert_geometry_profiles(catalog: Array) -> void:
	for row: Array in catalog:
		var profile := RoomCatalog.geometry_profile(row)
		var rng := RandomNumberGenerator.new()
		rng.seed = 75161
		var silhouettes: Dictionary[int, bool] = {}
		var shapes: Dictionary[String, bool] = {}
		for i in range(24):
			var plan := RoomGeometry.sample(profile, rng)
			var size: Vector2i = plan["size"]
			var aspect := float(size.x) / float(size.y)
			_check(size == size.clamp(profile["minimum"], profile["maximum"]), "Room samples obey size bounds")
			_check(aspect >= float(profile["aspect_min"]) and aspect <= float(profile["aspect_max"]), "Room samples obey aspect bounds")
			if row[RoomCatalog.MOTIF] == "transit":
				_check(size.x > size.y and not bool(plan["swap"]), "Loop remains horizontal")
			var bits := PackedByteArray()
			for y in range(size.y):
				for x in range(size.x):
					bits.append(int(RoomGeometry.classify(plan, Vector2i(x, y)) > 0))
			silhouettes[hash([size, bits])] = true
			shapes[plan["shape"]] = true
		_check(silhouettes.size() >= 3, "Every room identity produces multiple genuine floor plans")
		if profile["shapes"].size() > 1:
			_check(shapes.size() > 1, "Flexible room roles sample compatible outline families")


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 30:
			push_error(label)
	return condition
