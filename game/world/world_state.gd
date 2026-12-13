class_name WorldState
extends RefCounted

enum { UNKNOWN, DISCOVERED, VISITED }

const DEFAULT_SAVE_PATH := "user://expedition.save"
const FOG_RADIUS := 6
const REST_SIGHT_RADIUS := 2
const NO_EXIT := Vector2i(-1, -1)

var map: DungeonMap
var player: PlayerState
var enemies: Array[EnemyState] = []
var floor_number: int = 1
var seed_value: int
var balance: GameBalance
var dungeon_settings: DungeonSettings
var regular_profile: EnemyProfile
var elite_profile: EnemyProfile
var coordinates: Vector3i = WorldAtlas.ORIGIN
var global_map: WorldAtlas
var _themed_run := false
var _district_generation := true
var _residents: Dictionary[Vector3i, Dictionary] = {}
var _snapshots: Dictionary[Vector3i, Dictionary] = {}
var _charted: Dictionary[Vector3i, int] = {}
var _known_links: Dictionary[Vector3i, Array] = {}
var _known_cells: Dictionary[Vector3i, Dictionary] = {}
var _visible: Dictionary[Vector2i, bool] = {}
var _known_doors: Dictionary[Vector3i, Dictionary] = {}
var sight_revision := 0
var sight_radius := FOG_RADIUS
var resting_sight := false
var _arrival_hold := NO_EXIT


func _init(run_seed: int, rules: GameBalance, settings: DungeonSettings, regular: EnemyProfile, elite: EnemyProfile,
		themed_run: bool = false, global_expedition: bool = false, bootstrap: bool = true, district_generation: bool = true) -> void:
	seed_value = run_seed
	_district_generation = district_generation
	balance = rules
	dungeon_settings = settings
	regular_profile = regular
	elite_profile = elite
	_themed_run = themed_run
	player = PlayerState.new(balance)
	if global_expedition:
		global_map = WorldAtlas.new(seed_value)
		if bootstrap:
			var first := _get_sector(coordinates)
			_activate(coordinates, first, first["map"].start)
	else:
		_build_floor()


func enemy_at(cell: Vector2i) -> EnemyState:
	for enemy in enemies:
		if enemy.hp > 0 and (enemy.cell == cell or enemy.field_footprint() > 1 and cell in enemy.occupied_cells()):
			return enemy
	return null


func enemy_occupancy() -> Dictionary:
	var occupied := {}
	for enemy in enemies:
		if enemy.hp > 0:
			for tile in enemy.occupied_cells():
				occupied[tile] = true
	return occupied


func traversal_occupancy() -> Dictionary:
	var occupied := enemy_occupancy()
	if map.mentor_cell != NO_EXIT:
		occupied[map.mentor_cell] = true
	return occupied


func near_mentor() -> bool:
	return map.mentor_battle_hp != 0 and map.is_floor(map.mentor_cell) \
		and DungeonMap.DIRECTIONS.has(map.mentor_cell - player.cell)


func descend() -> void:
	# Only legacy expeditions have an implicit next floor.
	if global_map != null:
		return
	floor_number += 1
	player.heal(balance.recovery_per_floor)
	_build_floor()


func _build_floor() -> void:
	var floor_seed := seed_value ^ (floor_number - 1) * 0x5bd1e995
	if _themed_run:
		@warning_ignore("integer_division")
		var biome := ((floor_number - 1) / 2) % RoomCatalog.KEYS.size()
		map = RoomDungeon.generate(biome, floor_number, floor_seed)
		_install_internal_doors(map, floor_seed)
	else:
		map = WorldGenerator.generate(dungeon_settings, floor_seed)
	player.cell = map.start
	enemies = _new_enemies(map, floor_number, floor_seed)
	_seed_medkit(map, enemies, floor_seed)


func _new_enemies(layout: DungeonMap, depth: int, local_seed: int) -> Array[EnemyState]:
	var result: Array[EnemyState] = []
	for i in range(layout.enemy_spawns.size()):
		var elite := (i + 1) % maxi(1, balance.elite_interval) == 0
		var profile := elite_profile if elite else regular_profile
		var actor := EnemyState.new(profile, layout.enemy_spawns[i], depth, elite, balance)
		actor.apply_birth_variation(hash([local_seed, i, actor.cell]),
			layout.biome == RoomCatalog.Biome.STARTER and (_themed_run or global_map != null))
		result.append(actor)
	return result


