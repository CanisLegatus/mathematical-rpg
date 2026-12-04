extends SceneTree

const SETTINGS: DungeonSettings = preload("res://data/dungeon.tres")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const REGULAR: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")
const WORLD_SEEDS := [42, 56013, -91307]

var _errors := 0
var _portal_count := 0
var _sectors := 0
var _preview: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		if _errors <= 35:
			push_error(message)


func _run() -> void:
	var started := Time.get_ticks_msec()
	_check_dice_distribution()
	var results: Array[Dictionary] = []
	for sample in range(192):
		var biome := sample % RoomCatalog.KEYS.size()
		var floor_number := 1 + (sample % 5) * 2
		var seed := 421913 + sample * 19217
		var map := SectorLayouts.generate(biome, floor_number, seed)
		var data := RoomDungeon.topology(map)
		var roll := SectorLayouts.roll(seed, floor_number)
		_check(map.biome == biome and map.is_floor(map.start) and map.is_floor(map.exit), "Each plan keeps the site biome and reachable endpoints")
		_check(data.get(SectorLayouts.KEY) == roll, "Actual layout records the individual dice")
		_check(not data.has("sector_style") and not data.has("style"), "New sectors have no whole-plan style selector")
		var stats := _stats(map)
		results.append(stats)
		_check(stats["furnished"] == roll["furnished"] and stats["empty"] == roll["vacant"], "Dice produce the intended real furnished rooms and vacant halls")
		_check(data["node_rooms"].count(-1) == roll["junctions"], "Junctions are not stamped into the hall registry")
		var order: Array = data["node_rooms"]
		for i in range(order.size()):
			if order[i] < 0:
				var p: Vector2i = data["node_cells"][i]
				_check(map.is_floor(p) and not map.room_index_at.has(p), "A corridor junction is only corridor floor")
		var distances := map.distances(map.start)
		_check(distances.size() - distances.count(-1) == stats["walkable"], "No disconnected rooms, aisle nodes, or blind alleys")
		if sample % 24 == 0:
			var replay := SectorLayouts.generate(biome, floor_number, seed)
			_check(replay.tiles == map.tiles and RoomDungeon.topology(replay) == data, "Full geometry replay is deterministic")
			var unpacked := ExpeditionSave.decode_local(ExpeditionSave.encode_local(map, []), REGULAR, ELITE, BALANCE)
			var restored: DungeonMap = unpacked.get("map")
			_check(restored != null and restored.tiles == map.tiles and restored.rooms == map.rooms
				and RoomDungeon.topology(restored) == data, "Saved sectors preserve exact geometry and dice")
	_measure(results)
	_assert_individual_influence()
	_assert_old_snapshot()
	for seed: int in WORLD_SEEDS:
		_exercise_world(seed)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not _preview.is_empty():
		_svg(args[0])
	if _errors == 0:
		print("SECTOR_LAYOUTS_OK: %d real world gates / %d sectors / %d independent samples / %d ms" %
			[_portal_count, _sectors, results.size(), Time.get_ticks_msec() - started])
	quit(int(_errors > 0))


func _check_dice_distribution() -> void:
	var unique: Dictionary = {}
	var combinations: Dictionary = {}
	for seed in range(1000):
		var stats := SectorLayouts.roll(seed, 3)
		_check(SectorLayouts.roll(seed, 3) == stats, "Independent dice replay exactly")
		var channels: Array = [stats["spacing"], stats["bend"], stats["braid"], stats["blind"]]
		unique[hash(channels)] = true
		var bits := 0
		for i in range(channels.size()):
			bits += (1 << i) if float(channels[i]) >= 0.5 else 0
		combinations[bits] = combinations.get(bits, 0) + 1
	_check(unique.size() > 990 and combinations.size() == 16, "Inputs are not six tickets or named style bins")
	for count: int in combinations.values():
		_check(count > 31, "All high/low combinations arise naturally, not only correlated extremes")


