extends SceneTree

const RULES = preload("res://data/balance.tres")
const DUNGEON = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")
const SAVE := "user://world-expedition-test.save"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for seed_value in [0, 1, -52, 784512, 2147483647, -2147483648]:
		_atlas_graph(seed_value)
	_assert_fog()
	_assert_depth_transition()
	_assert_gate_approaches()
	_assert_exterior_door_placement()
	_assert_closed_return_gate()
	_assert_saved_rammed_gate()
	_assert_trip_and_save()
	if _failures == 0:
		print("WORLD_EXPEDITION_OK: %s checks" % _checks)
	quit(1 if _failures else 0)


func _atlas_graph(seed_value: int) -> void:
	var atlas := WorldAtlas.new(seed_value)
	var replay := WorldAtlas.new(seed_value)
	var potential := 0
	var occupied := 0
	var biomes: Dictionary[int, bool] = {}
	var titles: Dictionary[String, bool] = {}
	for z in range(WorldAtlas.SIZE.z):
		var layer: Array[Vector3i] = []
		var shafts := 0
		for y in range(WorldAtlas.SIZE.y):
			for x in range(WorldAtlas.SIZE.x):
				var sector := Vector3i(x, y, z)
				potential += 1
				_check(atlas.contains(sector), "Every 5×5×5 coordinate is addressable")
				_check(atlas.biome_at(sector) == replay.biome_at(sector) and atlas.neighbors(sector) == replay.neighbors(sector),
					"Seed replays exact districts and paths")
				if not atlas.has_sector(sector):
					_check(atlas.biome_at(sector) == -1 and atlas.neighbors(sector).is_empty(), "Omitted positions have no gates")
					continue
				occupied += 1
				layer.append(sector)
				biomes[atlas.biome_at(sector)] = true
				var title := atlas.site_title(sector)
				_check(not title.is_empty() and not titles.has(title) and title != ExplorationMap.NAMES[atlas.biome_at(sector)],
					"Known site names are unique and distinct from biome names")
				titles[title] = true
				for next in atlas.neighbors(sector):
					var delta := (next - sector).abs()
					_check(atlas.has_sector(next) and atlas.links_between(next, sector) and delta.x + delta.y + delta.z == 1,
						"Gates are paired cardinal neighbors inside occupied world bounds")
					if next.z == z + 1:
						shafts += 1
		_check(layer.size() == 25 if z == 0 else layer.size() >= 19 and layer.size() < 25,
			"Surface is full and lower levels are sparse")
		_check(_visit(atlas, layer[0], true) == layer.size(), "Each sparse layer has connected traversable districts")
		_check(shafts >= 2 and shafts <= 4 if z < WorldAtlas.SIZE.z - 1 else shafts == 0,
			"Each adjacent depth has several alternate two-way shafts")
	_check(potential == WorldAtlas.SECTOR_COUNT and occupied < potential and biomes.size() == RoomCatalog.KEYS.size(),
		"All eight biomes appear among the connected occupied subset")
	_check(_visit(atlas, WorldAtlas.ORIGIN, false) == occupied, "Every occupied sector is reachable from the expedition entrance")
	_check(atlas.biome_at(WorldAtlas.ORIGIN) == RoomCatalog.Biome.STARTER, "The surface entrance is a Starter sector")


func _visit(atlas: WorldAtlas, from: Vector3i, layer_only: bool) -> int:
	var queue: Array[Vector3i] = [from]
	var seen: Dictionary[Vector3i, bool] = {from: true}
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for next in atlas.neighbors(at):
			if not seen.has(next) and (not layer_only or next.z == from.z):
				seen[next] = true
				queue.append(next)
	return seen.size()


func _assert_fog() -> void:
	var world := _new_world()
	var hidden := DungeonMap.new(Vector2i(12, 12))
	hidden.carve(Vector2i(3, 5))
	hidden.carve(Vector2i(5, 5))
	hidden.carve(Vector2i(4, 6))
	world.map = hidden
	world.player.cell = Vector2i(3, 5)
	world.reveal_from_player()
	_check(world.visible_cells().has(Vector2i(4, 5)), "First wall is mapped")
	_check(not world.visible_cells().has(Vector2i(5, 5)), "A wall occludes floor directly behind it")
	_check(not world.visible_cells().has(Vector2i(4, 6)), "Double-wall corner occludes a diagonally hidden room")