func generated_sector_count() -> int:
	# Snapshots count as already generated even if their nodes aren't loaded.
	return _residents.size() + _snapshots.size()


func resident_sector_count() -> int:
	return _residents.size()


func atlas_sector(at: Vector3i) -> Dictionary:
	var status: int = _charted.get(at, UNKNOWN)
	var links: Array[Vector3i] = []
	if global_map == null or status == UNKNOWN:
		return {"status": UNKNOWN, "biome": -1, "title": "", "faction": "", "links": links}
	for neighbor: Vector3i in _known_links.get(at, []):
		if _charted.get(neighbor, UNKNOWN) != UNKNOWN:
			links.append(neighbor)
	var biome := global_map.biome_at(at)
	var district_type := global_map.district_type_at(at) if _district_generation else ""
	var districts: Array[Dictionary] = []
	if status == VISITED:
		if _residents.has(at):
			var layout: DungeonMap = _residents[at]["map"]
			districts = OutpostDistricts.breakdown(layout.district_at)
		elif _snapshots.has(at):
			districts = OutpostDistricts.breakdown(_snapshots[at].get("district_at", {}))
	return {
		"status": status, "biome": biome, "title": global_map.site_title(at),
		"faction": global_map.faction_at(at), "links": links,
		"province": global_map.province_at(at), "district_kind": district_type,
		"cell_type": OutpostDistricts.TYPES.get(district_type, global_map.province_at(at)),
		"districts": districts,
	}


func explored_cells() -> Dictionary:
	return _known_cells.get(coordinates, {})


func visible_cells() -> Dictionary:
	return _visible


func remembered_doors() -> Dictionary:
	return _known_doors.get(coordinates, {})


func set_rest_sight(active: bool) -> void:
	if resting_sight != active:
		resting_sight = active
		reveal_from_player()


func rest_threat_visible() -> bool:
	return _nearby_enemy_visible(REST_SIGHT_RADIUS)


func meditation_blocked() -> bool:
	const SAFE_RADIUS := 5
	if map.mentor_hostile and map.mentor_battle_hp != 0 and map.is_floor(map.mentor_cell) \
			and player.cell.distance_squared_to(map.mentor_cell) <= SAFE_RADIUS * SAFE_RADIUS \
			and _visible_from(player.cell, map.mentor_cell):
		return true
	return _nearby_enemy_visible(SAFE_RADIUS)


func _nearby_enemy_visible(radius: int) -> bool:
	for enemy: EnemyState in enemies:
		if enemy.hp <= 0 or enemy.neutral:
			continue
		for tile in enemy.occupied_cells():
			if player.cell.distance_squared_to(tile) <= radius * radius and _visible_from(player.cell, tile):
				return true
	return false


func reveal_from_player(radius: int = FOG_RADIUS) -> void:
	if map == null or (global_map == null and not resting_sight):
		return
	if player.cell != _arrival_hold:
		_arrival_hold = NO_EXIT
	radius = mini(REST_SIGHT_RADIUS, radius) if resting_sight else clampi(radius, 0, 12)
	sight_radius = radius
	sight_revision += 1
	_visible.clear()
	if not _known_cells.has(coordinates):
		_known_cells[coordinates] = {}
	var known: Dictionary = _known_cells[coordinates]
	if not _known_doors.has(coordinates):
		_known_doors[coordinates] = {}
	var doors_seen: Dictionary = _known_doors[coordinates]
	var hero := player.cell
	var range_squared := radius * radius
	var seen_ground: Array[Vector2i] = []
	for y in range(hero.y - radius, hero.y + radius + 1):
		for x in range(hero.x - radius, hero.x + radius + 1):
			var cell := Vector2i(x, y)
			if not map.contains(cell) or (cell - hero).length_squared() > range_squared:
				continue
			if not _visible_from(hero, cell):
				continue
			_visible[cell] = true
			known[cell] = true
			if map.passes_sight(cell):
				seen_ground.append(cell)
			var door := map.door_at(cell)
			if door != null:
				doors_seen[cell] = int(door.state)
			if global_map != null and map.portals.has(cell):
				_learn_link(coordinates, map.portals[cell])

	# Wall art outlines visible floor, including the diagonal joint at a
	# corridor end. Fill that one-tile rim without admitting any ground,
	# doorway, or creature to sight by a second, more permissive ray.
	for ground: Vector2i in seen_ground:
		for direction: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var rim := ground + direction
			if _visible.has(rim) or not map.contains(rim) or map.is_surface(rim):
				continue
			if (rim - hero).length_squared() > range_squared:
				continue
			_visible[rim] = true
			known[rim] = true