func _assert_individual_influence() -> void:
	var small := 0
	var large := 0
	var weak_braids := 0
	var dense_braids := 0
	var low_spurs := 0
	var high_spurs := 0
	var low_bends := 0
	var high_bends := 0
	for i in range(12):
		var seed := 34371 + i * 713
		var base := SectorLayouts.roll(seed, 3)
		base.merge({"furnished": 3, "vacant": 2, "junctions": 5}, true)
		var changed := base.duplicate()
		base["spacing"] = 0.14
		changed["spacing"] = 0.86
		var a := RoomDungeon.generate(i % 8, 3, seed, false, base)
		var b := RoomDungeon.generate(i % 8, 3, seed, false, changed)
		small += a.size.x * a.size.y
		large += b.size.x * b.size.y
		base["spacing"] = 0.56
		changed = base.duplicate()
		base["braid"] = 0.0
		changed["braid"] = 1.0
		a = RoomDungeon.generate(i % 8, 3, seed, false, base)
		b = RoomDungeon.generate(i % 8, 3, seed, false, changed)
		weak_braids += RoomDungeon.topology(a)["maze"]["links"].size()
		dense_braids += RoomDungeon.topology(b)["maze"]["links"].size()
		base["braid"] = 0.43
		changed = base.duplicate()
		base["blind"] = 0.0
		changed["blind"] = 1.0
		a = RoomDungeon.generate(i % 8, 3, seed, false, base)
		b = RoomDungeon.generate(i % 8, 3, seed, false, changed)
		low_spurs += RoomDungeon.topology(a)["spurs"].size()
		high_spurs += RoomDungeon.topology(b)["spurs"].size()
		base["blind"] = 0.44
		changed = base.duplicate()
		base["bend"] = 0.0
		changed["bend"] = 1.0
		a = RoomDungeon.generate(i % 8, 3, seed, false, base)
		b = RoomDungeon.generate(i % 8, 3, seed, false, changed)
		low_bends += _main_bends(a)
		high_bends += _main_bends(b)
	_check(large > small * 1.35, "Spacing die changes physical extent while counts are held equal")
	_check(weak_braids == 0 and dense_braids >= 16, "Braid die independently changes actual alternate routes")
	_check(low_spurs == 0 and high_spurs >= 30, "Blind die independently changes physical dead-end branches")
	_check(high_bends > low_bends * 1.28, "Bend die independently changes centerline turns")
	print("DICE_AXES area=%d→%d, links=%d→%d, spurs=%d→%d, bends=%d→%d" %
		[small, large, weak_braids, dense_braids, low_spurs, high_spurs, low_bends, high_bends])


func _assert_old_snapshot() -> void:
	# Previous saves used a style tag; decoding still restores the original
	# floor and metadata without running the dice generator on that sector.
	var legacy := DungeonMap.new(Vector2i(12, 12))
	legacy.start = Vector2i(3, 5)
	legacy.exit = Vector2i(7, 5)
	legacy.biome = 1
	for x in range(3, 8):
		legacy.carve(Vector2i(x, 5))
	legacy.set_meta(RoomDungeon.TOPOLOGY_META, {&"sector_style": "straight"})
	var old_payload := ExpeditionSave.encode_local(legacy, [])
	var opened := ExpeditionSave.decode_local(old_payload, REGULAR, ELITE, BALANCE)
	var restored: DungeonMap = opened.get("map")
	_check(restored != null and restored.tiles == legacy.tiles
		and RoomDungeon.topology(restored).get(&"sector_style") == "straight"
		and not RoomDungeon.topology(restored).has(SectorLayouts.KEY), "Old snapshots keep their exact topology untouched")


func _stats(map: DungeonMap) -> Dictionary:
	var net := RoomDungeon.topology(map)
	var corridors: Array = net["corridors"]
	var maze: Dictionary = net["maze"]
	var floor_total := 0
	var halls := map.room_types.count(RoomDungeon.EMPTY_TYPE)
	var corridor_floor := 0
	var tips := 0
	for i in range(map.tiles.size()):
		@warning_ignore("integer_division")
		var cell := Vector2i(i % map.size.x, i / map.size.x)
		if not map.is_floor(cell):
			continue
		floor_total += 1
		if not map.room_index_at.has(cell) and not map.portals.has(cell):
			corridor_floor += 1
			var sides := 0
			for axis: Vector2i in DungeonMap.DIRECTIONS:
				sides += int(map.is_floor(cell + axis))
			tips += int(sides == 1)
	var mean_length := 0.0
	var shortest := 999
	for c: Dictionary in corridors:
		var length: int = c["path"].size() - 1
		mean_length += float(length) / corridors.size()
		shortest = mini(shortest, length)
	var node_count: int = net["node_rooms"].size()
	return {
		"furnished": map.rooms.size() - halls, "empty": halls,
		"walkable": floor_total, "corridor": corridor_floor,
		"corridor_fraction": float(corridor_floor) / maxi(floor_total, 1),
		"rings": maze["links"].size() + maxi(0, corridors.size() - node_count + 1),
		"braids": maze["links"].size(), "spurs": net["spurs"].size(), "tips": tips,
		"span": map.size, "shortest": shortest, "mean_length": mean_length,
		"area": map.size.x * map.size.y, "bends": _main_bends(map),
	}