func _assert_depth_transition() -> void:
	var world := _new_world()
	var turns := TurnSystem.new(world, MATH)
	var queue: Array[Vector3i] = [world.coordinates]
	var parent: Dictionary[Vector3i, Vector3i] = {world.coordinates: world.coordinates}
	var cursor := 0
	var shaft_target := Vector3i(-1, -1, -1)
	while cursor < queue.size() and shaft_target.z < 0:
		var at := queue[cursor]
		cursor += 1
		for next in world.global_map.neighbors(at):
			if parent.has(next):
				continue
			parent[next] = at
			if next.z == 1:
				shaft_target = next
				break
			queue.append(next)
	if not _check(shaft_target.z == 1, "There is a reachable depth-1 descent from the entrance layer"):
		return
	var route: Array[Vector3i] = []
	var at := shaft_target
	while at != world.coordinates:
		route.append(at)
		at = parent[at]
	route.reverse()
	for target in route:
		_disable_enemies(world)
		var gate := WorldState.NO_EXIT
		for cell: Vector2i in world.map.portals:
			if world.map.portals[cell] == target:
				gate = cell
				break
		if not _check(world.map.is_floor(gate), "Every link along the route has an actual local paired gate"):
			return
		var approach := _walkable_neighbor(world.map, gate)
		if not _check(world.map.is_floor(approach), "Each shaft or corridor has a traversable approach"):
			return
		# Position this fixture next to the door; the crossing itself still
		# goes through the player's real turn entry point.
		world.player.cell = approach
		world.reveal_from_player()
		if not _check(turns.move(gate - approach, 1000 + turns.turn_count) and world.coordinates == target,
			"The player turn physically crosses each link"):
			return
	_check(world.floor_number == 2 and world.coordinates.z == 1, "Downward shaft updates coordinate depth and local difficulty floor")
	_disable_enemies(world)
	var lower_gate := world.player.cell
	var upper: Vector3i = world.map.portals[lower_gate]
	var approach := _walkable_neighbor(world.map, lower_gate)
	if not _check(world.map.is_floor(approach), "The paired lower shaft is walkable from a safe neighbor"):
		return
	_check(turns.move(approach - lower_gate, 2000) and world.coordinates.z == 1,
		"Leaving the landing does not change depth")
	_check(turns.move(lower_gate - approach, 2001) and world.coordinates == upper and world.floor_number == 1,
		"Re-entering the same shaft returns to its previous upper sector")


func _walkable_neighbor(map: DungeonMap, gate: Vector2i) -> Vector2i:
	for direction in DungeonMap.DIRECTIONS:
		var candidate := gate + direction
		if map.is_floor(candidate) and not map.portals.has(candidate):
			return candidate
	return WorldState.NO_EXIT


func _assert_gate_approaches() -> void:
	# A formerly selected gate at (55,7) shared a narrow chamber branch
	# with another gate in this exact generated sector.
	var world := _new_world()
	var at := Vector3i(1, 3, 2)
	var local := world._get_sector(at)
	var map: DungeonMap = local["map"]
	_open_internal_doors(map)
	_assert_portal_routes(world, at, map)


func _assert_portal_routes(world: WorldState, at: Vector3i, map: DungeonMap) -> void:
	var blocked := map.portals
	var seen: Dictionary[Vector2i, bool] = {map.start: true}
	var queue: Array[Vector2i] = [map.start]
	var cursor := 0
	while cursor < queue.size():
		var p := queue[cursor]
		cursor += 1
		for delta in DungeonMap.DIRECTIONS:
			var q := p + delta
			if not seen.has(q) and not blocked.has(q) and map.is_floor(q):
				seen[q] = true
				queue.append(q)
	_check(blocked.size() == world.global_map.neighbors(at).size(), "All valid local links have one gate")
	for gate: Vector2i in blocked:
		var has_approach := false
		for direction in DungeonMap.DIRECTIONS:
			has_approach = has_approach or seen.has(gate + direction)
		_check(has_approach, "Each gate is reachable without crossing another auto-gate")
	var accessible := 0
	for distance in map.distances(map.start):
		accessible += int(distance >= 0)
	_check(seen.size() + blocked.size() == accessible, "Gate reservations never split the rest of the walkable sector")