func _visible_from(a: Vector2i, b: Vector2i) -> bool:
	# Trace the center-to-center ray by crossing actual tile boundaries.
	# Integer comparison makes mirrored rays behave identically; an opaque
	# target itself remains visible, unlike everything behind it.
	var cell := a
	var span := (b - a).abs()
	var direction := (b - a).sign()
	var crossed := Vector2i.ZERO
	while cell != b:
		var x_edge := (2 * crossed.x + 1) * span.y if span.x != 0 else 0x7fffffff
		var y_edge := (2 * crossed.y + 1) * span.x if span.y != 0 else 0x7fffffff
		if x_edge == y_edge:
			var flank_x := cell + Vector2i(direction.x, 0)
			var flank_y := cell + Vector2i(0, direction.y)
			if not map.passes_sight(flank_x) and not map.passes_sight(flank_y):
				return false
			cell += direction
			crossed += Vector2i.ONE
		elif x_edge < y_edge:
			cell.x += direction.x
			crossed.x += 1
		else:
			cell.y += direction.y
			crossed.y += 1
		if cell != b and not map.passes_sight(cell):
			return false
	return true


func _learn_link(a: Vector3i, b: Vector3i) -> void:
	if not global_map.links_between(a, b):
		return
	_charted[a] = maxi(_charted.get(a, UNKNOWN), DISCOVERED)
	_charted[b] = maxi(_charted.get(b, UNKNOWN), DISCOVERED)
	for pair in [[a, b], [b, a]]:
		if not _known_links.has(pair[0]):
			var links: Array[Vector3i] = []
			_known_links[pair[0]] = links
		if pair[1] not in _known_links[pair[0]]:
			_known_links[pair[0]].append(pair[1])


func transition_via(cell: Vector2i, deliberate := false) -> bool:
	# A walking step can't bounce back from its arrival tile. An explicit
	# request to cross again can, including after loading a save on the gate.
	if global_map == null or cell != player.cell or (not deliberate and cell == _arrival_hold) \
			or not map.portals.has(cell) or not map.is_floor(cell):
		return false
	var from := coordinates
	var target := map.portals[cell]
	if not global_map.links_between(from, target):
		return false
	var next := _get_sector(target)
	if next.is_empty():
		return false
	var layout: DungeonMap = next["map"]
	var arrival := NO_EXIT
	for gate: Vector2i in layout.portals:
		if layout.portals[gate] == from:
			arrival = gate
			break
	if arrival == NO_EXIT:
		return false
	var entry_door := layout.door_at(arrival)
	if entry_door != null and not entry_door.passable():
		# The stored exterior-door axis points toward the other sector. Come
		# in on the interior approach without opening its persisted shutter.
		arrival = _safe_door_landing(layout, arrival - entry_door.axis, next["enemies"])
	if not layout.is_floor(arrival):
		return false
	_learn_link(from, target)
	# Fully realized geometry remains resident only while the sector is active.
	# Snapshot once at departure, then autosaves reuse inactive value records.
	_snapshots[from] = ExpeditionSave.encode_local(map, enemies)
	_residents.erase(from)
	_activate(target, next, arrival)
	return true


