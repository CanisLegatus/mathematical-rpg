class_name FieldEncounter
extends RefCounted
## A paused field standoff. Routes are planned once; the view and roster
## share that plan. No monster is added by the presentation layer.

const CAPACITY := 15
const APPROACH_LIMIT := 7
const PATROL_APPROACH_LIMIT := 11
const FLEE_COST := 3
const FLEE_SECONDS := 5.5
const FRIENDLY_VIEW := 7
const FRIENDLY_APPROACH_LIMIT := 7
const MENTOR_MAX_HP := 38

var leader: EnemyState
var roster: Array[EnemyState] = []
var routes: Array = []
var friendlies: Array[BattleAlly] = []
var friendly_routes: Array = []
var field_friends: Dictionary[BattleAlly, EnemyState] = {}
var friendly_origins: Array[Vector2i] = []
var hero_cell: Vector2i
var player_initiated: bool
var trial: MathEngine.Trial
var paid := false
var flee_difficulty := 1
var _world: WorldState


func _init(world: WorldState, attacker: EnemyState, initiated_by_player: bool, provocation := false) -> void:
	_world = world
	leader = attacker
	hero_cell = world.player.cell
	player_initiated = initiated_by_player
	roster.append(leader)
	var still: Array[Vector2i] = []
	routes.append(still)
	_find_reinforcements()
	if not provocation:
		_find_friendlies()


func stamina_left() -> int:
	return _world.player.field_stamina()


func can_flee() -> bool:
	return not player_initiated and trial == null and stamina_left() > 0 and not retreat_path().is_empty()


func begin_flee(arithmetic: MathEngine, now_ms: int) -> bool:
	if not can_flee():
		return false
	var maximum := _world.player.field_stamina_max()
	var before := stamina_left()
	_world.player.stamina_spent += mini(before, FLEE_COST)
	paid = true
	# Difficulty uses strength left at the decision, rather than total health.
	flee_difficulty = clampi(2 + roundi(9.0 * (1.0 - float(before) / float(maximum))), 2, 11)
	trial = arithmetic.begin(flee_difficulty, FLEE_SECONDS, now_ms)
	return true


func advance_foes() -> void:
	# Positions were reserved during planning. Changing them only on resolution
	# lets the map view animate from the original authoritative cells.
	for i in range(roster.size()):
		var path: Array[Vector2i] = routes[i]
		if not path.is_empty():
			roster[i].cell = path[-1]


func _find_reinforcements() -> void:
	var sector := _world.map
	var occupied := _world.traversal_occupancy()
	occupied[hero_cell] = true
	for gate: Vector2i in sector.portals:
		occupied[gate] = true
	var candidates: Array[EnemyState] = []
	for enemy: EnemyState in _world.enemies:
		if enemy == leader or enemy.hp <= 0 or enemy.neutral or enemy.behavior == EnemyState.Behavior.FIGHT \
				or enemy.profile.field_faction != leader.profile.field_faction:
			continue
		if sector.npc_battle != null and sector.npc_battle.locks(enemy):
			continue
		var distance := (enemy.cell - hero_cell).abs()
		if maxi(distance.x, distance.y) <= _approach_limit(enemy):
			candidates.append(enemy)
	candidates.sort_custom(func(a: EnemyState, b: EnemyState) -> bool:
		var a_group := _same_patrol(a)
		var b_group := _same_patrol(b)
		if a_group != b_group:
			return a_group
		var da := (a.cell - hero_cell).length_squared()
		var db := (b.cell - hero_cell).length_squared()
		return da < db or (da == db and sector.index(a.cell) < sector.index(b.cell)))
	var formation := {}
	for enemy in roster + candidates:
		for tile in enemy.occupied_cells():
			formation[tile] = true
	for enemy: EnemyState in candidates:
		if roster.size() >= CAPACITY:
			break
		var approach := reserve_route(_world, enemy.cell, hero_cell, occupied, _approach_limit(enemy), enemy.field_footprint(), formation)
		if not approach["joined"]:
			continue
		var path: Array[Vector2i] = approach["path"]
		if not path.is_empty():
			for tile in enemy.occupied_cells(path[-1]):
				occupied[tile] = true
				formation[tile] = true
		roster.append(enemy)
		routes.append(path)