func _main_bends(map: DungeonMap) -> int:
	var bends := 0
	for c: Dictionary in RoomDungeon.topology(map)["corridors"]:
		var path: Array = c["path"]
		for i in range(2, path.size()):
			bends += int(path[i] - path[i - 1] != path[i - 1] - path[i - 2])
	return bends


func _measure(results: Array[Dictionary]) -> void:
	var hybrids := 0
	var single := 0
	var clustered := 0
	var winding := 0
	var huge := 0
	var packed_corridors := 0
	var areas: Array[int] = []
	var rings: Array[int] = []
	var fraction := 0.0
	for m: Dictionary in results:
		var rooms: int = m["furnished"] + m["empty"]
		var ratio: float = m["corridor_fraction"]
		fraction += ratio
		hybrids += int(rooms >= 2 and ratio >= 0.08 and ratio <= 0.82)
		single += int(m["furnished"] == 0 and m["empty"] == 1 and m["corridor"] == 0)
		clustered += int(rooms >= 2 and rooms <= 4 and m["area"] < 2800 and m["mean_length"] <= 11.0)
		winding += int(m["rings"] >= 5 and m["bends"] >= 18 and m["tips"] >= 2)
		huge += int(m["area"] >= 9000 and m["walkable"] >= 850)
		packed_corridors += int(ratio >= 0.65)
		areas.append(m["area"])
		rings.append(m["rings"])
	areas.sort()
	rings.sort()
	_check(hybrids >= results.size() * 0.56, "Most real layouts are hybrids, not isolated families")
	_check(single > 0 and single < 12 and clustered >= 3 and winding >= 9 and huge >= 3 and packed_corridors >= 8,
		"Both ends of continuous geometry distributions show up naturally")
	print("DICE_GEOMETRY hybrid=%d/%d single=%d compact=%d winding=%d large=%d corridor-heavy=%d mean-corridor-share=%.2f area=%d/%d/%d rings=%d/%d/%d" %
		[hybrids, results.size(), single, clustered, winding, huge, packed_corridors, fraction / results.size(),
		areas[0], areas[areas.size() >> 1], areas[-1], rings[0], rings[rings.size() >> 1], rings[-1]])


func _exercise_world(seed: int) -> void:
	var world := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true, false)
	var chosen: Array[Vector3i] = []
	if seed == WORLD_SEEDS[0]:
		chosen = _adjacent_sample(world)
	var receipts: Dictionary[Vector3i, Dictionary] = {}
	for z in range(WorldAtlas.SIZE.z):
		for y in range(WorldAtlas.SIZE.y):
			for x in range(WorldAtlas.SIZE.x):
				var at := Vector3i(x, y, z)
				if not world.global_map.has_sector(at):
					continue
				var local := world._get_sector(at)
				if local.is_empty():
					_check(false, "Occupied world sector has a map")
					continue
				var map: DungeonMap = local["map"]
				_sectors += 1
				_check(map.portals.size() == world.global_map.neighbors(at).size(), "All world links have a physical gateway at %s / %s" % [seed, at])
				_portal_count += map.portals.size()
				var destinations := {}
				for at_destination: Vector3i in map.portals.values():
					destinations[at_destination] = true
				receipts[at] = destinations
				# Open regular/exterior doors only for graph verification.
				for door: DungeonDoor in map.doors.values():
					door.state = DungeonDoor.State.OPEN
				var seen := {map.start: true}
				var queue: Array[Vector2i] = [map.start]
				var i := 0
				while i < queue.size():
					var p := queue[i]
					i += 1
					for d in DungeonMap.DIRECTIONS:
						var q := p + d
						if map.is_floor(q) and not map.portals.has(q) and not seen.has(q):
							seen[q] = true
							queue.append(q)
				for gate: Vector2i in map.portals:
					var has_approach := false
					for d in DungeonMap.DIRECTIONS:
						has_approach = has_approach or seen.has(gate + d)
					_check(has_approach, "Every gate is approachable without another automatic transition at %s / %s" % [seed, at])
				var accessible := map.distances(map.start)
				_check(queue.size() + map.portals.size() + accessible.count(-1) == map.tiles.size(),
					"Stairs and gateways do not cut off floor")
				if at in chosen:
					_preview.append({"at": at, "map": map, "stats": _stats(map), "order": chosen.find(at)})
				world._residents.erase(at)
	for from: Vector3i in receipts:
		for to: Vector3i in receipts[from]:
			_check(receipts.get(to, {}).has(from), "Physical world gateways and stairs are reciprocal")