func _safe_door_landing(layout: DungeonMap, approach: Vector2i, residents: Array[EnemyState]) -> Vector2i:
	if not layout.is_floor(approach) or layout.portals.has(approach):
		return NO_EXIT
	var occupied: Dictionary[Vector2i, bool] = {}
	for enemy in residents:
		if enemy.hp > 0:
			for tile in enemy.occupied_cells():
				occupied[tile] = true
	if layout.mentor_cell != NO_EXIT:
		occupied[layout.mentor_cell] = true
	if not occupied.has(approach):
		return approach
	# A pursuer may have moved onto that approach before this visit. Find
	# the closest free interior floor without ever entering another portal.
	var seen: Dictionary[Vector2i, bool] = {approach: true}
	var queue: Array[Vector2i] = [approach]
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		for delta in DungeonMap.DIRECTIONS:
			var next := here + delta
			if seen.has(next) or layout.portals.has(next) or not layout.is_floor(next):
				continue
			if not occupied.has(next):
				return next
			seen[next] = true
			queue.append(next)
	return NO_EXIT


func _activate(at: Vector3i, local: Dictionary, arrival: Vector2i) -> void:
	coordinates = at
	floor_number = at.z + 1
	map = local["map"]
	enemies = local["enemies"]
	player.cell = arrival
	if at == WorldAtlas.ORIGIN and map.mentor_cell == NO_EXIT and map.mentor_battle_hp != 0 \
			and not RoomDungeon.topology(map).is_empty():
		map.mentor_cell = _choose_mentor_stand(map, enemies, arrival)
		if map.is_floor(map.mentor_cell):
			var mentor := BattleAlly.new("Профессор Жульбэн", map.mentor_cell)
			mentor.apply_birth_variation(hash([seed_value, at, &"professor"]))
			map.mentor_traits = mentor.encode_traits()
	OutpostPopulation.install(self)
	_arrival_hold = arrival if map.portals.has(arrival) else NO_EXIT
	_charted[at] = VISITED
	reveal_from_player()


func _choose_mentor_stand(layout: DungeonMap, locals: Array[EnemyState], arrival: Vector2i) -> Vector2i:
	# Stand in an open room near the start, never in a route's choke point.
	var reserved := {layout.start: true, arrival: true}
	for kit_cell: Vector2i in layout.medkits:
		reserved[kit_cell] = true
	for resident in locals:
		for tile in resident.occupied_cells():
			reserved[tile] = true
	for gate: Vector2i in layout.portals:
		reserved[gate] = true
		for delta in DungeonMap.DIRECTIONS:
			reserved[gate + delta] = true
	var distances := layout.distances(layout.start)
	var best := NO_EXIT
	var best_score := -INF
	for i in range(distances.size()):
		if distances[i] < 2:
			continue
		@warning_ignore("integer_division")
		var cell := Vector2i(i % layout.size.x, i / layout.size.x)
		if reserved.has(cell) or layout.doors.has(cell) or not layout.room_index_at.has(cell):
			continue
		var open_ring := true
		for delta in DungeonMap.MOVE_DIRECTIONS:
			var around := cell + delta
			if not layout.is_floor(around) or layout.portals.has(around) or layout.doors.has(around):
				open_ring = false
				break
		if not open_ring:
			continue
		var score := 16.0 - absf(float(distances[i]) - 3.0) * 2.0
		if layout.room_index_at.get(cell) == layout.room_index_at.get(layout.start):
			score += 8.0
		if score > best_score:
			best = cell
			best_score = score
	return best


func _get_sector(at: Vector3i) -> Dictionary:
	if _residents.has(at):
		return _residents[at]
	var local: Dictionary
	if _snapshots.has(at):
		local = ExpeditionSave.decode_local(_snapshots[at], regular_profile, elite_profile, balance)
		if local.is_empty():
			return {}
		_snapshots.erase(at)
	else:
		var biome := global_map.biome_at(at)
		if biome < 0:
			return {}
		var local_seed := global_map.local_seed(at)
		var level := 1 + at.z * 2
		var intro := at == WorldAtlas.ORIGIN
		var kind := global_map.district_type_at(at) if _district_generation else ""
		var layout := SectorLayouts.generate(biome, level, local_seed, intro, kind)
		_install_portals(layout, at)
		var home_approach: Dictionary[Vector2i, bool] = {}
		if at == WorldAtlas.ORIGIN and biome == RoomCatalog.Biome.STARTER:
			home_approach = MentorHome.install(layout, local_seed)
		OutpostDistricts.complete_surface(layout)
		_install_internal_doors(layout, local_seed, home_approach)
		local = {"map": layout, "enemies": _new_enemies(layout, at.z + 1, local_seed)}
	_seed_medkit(local["map"], local["enemies"], global_map.local_seed(at))
	_residents[at] = local
	return local


