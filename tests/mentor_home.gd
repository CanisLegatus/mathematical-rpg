extends SceneTree

const SETTINGS := preload("res://data/dungeon.tres")
const BALANCE := preload("res://data/balance.tres")
const REGULAR := preload("res://data/skeleton.tres")
const ELITE := preload("res://data/elite.tres")

var _errors := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(why)


func _run() -> void:
	var shape_variants := {}
	var three := 0
	var four := 0
	var max_distance := 0
	var min_distance := 999
	var playable_seeds: Array[int] = []
	for seed in range(72):
		var world := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
		var map := world.map
		_check(map.is_floor(map.mentor_cell), "The generated start has a living professor: %d" % seed)
		_check(map.door_at(map.mentor_home_entry) != null and map.door_at(map.mentor_home_entry).passable()
			and map.is_floor(map.mentor_home_foyer), "House has its own traversable doorway: %d" % seed)
		# The room geometry is physically usable, not just stored metadata.
		var reachable := map.distances(map.start)
		var distance := reachable[map.index(map.mentor_home_foyer)]
		_check(distance > 0, "Home is reachable without opening a different door: %d" % seed)
		min_distance = mini(min_distance, distance)
		max_distance = maxi(max_distance, distance)
		if distance <= 8:
			playable_seeds.append(seed)
		var rooms := {}
		var shape: Array[Vector3i] = []
		for tile in map.mentor_home_floor:
			var purpose := map.mentor_home_floor[tile]
			var delta := tile - map.mentor_home_foyer
			shape.append(Vector3i(delta.x, delta.y, purpose))
			rooms[purpose] = rooms.get(purpose, 0) + 1
			_check(not map.is_floor(tile) or reachable[map.index(tile)] >= 0,
				"Every standing tile is connected in seed %d: %s" % [seed, tile])
		shape_variants[hash(shape)] = true
		_check(rooms.has(MentorHome.Room.BEDROOM) and rooms.has(MentorHome.Room.KITCHEN) 			and rooms.has(MentorHome.Room.TOILET), "The three essential rooms are present")
		var lounge := rooms.has(MentorHome.Room.LOUNGE)
		three += int(not lounge)
		four += int(lounge)
		var furniture := {}
		for prop in map.objects:
			if not prop.is_household() or prop.kind == FieldObject.CAMPFIRE or not map.mentor_home_floor.has(prop.footprint.position):
				continue
			furniture[prop.kind] = true
			var approach := false
			for dir in DungeonMap.DIRECTIONS:
				var p := prop.footprint.position + dir
				approach = approach or (map.is_floor(p) and reachable[map.index(p)] >= 0)
			_check(map.is_surface(prop.footprint.position) and not map.is_floor(prop.footprint.position)
				and approach and not prop.display_name().is_empty(), "Each solid furnishing remains approachable")
		_check(furniture.size() == (8 if lounge else 5), "Mandatory furnishings fit alongside all approaches: %d, %s" % [seed, furniture])
		if seed % 9 == 0:
			_cycle_save(world)
			var replay := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
			_check(replay.map.mentor_home_floor == map.mentor_home_floor and replay.map.tiles == map.tiles,
				"The same seed preserves the house, rooms and route")
	_check(shape_variants.size() >= 65 and three >= 10 and four >= 10, "A seeded spread varies floor shape, layout and optional lounges")
	_test_routine(playable_seeds.front())
	if _errors == 0:
		print("MENTOR_HOME_OK: %d checks · %d floorplans · %d three-room / %d four-room · %d–%d steps to door · nearby %s" %
			[_checks, shape_variants.size(), three, four, min_distance, max_distance, playable_seeds])
	quit(int(_errors > 0))


func _cycle_save(world: WorldState) -> void:
	var map := world.map
	map.mentor_home_stage = 2
	map.mentor_home_wait = 5
	map.mentor_home_activity = FieldObject.HOME_STOVE
	var encoded := ExpeditionSave.encode_local(map, world.enemies)
	var decoded := ExpeditionSave.decode_local(encoded, REGULAR, ELITE, BALANCE)
	var recovered: DungeonMap = decoded.get("map")
	_check(recovered != null and recovered.mentor_home_floor == map.mentor_home_floor and recovered.mentor_home_entry == map.mentor_home_entry
		and recovered.mentor_home_connector == map.mentor_home_connector and recovered.mentor_home_stage == 2 and recovered.mentor_home_wait == 5
		and recovered.mentor_home_activity == FieldObject.HOME_STOVE and recovered.objects.size() == map.objects.size(),
		"Expedition saves both household geometry and the current routine")
	if recovered == null:
		return
	map.mentor_home_stage = 0
	map.mentor_home_wait = 8
	map.mentor_home_activity = -1


func _test_routine(seed: int) -> void:
	var world := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
	# Exercise ordinary patrol rounds without combat in a real generated home.
	var map := world.map
	world.enemies.clear()
	map.remove_meta(RoomDungeon.TOPOLOGY_META)
	var front_door := map.door_at(map.mentor_home_entry)
	front_door.state = DungeonDoor.State.CLOSED
	var start := map.mentor_cell
	var activity := {}
	var steps := 0
	for turn in range(110):
		var old := map.mentor_cell
		SkeletonPatrols.new(world).advance(null)
		if old != map.mentor_cell:
			steps += 1
			_check(map.can_step(old, map.mentor_cell), "Idle movement always uses legal adjacent floor")
		if map.mentor_home_activity >= 0:
			var item: FieldObject
			for object in map.objects:
				if object.kind == map.mentor_home_activity and map.mentor_home_floor.has(object.footprint.position):
					item = object
					break
			_check(item != null and item.is_adjacent(map.mentor_cell), "Each observed task occurs at its matching furnishing")
			activity[map.mentor_home_activity] = true
	_check(front_door.state == DungeonDoor.State.OPEN, "The professor opens a closed front door to perform his routine")
	_check(steps > 16 and activity.has(FieldObject.HOME_STOVE) and activity.has(FieldObject.HOME_LATRINE)
		and activity.has(FieldObject.HOME_BED) and activity.has(FieldObject.HOME_BOOKSHELF)
		and map.mentor_cell != start, "The professor walks between cooking, washing, reading and sleeping stations: %s" % activity)