func _assert_exterior_door_placement() -> void:
	var world := _new_world()
	var tested := 0
	var with_internal := 0
	var incount := 0
	var busiest := 0
	var locked_count := 0
	for z in range(WorldAtlas.SIZE.z):
		for y in range(WorldAtlas.SIZE.y):
			for x in range(WorldAtlas.SIZE.x):
				var sector := Vector3i(x, y, z)
				if not world.global_map.has_sector(sector):
					continue
				tested += 1
				var local := world._get_sector(sector)
				if not _check(not local.is_empty(), "Every occupied sector generates local door geometry"):
					continue
				var layout: DungeonMap = local["map"]
				var original := SectorLayouts.generate(layout.biome, 1 + z * 2,
					world.global_map.local_seed(sector), sector == WorldAtlas.ORIGIN, layout.district_type)
				var interior := _assert_doors_in_sector(layout, original, sector)
				with_internal += int(interior > 0)
				incount += interior
				busiest = maxi(busiest, interior)
				for door: DungeonDoor in layout.doors.values():
					locked_count += int(door.state == DungeonDoor.State.LOCKED)
				_open_internal_doors(layout)
				_assert_portal_routes(world, sector, layout)
				if sector != world.coordinates:
					world._residents.erase(sector)
	_check(tested > 100 and with_internal > tested / 3.0, "Suitable room thresholds have doors across the seeded world")
	_check(busiest >= 5 and locked_count > 0 and locked_count < incount * 0.12,
		"Dense levels can exceed the old cap and locked doors stay uncommon")
	print("WORLD_DOORS: sectors=%d with_doors=%d interior=%d peak=%d locked=%d" %
		[tested, with_internal, incount, busiest, locked_count])


func _assert_doors_in_sector(layout: DungeonMap, original: DungeonMap, sector: Vector3i) -> int:
	var linked: Dictionary[Vector3i, bool] = {}
	var carved := 0
	var regular := 0
	var interior_cells: Array[Vector2i] = []
	for gate: Vector2i in layout.portals:
		var linked_sector: Vector3i = layout.portals[gate]
		_check(not linked.has(linked_sector), "Each linked sector has exactly one local transition")
		linked[linked_sector] = true
		var door := layout.door_at(gate)
		if linked_sector.z != sector.z:
			_check(door == null and original.is_floor(gate), "Up/down transitions remain stairs on existing floor")
			continue
		carved += 1
		if not _check(door != null and door.state == DungeonDoor.State.OPEN, "New horizontal gateways are real open doors"):
			continue
		var outward := Vector2i(linked_sector.x - sector.x, linked_sector.y - sector.y)
		var tangent := Vector2i(-outward.y, outward.x)
		_check(door.axis == outward and not original.is_surface(gate) and original.is_floor(gate - outward)
			and not layout.is_surface(gate + outward) and not layout.is_surface(gate + tangent)
			and not layout.is_surface(gate - tangent), "Exterior door carves a solid boundary wall with exactly one inward approach")
		_check(not layout.portals.has(gate - outward) and gate - outward not in layout.enemy_spawns,
			"The inward step is neither another automatic gateway nor an enemy spawn")
	var changed := 0
	var housing: Dictionary[Vector2i, bool] = {}
	if sector == WorldAtlas.ORIGIN:
		for cell: Vector2i in layout.mentor_home_connector:
			housing[cell] = true
		for cell: Vector2i in layout.mentor_home_floor:
			housing[cell] = true
		_check(not housing.is_empty(), "Only the starting sector reserves a mentor house and its access path")
	for y in range(layout.size.y):
		for x in range(layout.size.x):
			var cell := Vector2i(x, y)
			if layout.is_surface(cell) != original.is_surface(cell):
				changed += 1
				_check(layout.is_surface(cell) and (layout.portals.has(cell) or housing.has(cell)),
					"Existing terrain is preserved; only horizontal gates and the reserved annex carve")
	_check(changed == carved + housing.size(), "No undeclared feeder tiles and no overlap with the original rooms")
	for cell: Vector2i in layout.doors:
		if layout.portals.has(cell):
			continue
		var door := layout.door_at(cell)
		if cell == layout.mentor_home_entry:
			var normal := Vector2i(-door.axis.y, door.axis.x)
			_check(sector == WorldAtlas.ORIGIN and cell + door.axis == layout.mentor_home_foyer
				and cell in layout.mentor_home_connector and layout.is_floor(cell - door.axis)
				and not layout.is_surface(cell + normal) and not layout.is_surface(cell - normal),
				"The house has one navigable front door through its own outer wall")
			continue
		regular += 1
		for other in interior_cells:
			var gap := (cell - other).abs()
			_check(gap.x + gap.y >= 4, "Interior doors are not bunched together")
		interior_cells.append(cell)
		var tangent := Vector2i(-door.axis.y, door.axis.x)
		_check(cell not in layout.enemy_spawns and cell != layout.start and not original.room_index_at.has(cell)
			and original.room_index_at.has(cell + door.axis) and not original.room_index_at.has(cell - door.axis)
			and original.is_floor(cell) and original.is_floor(cell + door.axis) and original.is_floor(cell - door.axis)
			and not original.is_surface(cell + tangent) and not original.is_surface(cell - tangent),
			"Interior doors occupy natural one-wide corridor thresholds, not room/decor tiles")
	_check(layout.is_floor(layout.start), "Interior doors never block the starting tile")
	return regular