func _seed_medkit(layout: DungeonMap, guards: Array[EnemyState], local_seed: int) -> void:
	if layout.medkits_generated:
		return
	layout.medkits_generated = true
	var blocked: Dictionary = {}
	for enemy: EnemyState in guards:
		if enemy.hp > 0:
			for tile in enemy.occupied_cells():
				blocked[tile] = true
	var steps := layout.distances(layout.start)
	var best := NO_EXIT
	var best_score := -INF
	for i in range(steps.size()):
		if steps[i] < 2:
			continue
		@warning_ignore("integer_division")
		var cell := Vector2i(i % layout.size.x, i / layout.size.x)
		if cell == layout.mentor_cell or cell == layout.exit or layout.portals.has(cell) or layout.doors.has(cell) or blocked.has(cell):
			continue
		var score := 24.0 - absf(float(steps[i] - 8)) * 1.65 + float(posmod(hash(Vector3i(cell.x, cell.y, local_seed)), 70)) * 0.1
		if layout.room_index_at.has(cell):
			score += 2.0
		if score > best_score:
			best = cell
			best_score = score
	if best != NO_EXIT:
		layout.medkits[best] = true


func _install_portals(layout: DungeonMap, at: Vector3i) -> void:
	var distances := layout.distances(layout.start)
	var walkable := 0
	for distance in distances:
		walkable += int(distance >= 0)
	var reserved: Dictionary[Vector2i, bool] = {layout.start: true}
	for spawn in layout.enemy_spawns:
		reserved[spawn] = true
	var neighbors := global_map.neighbors(at)
	# Stairs consume existing floor. Choose them first and validate that
	# removing any auto-transition tile leaves the original paths intact.
	for neighbor in neighbors:
		if neighbor.z == at.z:
			continue
		var stairs := _choose_stairs(layout, neighbor.z - at.z, distances, reserved, walkable)
		if layout.is_floor(stairs):
			layout.portals[stairs] = neighbor
			reserved[stairs] = true
		else:
			push_error("No reachable staircase for %s → %s" % [at, neighbor])
	# The exterior uses solid void connected to the outside of the map,
	# not an enclosed pillar, the wall on a ring's inner edge, or a gap
	# between unrelated floor cells. Each carving adds a single leaf tile.
	var exterior := _exterior_void(layout)
	for neighbor in neighbors:
		if neighbor.z != at.z:
			continue
		var outward := Vector2i(neighbor.x - at.x, neighbor.y - at.y)
		var gate := _choose_exterior_gate(layout, outward, distances, reserved, exterior)
		if gate == NO_EXIT:
			push_error("No reachable exterior gateway for %s → %s" % [at, neighbor])
			continue
		layout.carve(gate)
		layout.doors[gate] = DungeonDoor.new(gate, outward)
		layout.portals[gate] = neighbor
		reserved[gate] = true
		reserved[gate - outward] = true
	layout.exit = NO_EXIT


func _exterior_void(layout: DungeonMap) -> PackedByteArray:
	var exterior := PackedByteArray()
	exterior.resize(layout.tiles.size())
	var queue: Array[Vector2i] = []
	for y in range(layout.size.y):
		for x in range(layout.size.x):
			if x != 0 and y != 0 and x != layout.size.x - 1 and y != layout.size.y - 1:
				continue
			var edge := Vector2i(x, y)
			if not layout.is_surface(edge):
				exterior[layout.index(edge)] = 1
				queue.append(edge)
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		for delta in DungeonMap.DIRECTIONS:
			var next := here + delta
			if layout.contains(next) and exterior[layout.index(next)] == 0 and not layout.is_surface(next):
				exterior[layout.index(next)] = 1
				queue.append(next)
	return exterior


