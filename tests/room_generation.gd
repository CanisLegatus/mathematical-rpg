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
		var showcase := RoomDungeon.generate(biome, 1, 20261204, true)
		_assert_map(showcase, catalog, 0, true)
		total += 1
		var copy := RoomDungeon.generate(biome, 1, 20261204, true)
		_check(_same_map(showcase, copy), "Showcase replay is deterministic")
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
				seen_counts[map.room_types.size()] = true
				seen_type_orders[hash(map.room_types)] = true
				if seed_number < 2:
					_check(_same_map(map, RoomDungeon.generate(biome, floor_number, seed_value)), "Normal replay is deterministic")
			_check(seen_counts.size() >= 2, "Procedural runs vary their room count")
			_check(seen_type_orders.size() >= 8, "Procedural runs vary their weighted layouts")
	if _failures == 0:
		print("SEMANTIC_ROOMS_OK: %s checks in %s maps" % [_checks, total])
	quit(1 if _failures else 0)


func _same_map(a: DungeonMap, b: DungeonMap) -> bool:
	return a.biome == b.biome and a.tiles == b.tiles and a.size == b.size and a.room_types == b.room_types \
		and a.room_bounds == b.room_bounds and a.room_at == b.room_at and a.features == b.features \
		and a.room_floor_motifs == b.room_floor_motifs and a.room_index_at == b.room_index_at \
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
	_check(map.features.size() == map.room_types.size(), "Every room owns a solid feature: " + stamp)
	var types: Dictionary[int, int] = {}
	var expected := 0
	for i in range(map.room_types.size()):
		var type_id: int = map.room_types[i]
		var row: Array = catalog[type_id]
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
		if map.is_floor(cell):
			var index := map.room_index_at[cell]
			room_floor_counts[index] = room_floor_counts.get(index, 0) + 1
	for i in range(map.room_types.size()):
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
		for y in range(footprint.y):
			for x in range(footprint.x):
				var cell := feature_cell + Vector2i(x, y)
				_check(map.contains(cell) and not map.is_floor(cell) and map.room_at.get(cell, -1) == type_id \
					and map.room_index_at.get(cell, -1) == index, "Feature occupies four blocked cells owned by the correct room")
	var spawns: Dictionary = {}
	for spawn in map.enemy_spawns:
		_check(map.is_floor(spawn) and distances[map.index(spawn)] >= 6 and spawn != map.exit and not spawns.has(spawn), "Adversary spawn on unique reachable floor away from arrival")
		spawns[spawn] = true
	if showcase:
		_check(map.room_types.size() == 16 and types.size() == 16 and map.enemy_spawns.is_empty(), "Showcase has 16 types and no enemies")
	else:
		var limits: Vector2i = RoomDungeon.PHASE_COUNTS[phase]
		_check(map.room_types.size() >= limits.x and map.room_types.size() <= limits.y, "Phase determines room-count range")
		_check(not map.enemy_spawns.is_empty(), "Regular floors have enemy spawns")


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 30:
			push_error(label)
	return condition