func _assert_closed_return_gate() -> void:
	var world := _new_world()
	var entry := WorldState.NO_EXIT
	for gate: Vector2i in world.map.portals:
		if world.map.door_at(gate) != null:
			entry = gate
			break
	if not _check(entry != WorldState.NO_EXIT, "Initial site has a horizontal gateway"):
		return
	var origin := world.coordinates
	var dest: Vector3i = world.map.portals[entry]
	var destination := world._get_sector(dest)
	var layout: DungeonMap = destination["map"]
	var paired := WorldState.NO_EXIT
	for gate: Vector2i in layout.portals:
		if layout.portals[gate] == origin:
			paired = gate
			break
	var door := layout.door_at(paired)
	if not _check(door != null, "Destination has a paired horizontal gateway to close"):
		return
	var landing: Vector2i = paired - door.axis
	for enemy: EnemyState in destination["enemies"]:
		enemy.hp = 0
		enemy.behavior = EnemyState.Behavior.DEAD
	door.state = DungeonDoor.State.CLOSED
	world._snapshots[dest] = ExpeditionSave.encode_local(layout, destination["enemies"])
	world._residents.erase(dest)
	_disable_enemies(world)
	var turns := TurnSystem.new(world, MATH)
	world.player.cell = entry - world.map.door_at(entry).axis
	world.reveal_from_player()
	if not _check(turns.move(entry - world.player.cell, 501) and world.coordinates == dest,
			"An open departure travels exactly once into the saved destination"):
		return
	_check(turns.turn_count == 1 and world.player.cell == landing and world.map.is_floor(landing)
		and world.map.door_at(paired).state == DungeonDoor.State.CLOSED and not world.transition_via(landing),
		"Closed paired door stays closed and places the player safely inside, with no bounce")
	_check(not turns.move(paired - landing, 502) and turns.turn_count == 1, "Closed return door blocks movement without consuming a turn")
	_check(turns.act_on_door(paired, DungeonDoor.Action.OPEN, 503)
		and turns.turn_count == 2 and world.coordinates == dest,
		"Opening the paired gate is its own action and never auto-traverses")
	_check(turns.move(paired - landing, 504) and turns.turn_count == 3 and world.coordinates == origin,
		"Moving through the opened gate returns to the previous sector once")