func _find_friendlies() -> void:
	var sector := _world.map
	var battle := sector.npc_battle
	if not sector.mentor_hostile and sector.is_floor(sector.mentor_cell) and sector.mentor_battle_hp != 0 \
			and FieldAggro.hostile(sector.field_hostilities, sector.mentor_field_faction(), leader.profile.field_faction) \
			and not (battle != null and battle.locks_mentor(sector.mentor_cell)):
		_admit_friendly(mentor_snapshot(sector))
	var watch: Array[EnemyState] = []
	for actor: EnemyState in _world.enemies:
		if actor.hp > 0 and actor.neutral and OutpostPopulation.is_watch(actor) \
				and OutpostPopulation.hostile_to(_world, actor, leader) \
				and (battle == null or not battle.locks(actor)):
			watch.append(actor)
	watch.sort_custom(func(a: EnemyState, b: EnemyState) -> bool:
		var da := a.cell.distance_squared_to(hero_cell)
		var db := b.cell.distance_squared_to(hero_cell)
		return da < db or (da == db and sector.index(a.cell) < sector.index(b.cell)))
	var rallied := {}
	for actor in watch:
		var ally := OutpostCombat.as_ally(actor)
		ally.use_fatigue = true
		if _admit_friendly(ally):
			field_friends[ally] = actor
			rallied[actor] = true
	# A witness can call the rest of the squad around a corner. An unalerted
	# guard across the map does not read the player's location from the HUD.
	for actor in watch:
		if rallied.has(actor) or actor.outpost_squad == 0:
			continue
		var witness := false
		for member: EnemyState in rallied:
			if actor.outpost_squad == member.outpost_squad:
				witness = true
				break
		if not witness:
			continue
		var ally := OutpostCombat.as_ally(actor)
		ally.use_fatigue = true
		if _admit_friendly(ally, true):
			field_friends[ally] = actor


func advance_watch() -> void:
	for i in range(friendlies.size()):
		var ally := friendlies[i]
		var actor: EnemyState = field_friends.get(ally)
		var path: Array[Vector2i] = friendly_routes[i]
		if actor == null or path.is_empty():
			continue
		actor.cell = path[-1]
		ally.cell = actor.cell
		actor.field_step_path.clear()
		actor.field_step_origin = actor.cell


static func mentor_snapshot(sector: DungeonMap, for_training := false) -> BattleAlly:
	var mentor := BattleAlly.new("Профессор Жульбэн", sector.mentor_cell, MENTOR_MAX_HP, MENTOR_MAX_HP)
	mentor.restore_traits(sector.mentor_traits)
	mentor.hp = mentor.max_hp if for_training or sector.mentor_battle_hp < 0 else clampi(sector.mentor_battle_hp, 0, mentor.max_hp)
	mentor.stamina = mentor.stamina_max if for_training or sector.mentor_battle_stamina < 0 \
		else clampi(sector.mentor_battle_stamina, 0, mentor.stamina_max)
	mentor.calc = mentor.calc_max
	return mentor


func _admit_friendly(candidate: BattleAlly, alerted := false) -> bool:
	var start := candidate.cell
	if friendlies.size() >= CAPACITY or not _world.map.is_floor(start) or candidate.hp <= 0:
		return false
	if not alerted:
		if (start - hero_cell).length_squared() > FRIENDLY_VIEW * FRIENDLY_VIEW:
			return false
		var threat := FieldAggro.Target.new(leader.get_instance_id(), leader.cell, leader.profile.field_faction, leader)
		if not _world._visible_from(start, hero_cell) or not FieldAggro.can_see(_world, start, 1, threat, FRIENDLY_VIEW):
			return false
	var occupied := _world.traversal_occupancy()
	for gate: Vector2i in _world.map.portals:
		occupied[gate] = true
	occupied[_world.map.exit] = true
	occupied[hero_cell] = true
	for i in range(routes.size()):
		var route: Array[Vector2i] = routes[i]
		if not route.is_empty():
			for tile in roster[i].occupied_cells(route[-1]):
				occupied[tile] = true
	for route: Array[Vector2i] in friendly_routes:
		if not route.is_empty():
			occupied[route[-1]] = true
	occupied.erase(start)
	var path: Array[Vector2i] = []
	if not _friendly_approach(start, occupied, path, PATROL_APPROACH_LIMIT if alerted else FRIENDLY_APPROACH_LIMIT):
		var formation := {}
		for i in range(friendly_origins.size()):
			formation[friendly_origins[i]] = true
			var route: Array[Vector2i] = friendly_routes[i]
			if not route.is_empty():
				formation[route[-1]] = true
		var reserve := reserve_route(_world, start, hero_cell, occupied,
			PATROL_APPROACH_LIMIT if alerted else FRIENDLY_APPROACH_LIMIT, 1, formation, true)
		if not reserve["joined"]:
			return false
		path = reserve["path"]
	friendlies.append(candidate)
	friendly_origins.append(start)
	friendly_routes.append(path)
	return true


func _friendly_approach(start: Vector2i, occupied: Dictionary, path: Array[Vector2i], reach: int) -> bool:
	var sector := _world.map
	var pending: Array[Vector2i] = [start]
	var previous := {start: start}
	var depth := {start: 0}
	var head := 0
	while head < pending.size():
		var tile := pending[head]
		head += 1
		if sector.can_step(tile, hero_cell, occupied, true):
			while tile != start:
				path.push_front(tile)
				tile = previous[tile]
			return true
		var distance: int = depth[tile]
		if distance >= reach:
			continue
		for delta: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var next := tile + delta
			if previous.has(next) or not sector.can_step(tile, next, occupied):
				continue
			previous[next] = tile
			depth[next] = distance + 1
			pending.append(next)
	return false