func _adjacent_sample(world: WorldState) -> Array[Vector3i]:
	# Entirely rebuildable: take the first six top-layer nodes in BFS order
	# around the origin; do not filter by map geometry or rolled inputs.
	var chosen: Array[Vector3i] = [WorldAtlas.ORIGIN]
	var next := 0
	while chosen.size() < 6 and next < chosen.size():
		var here: Vector3i = chosen[next]
		next += 1
		var neighbors := world.global_map.neighbors(here)
		neighbors.sort()
		for neighbor: Vector3i in neighbors:
			if neighbor.z == here.z and neighbor not in chosen:
				chosen.append(neighbor)
				if chosen.size() == 6:
					break
	return chosen


func _svg(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Open layout preview")
		return
	_preview.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	file.store_string("<svg xmlns='http://www.w3.org/2000/svg' width='1230' height='1050'><rect width='100%' height='100%' fill='#151923'/><text x='32' y='42' fill='#f1ecda' font-family='sans-serif' font-size='29'>MRPG · Соседи на одном уровне</text><text x='32' y='69' fill='#b7c1bc' font-family='sans-serif' font-size='15'>Мир №42 · первые 6 участков по переходам от старта, без отбора по форме</text><text x='32' y='93' fill='#b7c1bc' font-family='sans-serif' font-size='14'>Кремовый: тематические комнаты · серый: пустые залы · бирюзовый: переходы · зелёный: старт · синий: новые связи</text>")
	for i in range(_preview.size()):
		var entry: Dictionary = _preview[i]
		var map: DungeonMap = entry["map"]
		var stats: Dictionary = entry["stats"]
		var at: Vector3i = entry["at"]
		var x := 32 + (i % 2) * 605
		var y := 128 + (i >> 1) * 303
		var scale := minf(510.0 / map.size.x, 215.0 / map.size.y)
		file.store_string("<g transform='translate(%d %d)'><text fill='#f1ecda' font-family='sans-serif' font-size='18'>%s · (%d, %d, %d) · %d × %d</text>" %
			[x, y, RoomCatalog.KEYS[map.biome], at.x, at.y, at.z, map.size.x, map.size.y])
		file.store_string("<text y='22' fill='#b7c1bc' font-family='sans-serif' font-size='14'>комнаты %d · пустые залы %d · коридоры %.0f%% · кольца %d · тупики %d</text><g transform='translate(0 33) scale(%f)'>" %
			[stats["furnished"], stats["empty"], stats["corridor_fraction"] * 100.0, stats["rings"], stats["tips"], scale])
		for j in range(map.tiles.size()):
			var c := Vector2i(j % map.size.x, floori(float(j) / map.size.x))
			if not map.is_surface(c):
				continue
			var tint := "#536578"
			if map.room_index_at.has(c):
				tint = "#858a91" if map.room_at[c] == RoomDungeon.EMPTY_TYPE else "#c1a477"
			if map.object_at(c) != null:
				tint = "#55402b"
			if map.portals.has(c):
				tint = "#65f5eb"
			if c == map.start:
				tint = "#c2ef6a"
			file.store_string("<rect x='%d' y='%d' width='1' height='1' fill='%s'/>" % [c.x, c.y, tint])
		for link: Dictionary in RoomDungeon.topology(map)["maze"]["links"]:
			var points: Array[String] = []
			for c: Vector2i in link["path"]:
				points.append("%s,%s" % [c.x + 0.5, c.y + 0.5])
			file.store_string("<polyline points='%s' stroke='#9bb4ff' stroke-width='0.50' fill='none'/>" % " ".join(points))
		file.store_string("</g></g>")
	file.store_string("</svg>")