func _assert_saved_rammed_gate() -> void:
	var world := _new_world()
	_disable_enemies(world)
	var origin := world.coordinates
	for cell: Vector2i in world.map.portals:
		var door := world.map.door_at(cell)
		if door == null:
			continue
		var destination := world.map.portals[cell]
		world.player.cell = cell - door.axis
		door.state = DungeonDoor.State.CLOSED
		var turns := TurnSystem.new(world, MATH)
		_check(turns.act_on_door(cell, DungeonDoor.Action.BREAK, 0)
			and turns.turn_count == 1 and world.player.cell == cell and world.coordinates == origin,
			"Ramming spends one turn and lands on the gateway without crossing")
		var path := "user://world-expedition-ram-%d.save" % Time.get_ticks_usec()
		var saved := world.save_expedition(turns.turn_count, path)
		var loaded := WorldState.load_expedition(RULES, DUNGEON, REGULAR, ELITE, path)
		WorldState.clear_saved_expedition(path)
		if not _check(saved == OK and loaded.has("world"), "Save and resume while standing on a breached gateway"):
			return
		var restored: WorldState = loaded["world"]
		_check(not restored.transition_via(cell), "A reload does not silently bounce through a gateway")
		var resumed_turns := TurnSystem.new(restored, MATH)
		resumed_turns.turn_count = int(loaded["turn_count"])
		_check(resumed_turns.cross_broken_gateway() and restored.coordinates == destination
			and resumed_turns.turn_count == 2, "Deliberate crossing remains available after save and reload")
		return
	_check(false, "Starting sector has a ram test gateway")


func _open_internal_doors(map: DungeonMap) -> void:
	for cell: Vector2i in map.doors:
		if not map.portals.has(cell):
			map.doors[cell].state = DungeonDoor.State.OPEN