func _choose_exterior_gate(layout: DungeonMap, outward: Vector2i, distances: PackedInt32Array,
		reserved: Dictionary[Vector2i, bool], exterior: PackedByteArray) -> Vector2i:
	var gate := NO_EXIT
	var best_score := -INF
	var lateral := Vector2i(-outward.y, outward.x)
	for i in range(distances.size()):
		if distances[i] < 1:
			continue
		@warning_ignore("integer_division")
		var approach := Vector2i(i % layout.size.x, i / layout.size.x)
		var boundary := approach + outward
		if reserved.has(approach) or reserved.has(boundary) or not layout.contains(boundary) \
				or exterior[layout.index(boundary)] == 0 or layout.is_surface(boundary):
			continue
		if layout.is_surface(boundary + outward) or layout.is_surface(boundary + lateral) \
				or layout.is_surface(boundary - lateral):
			continue
		var projection := boundary.x * outward.x + boundary.y * outward.y
		var score := float(projection) + float(distances[i]) * 0.045
		if layout.room_index_at.has(approach):
			score += 1.5
		# Prefer door shoulders attached to a proper room frontage over a
		# bare terminal on a thin spur when the projection is similar.
		score += 0.7 * (int(layout.is_surface(approach + lateral)) + int(layout.is_surface(approach - lateral)))
		if score > best_score:
			best_score = score
			gate = boundary
	return gate