func _same_patrol(actor: EnemyState) -> bool:
	return leader.patrol_id != 0 and actor.patrol_id == leader.patrol_id


func _approach_limit(actor: EnemyState) -> int:
	return PATROL_APPROACH_LIMIT if _same_patrol(actor) else APPROACH_LIMIT


## A reserve blocked only by its own line can queue at its legal current
## tile. Ghosting teammates is used for eligibility, never for a move.
## Terrain, closed doors, hostile bodies and portals still block the call.
static func reserve_route(world: WorldState, start: Vector2i, focus: Vector2i,
		occupied: Dictionary, reach: int, extent: int, formation: Dictionary, exact_contact := false) -> Dictionary:
	var route := plan_approach(world, start, focus, occupied, reach, extent, exact_contact)
	if route["joined"] or formation.is_empty():
		return route
	var visit := occupied.duplicate()
	for tile: Vector2i in formation:
		if tile != focus and tile != world.player.cell and not world.map.portals.has(tile) and tile != world.map.exit:
			visit.erase(tile)
	var queued := plan_approach(world, start, focus, visit, reach, extent, true)
	if queued["joined"]:
		route["joined"] = true
	return route


static func plan_approach(world: WorldState, start: Vector2i, focus: Vector2i, occupied: Dictionary, reach: int, extent := 1, exact_contact := false) -> Dictionary:
	var sector := world.map
	var path: Array[Vector2i] = []
	var visited := {start: start}
	var depth := {start: 0}
	var pending: Array[Vector2i] = [start]
	var cursor := 0
	var best := start
	var initial := _range_squared(start, extent, focus)
	var best_distance := initial
	var connected := EnemyFieldGeometry.contact_direction(sector, start, extent, focus, occupied) != Vector2i.ZERO
	var local := occupied.duplicate()
	for source in EnemyFieldGeometry.cells(start, extent):
		local.erase(source)
	while cursor < pending.size():
		var at := pending[cursor]
		cursor += 1
		var steps: int = depth[at]
		if steps >= reach:
			continue
		for direction: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var to := at + direction
			# A wall, shut door or blocked corner is never a route.
			if visited.has(to) or not EnemyFieldGeometry.can_step(sector, at, to, extent, local):
				continue
			visited[to] = at
			depth[to] = steps + 1
			pending.append(to)
			var range_squared := _range_squared(to, extent, focus)
			if EnemyFieldGeometry.contact_direction(sector, to, extent, focus, local) != Vector2i.ZERO:
				connected = true
			if range_squared < best_distance and range_squared <= 13:
				best_distance = range_squared
				best = to
	if not connected and not exact_contact:
		# A third row may queue outside the ring, but can only reinforce
		# when it really shares a walkable approach to the engagement.
		for tile: Vector2i in visited:
			if _range_squared(tile, extent, focus) <= 8 and world._visible_from(focus, tile):
				connected = true
				break
	if not connected:
		return {"joined": false, "path": path}
	# A front rank can already occupy every adjacent space. A fighter in a
	# connected back rank still joins, without inventing a ribbon or tile.
	if best == start:
		return {"joined": initial <= 13, "path": path}
	while best != start:
		path.push_front(best)
		best = visited[best]
	return {"joined": true, "path": path}


static func _range_squared(anchor: Vector2i, extent: int, focus: Vector2i) -> int:
	return focus.distance_squared_to(focus.clamp(anchor, anchor + Vector2i.ONE * (extent - 1)))


func retreat_path() -> Array[Vector2i]:
	var sector := _world.map
	var occupied := _world.traversal_occupancy()
	for i in range(routes.size()):
		var reserved: Array[Vector2i] = routes[i]
		if not reserved.is_empty():
			for tile in roster[i].occupied_cells(reserved[-1]):
				occupied[tile] = true
	for portal: Vector2i in sector.portals:
		occupied[portal] = true
	occupied[sector.exit] = true
	var result: Array[Vector2i] = []
	var best := -INF
	var initial_range := _range_squared(leader.cell, leader.field_footprint(), hero_cell)
	for direction: Vector2i in DungeonMap.MOVE_DIRECTIONS:
		var near := hero_cell + direction
		if not sector.can_step(hero_cell, near, occupied) or _range_squared(leader.cell, leader.field_footprint(), near) <= initial_range:
			continue
		for stride: Vector2i in [Vector2i.ZERO, direction]:
			var far := near + stride
			if far != near and not sector.can_step(near, far, occupied):
				continue
			var distance := _range_squared(leader.cell, leader.field_footprint(), far)
			var nearest := 999
			for i in range(roster.size()):
				var path: Array[Vector2i] = routes[i]
				var cell := roster[i].cell if path.is_empty() else path[-1]
				nearest = mini(nearest, _range_squared(cell, roster[i].field_footprint(), far))
			var score := float(distance) + float(nearest) * 2.0 + (3.0 if far != near else 0.0)
			if score > best:
				best = score
				result.assign([near] if far == near else [near, far])
	return result