func _assert_trip_and_save() -> void:
	WorldState.clear_saved_expedition(SAVE)
	var world := _new_world()
	var origin := world.coordinates
	var turns := TurnSystem.new(world, MATH)
	_check(world.generated_sector_count() == 1 and world.resident_sector_count() == 1,
		"Only the starting local map is generated upfront")
	_check(world.map.exit == WorldState.NO_EXIT and world.atlas_sector(origin)["status"] == WorldState.VISITED,
		"Global expedition starts at a visited site with no legacy stairs")
	var unknown_seen := false
	var blank_seen := false
	for z in range(WorldAtlas.SIZE.z):
		for y in range(WorldAtlas.SIZE.y):
			for x in range(WorldAtlas.SIZE.x):
				var at := Vector3i(x, y, z)
				var info := world.atlas_sector(at)
				if info["status"] == WorldState.UNKNOWN:
					_check(info["biome"] == -1 and info["title"].is_empty() and info["faction"].is_empty()
						and info["links"].is_empty(), "Fog hides identity, control, gates and occupancy of unknown sectors")
					unknown_seen = unknown_seen or world.global_map.has_sector(at)
					blank_seen = blank_seen or not world.global_map.has_sector(at)
	_check(unknown_seen and blank_seen and world.generated_sector_count() == 1, "Browsing the atlas neither reveals nor generates any sector")
	_open_internal_doors(world.map)
	var distances := world.map.distances(world.player.cell)
	for gate: Vector2i in world.map.portals:
		_check(world.map.is_floor(gate) and distances[world.map.index(gate)] >= 1 and world.enemy_at(gate) == null,
			"Every gate has a distinct reachable physical tile, off solid props and spawn cells")
	_check(world.map.portals.size() == world.global_map.neighbors(origin).size(), "All valid local links have one gate")
	var departure: Vector2i = world.map.portals.keys()[0]
	var destination: Vector3i = world.map.portals[departure]
	_check(not world.transition_via(departure), "Remote gate activation is not allowed")
	var original_tiles := world.map.tiles.duplicate()
	var original_prop := world.map.objects[0].footprint.position
	world.map.objects[0].inspected = true
	world.player.experience = 3
	_disable_enemies(world)
	var journey := ExplorationMap.route(world, departure)
	_check(not journey.is_empty(), "A physical walking route reaches the chosen gate")
	var staging: Vector2i = journey[-2] if journey.size() > 1 else world.player.cell
	world.player.cell = staging
	world.reveal_from_player()
	var seen_from_origin := world.explored_cells().duplicate()
	_check(world.atlas_sector(destination)["status"] == WorldState.DISCOVERED and world.generated_sector_count() == 1,
		"Seeing a gate charts its destination without generating it")
	_check(destination in world.atlas_sector(origin)["links"], "The atlas records a personally discovered link")
	_check(turns.move(departure - staging, 300) and world.coordinates == destination and turns.turn_count == 1,
		"Stepping onto a gate consumes exactly one turn and activates its paired local map")
	var back: Vector2i = world.player.cell
	_check(world.map.portals.get(back) == origin and world.atlas_sector(destination)["status"] == WorldState.VISITED,
		"Arrival stands on the paired return door, with no automatic bounce")
	_check(not world.transition_via(back) and world.resident_sector_count() == 1 and world.generated_sector_count() == 2,
		"Arrival lock prevents a bounce and departure evicts old geometry to its snapshot")
	_disable_enemies(world)
	_check(world.save_expedition(turns.turn_count, SAVE) == OK and WorldState.has_saved_expedition(SAVE),
		"Write the visited run to disk")
	_check(world.save_expedition(turns.turn_count, SAVE) == OK, "An atomic overwrite preserves a previous valid checkpoint")
	var resumed := WorldState.load_expedition(RULES, DUNGEON, REGULAR, ELITE, SAVE)
	if not _check(not resumed.is_empty(), "Resume decodes the versioned checkpoint"):
		return
	var restored: WorldState = resumed["world"]
	_check(restored.coordinates == destination and restored.player.cell == back and resumed["turn_count"] == 1,
		"Save restores active sector, arrival coordinate and total turns")
	_check(restored.player.experience == 3 and restored.atlas_sector(origin)["status"] == WorldState.VISITED,
		"Save preserves player progress and previous sector knowledge")
	_check(restored.resident_sector_count() == 1 and restored.generated_sector_count() == 2 and not restored.transition_via(back),
		"Resume hydrates only the active map and retains the arrival lock")
	var resumed_turns := TurnSystem.new(restored, MATH)
	resumed_turns.turn_count = int(resumed["turn_count"])
	var step_away := Vector2i.ZERO
	for direction in DungeonMap.DIRECTIONS:
		var candidate := back + direction
		if restored.map.can_step(back, candidate) and not restored.map.portals.has(candidate):
			step_away = direction
			break
	_check(step_away != Vector2i.ZERO and resumed_turns.move(step_away, 400), "Arrival can walk away normally")
	_check(resumed_turns.move(-step_away, 500) and restored.coordinates == origin and restored.player.cell == departure,
		"Walking back through the paired door reopens the existing first sector")
	_check(restored.map.tiles == original_tiles and restored.map.object_at(original_prop).inspected
		and restored.enemies[0].hp == 0, "Old exact geometry, inspected prop and defeated enemy survive leave, save and return")
	for cell: Vector2i in seen_from_origin:
		_check(restored.explored_cells().has(cell), "Local fog memory survives leave, save and return")
	_check(WorldState.clear_saved_expedition(SAVE) == OK and not WorldState.has_saved_expedition(SAVE),
		"Clearing a run removes its checkpoint")
	var invalid := FileAccess.open(SAVE, FileAccess.WRITE)
	invalid.store_string("invalid save")
	invalid.close()
	_check(WorldState.load_expedition(RULES, DUNGEON, REGULAR, ELITE, SAVE).is_empty(),
		"An invalid file is rejected without creating a replacement run")
	WorldState.clear_saved_expedition(SAVE)


func _new_world() -> WorldState:
	return WorldState.new(56013, RULES, DUNGEON, REGULAR, ELITE, true, true)


func _disable_enemies(world: WorldState) -> void:
	for enemy in world.enemies:
		enemy.hp = 0
		enemy.behavior = EnemyState.Behavior.DEAD


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 30:
			push_error(label)
	return condition