func _choose_stairs(layout: DungeonMap, depth_delta: int, distances: PackedInt32Array,
		reserved: Dictionary[Vector2i, bool], walkable: int) -> Vector2i:
	var candidates: Array[Dictionary] = []
	var cells: Array[Vector2i] = []
	if layout.room_index_at.is_empty():
		for i in range(distances.size()):
			if distances[i] > 0:
				@warning_ignore("integer_division")
				cells.append(Vector2i(i % layout.size.x, i / layout.size.x))
	else:
		cells.assign(layout.room_index_at.keys())
	for cell: Vector2i in cells:
		if not layout.is_floor(cell) or reserved.has(cell):
			continue
		var distance := distances[layout.index(cell)]
		if distance < 1:
			continue
		var opening := 0
		for delta in DungeonMap.DIRECTIONS:
			opening += int(layout.is_floor(cell + delta))
		var score := float(distance) if depth_delta > 0 else -absf(distance - 4.0)
		# In a roomless maze, prefer a dead end: marking it as a
		# transition can't cut a route through the rest of the sector.
		if layout.room_index_at.is_empty():
			score += 10000.0 if opening == 1 else 0.0
		else:
			score += 150.0 if opening >= 3 else 0.0
		candidates.append({"cell": cell, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["score"] == b["score"]:
			return layout.index(a["cell"]) < layout.index(b["cell"])
		return a["score"] > b["score"]
	)
	for item in candidates:
		var candidate: Vector2i = item["cell"]
		if _leaves_walkable_routes(layout, candidate, walkable - layout.portals.size() - 1):
			return candidate
	return NO_EXIT


func _install_internal_doors(layout: DungeonMap, local_seed: int,
		home_approach: Dictionary[Vector2i, bool] = {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = local_seed ^ 0x37514677
	var density := 0.59
	match layout.biome:
		RoomCatalog.Biome.STARTER, RoomCatalog.Biome.SPACEX:
			density = 0.90
		RoomCatalog.Biome.COPPER, RoomCatalog.Biome.BEAVER, RoomCatalog.Biome.LUMBER:
			density = 0.77
		RoomCatalog.Biome.ARCHIVE, RoomCatalog.Biome.OUTCAST:
			density = 0.34
	# Roll a little variation within each biome, not a fixed door quota.
	density = clampf(density + rng.randf_range(-0.09, 0.09), 0.0, 1.0)
	var excluded: Dictionary[Vector2i, bool] = {layout.start: true}
	if layout.exit != NO_EXIT:
		excluded[layout.exit] = true
	for spawn in layout.enemy_spawns:
		excluded[spawn] = true
	for gate: Vector2i in layout.portals:
		excluded[gate] = true
		for delta in DungeonMap.DIRECTIONS:
			excluded[gate + delta] = true
			for tangent in DungeonMap.DIRECTIONS:
				excluded[gate + delta + tangent] = true
	# Record both ends of a corridor so at most one starts as an obstacle.
	var corridor_at: Dictionary[Vector2i, int] = {}
	var corridors: Array = RoomDungeon.topology(layout).get("corridors", [])
	for i in range(corridors.size()):
		for cell: Vector2i in corridors[i].get("path", []):
			if not corridor_at.has(cell):
				corridor_at[cell] = i
	var distances := layout.distances(layout.start)
	var candidates: Array[Dictionary] = []
	for i in range(distances.size()):
		if distances[i] < 4:
			continue
		@warning_ignore("integer_division")
		var cell := Vector2i(i % layout.size.x, i / layout.size.x)
		var door_gap := (cell - layout.mentor_home_entry).abs()
		if excluded.has(cell) or layout.room_index_at.has(cell) or layout.mentor_home_floor.has(cell) \
				or cell in layout.mentor_home_connector \
				or (layout.mentor_home_entry != NO_EXIT and door_gap.x + door_gap.y < 4):
			continue
		for axis: Vector2i in DungeonMap.DIRECTIONS:
			var side := Vector2i(-axis.y, axis.x)
			var inside := cell + axis
			var outside := cell - axis
			# A door sits in the wall opening at the mouth of a room,
			# never in the middle of a corridor or across a wide arch.
			if not layout.room_index_at.has(inside) or layout.room_index_at.has(outside) \
					or not layout.is_floor(inside) or not layout.is_floor(outside) \
					or layout.portals.has(inside) or layout.portals.has(outside) \
					or outside in layout.mentor_home_connector or layout.mentor_home_floor.has(outside) \
					or layout.is_surface(cell + side) or layout.is_surface(cell - side):
				continue
			candidates.append({"cell": cell, "axis": axis,
				"corridor": corridor_at.get(cell, -1), "roll": rng.randf()})
			break
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["roll"] == b["roll"]:
			return layout.index(a["cell"]) < layout.index(b["cell"])
		return a["roll"] < b["roll"])
	var blocked_corridors: Dictionary[int, bool] = {}
	var placed: Array[Vector2i] = []
	for candidate in candidates:
		if candidate["roll"] >= density:
			break
		var cell: Vector2i = candidate["cell"]
		var too_close := false
		for other in placed:
			var gap := (cell - other).abs()
			if gap.x + gap.y < 4:
				too_close = true
				break
		if too_close:
			continue
		var state := DungeonDoor.State.OPEN
		var corridor: int = candidate["corridor"]
		if not blocked_corridors.has(corridor) and rng.randf() < 0.53:
			state = DungeonDoor.State.CLOSED
			# No keys yet: a rare lock can be forced, never a hard gate.
			if rng.randf() < 0.095:
				state = DungeonDoor.State.LOCKED
		var inside := cell + candidate["axis"] as Vector2i
		if home_approach.has(cell) or (not layout.district_type.is_empty() 				and layout.district_at.get(inside, "") in OutpostDistricts.CIVIC):
			state = DungeonDoor.State.OPEN
		if layout.add_door(DungeonDoor.new(cell, candidate["axis"], state)):
			placed.append(cell)
			if state != DungeonDoor.State.OPEN and corridor >= 0:
				blocked_corridors[corridor] = true


func _leaves_walkable_routes(layout: DungeonMap, candidate: Vector2i, expected: int) -> bool:
	if not _gate_has_approach(layout, candidate, candidate):
		return false
	for former: Vector2i in layout.portals:
		if not _gate_has_approach(layout, former, candidate):
			return false
	var seen := PackedByteArray()
	seen.resize(layout.tiles.size())
	seen[layout.index(layout.start)] = 1
	var queue: Array[Vector2i] = [layout.start]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for direction in DungeonMap.DIRECTIONS:
			var q := p + direction
			if q != candidate and layout.is_floor(q) and not layout.portals.has(q):
				var i := layout.index(q)
				if seen[i] == 0:
					seen[i] = 1
					queue.append(q)
	return queue.size() == expected


func _gate_has_approach(layout: DungeonMap, gate: Vector2i, candidate: Vector2i) -> bool:
	for direction in DungeonMap.DIRECTIONS:
		var q := gate + direction
		if q != candidate and not layout.portals.has(q) and layout.is_floor(q):
			return true
	return false


func save_expedition(turn_count: int, path: String = DEFAULT_SAVE_PATH) -> Error:
	if global_map == null or map == null or player.hp <= 0 or turn_count < 0:
		return ERR_INVALID_DATA
	var locals := _snapshots.duplicate()
	for at: Vector3i in _residents:
		var local: Dictionary = _residents[at]
		locals[at] = ExpeditionSave.encode_local(local["map"], local["enemies"])
	return ExpeditionSave.write(path, {
		"seed": seed_value, "coordinates": coordinates, "turn_count": turn_count,
		"district_generation": _district_generation,
		"player": ExpeditionSave.encode_player(player), "locals": locals,
		"charted": _charted, "links": _known_links, "known_cells": _known_cells, "known_doors": _known_doors,
	})


static func has_saved_expedition(path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


static func clear_saved_expedition(path: String = DEFAULT_SAVE_PATH) -> Error:
	return ExpeditionSave.clear(path)


static func load_expedition(rules: GameBalance, settings: DungeonSettings, regular: EnemyProfile, elite: EnemyProfile,
		path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	var data := ExpeditionSave.read(path)
	if not data.get("seed") is int or not data.get("coordinates") is Vector3i or not data.get("turn_count") is int or data["turn_count"] < 0:
		return {}
	for key in ["locals", "charted", "links", "known_cells"]:
		if not data.get(key) is Dictionary:
			return {}
	var world := WorldState.new(data["seed"], rules, settings, regular, elite, true, true, false)
	world._district_generation = data.get("district_generation", false) == true
	var at: Vector3i = data["coordinates"]
	if world.global_map.biome_at(at) == -1 or not data["locals"].has(at):
		return {}
	for sector: Variant in data["locals"]:
		if not sector is Vector3i or world.global_map.biome_at(sector) < 0 or not data["locals"][sector] is Dictionary:
			return {}
		world._snapshots[sector] = data["locals"][sector]
		world._charted[sector] = VISITED
	for sector: Variant in data["charted"]:
		if sector is Vector3i and world.global_map.biome_at(sector) >= 0 and data["charted"][sector] == DISCOVERED:
			world._charted[sector] = maxi(world._charted.get(sector, UNKNOWN), DISCOVERED)
	for sector: Variant in data["links"]:
		if not sector is Vector3i or not world._charted.has(sector) or not data["links"][sector] is Array:
			continue
		for neighbor: Variant in data["links"][sector]:
			if neighbor is Vector3i and world._charted.has(neighbor):
				world._learn_link(sector, neighbor)
	for sector: Variant in data["known_cells"]:
		if not sector is Vector3i or not world._snapshots.has(sector) or not data["known_cells"][sector] is Dictionary:
			continue
		var known := {}
		for cell: Variant in data["known_cells"][sector]:
			if cell is Vector2i:
				known[cell] = true
		world._known_cells[sector] = known
	var raw_doors: Variant = data.get("known_doors")
	for sector: Vector3i in world._known_cells:
		var known: Dictionary = world._known_cells[sector]
		var remembered := {}
		if raw_doors is Dictionary and raw_doors.get(sector) is Dictionary:
			for cell: Variant in raw_doors[sector]:
				var state: Variant = raw_doors[sector][cell]
				if known.has(cell) and state is int and state >= DungeonDoor.State.OPEN and state <= DungeonDoor.State.LOCKED:
					remembered[cell] = state
		elif raw_doors == null:
			# Old saves had no door memory. Door changes were player-only.
			var legacy: Variant = world._snapshots[sector].get("doors", [])
			if legacy is Array:
				for entry: Variant in legacy:
					if entry is Dictionary and known.has(entry.get("cell")) and entry.get("state") is int:
						remembered[entry["cell"]] = entry["state"]
		world._known_doors[sector] = remembered
	var active := world._get_sector(at)
	if active.is_empty() or not ExpeditionSave.decode_player(world.player, data.get("player"), active["map"]):
		return {}
	world._activate(at, active, world.player.cell)
	return {"world": world, "turn_count": data["turn_count"]}
