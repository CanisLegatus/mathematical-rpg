class_name SkeletonPatrols
extends RefCounted
## Active-sector simulation only. Each earned tile gets one local decision;
## alerted actors share short distance fields to the last observed player tile.

const MAX_LIVING := 32
const MAX_RECORDS := 80
const SPAWN_PERIOD := 24
const SPAWN_CLEARANCE := WorldState.FOG_RADIUS + 2
const PURSUIT_HORIZON := 15
const RESIDENT_SIGHT := WorldState.FOG_RADIUS
const HERO_ID := -1
const RESIDENT_ID := -2
const MEMORY_TURNS := FieldAggro.TRAIL_TURNS
const MAX_GROUP := 15
const NONE := Vector2i(-1, -1)

var world: WorldState
var cursor := 0
var cohort: Array[EnemyState] = []
var leaders: Dictionary[int, EnemyState] = {}
var leader_old_cells: Dictionary[int, Vector2i] = {}
var pack_sight: Dictionary[int, Vector2i] = {}
var budgets: Dictionary[EnemyState, int] = {}
var _budgeted := false
var watch_contact: Dictionary = {}
var npc_contacts: Array[EnemyState] = []
var resident_ambush := false
var resident_already_acted := false
var field_impacts: Array[Dictionary] = []
var _field_pursuers: Array[FieldAggro.Target] = []
var occupied: Dictionary = {}
var fields: Dictionary[Vector2i, PackedInt32Array] = {}
var rat_fields: Dictionary[Vector2i, PackedInt32Array] = {}


static func enabled(state: WorldState) -> bool:
	return state.global_map != null and state.map.biome == RoomCatalog.Biome.STARTER


func _init(state: WorldState) -> void:
	world = state
	world.map.patrol_turns += 1
	watch_contact = OutpostPopulation.advance(world)
	# Hand-built test and showcase maps can have encounters but never
	# receive a production population. An old save seeds once on first use.
	if not RoomDungeon.topology(world.map).is_empty():
		_replenish()
	occupied = world.traversal_occupancy()
	for gate: Vector2i in world.map.portals:
		if gate != world.player.cell:
			occupied[gate] = true
	occupied[world.player.cell] = true
	for actor: EnemyState in world.enemies:
		if not actor.hp or actor.patrol_id == 0:
			continue
		if _hostile_to_hero(actor) and _sees_hero(actor):
			pack_sight[actor.patrol_id] = world.player.cell
		if not leaders.has(actor.patrol_id) or actor.patrol_leader:
			leaders[actor.patrol_id] = actor
	for id: int in leaders:
		leaders[id].patrol_leader = true
		leader_old_cells[id] = leaders[id].cell
	# Put each leader ahead of its followers without sorting or changing the
	# authoritative enemy list (used by save and field presentation).
	for actor: EnemyState in world.enemies:
		if actor.hp > 0 and not actor.neutral and not actor.is_shopkeeper() and (actor.patrol_id == 0 or actor == leaders.get(actor.patrol_id)):
			cohort.append(actor)
	for actor: EnemyState in world.enemies:
		if actor.hp > 0 and not actor.neutral and not actor.is_shopkeeper() and actor.patrol_id != 0 and actor != leaders.get(actor.patrol_id):
			cohort.append(actor)


func advance(attacked_by_player: EnemyState) -> EnemyState:
	# The round survives a combat pause. Accrue each field clock exactly once,
	# before leaders can ask followers to give ground in a dead end.
	if not _budgeted:
		_budgeted = true
		for actor: EnemyState in cohort:
			if actor.hp > 0 and actor != attacked_by_player and not _locked(actor):
				budgets[actor] = actor.take_field_steps()
		world.map.mentor_step_path = []
		world.map.mentor_step_origin = world.map.mentor_cell
	while cursor < cohort.size():
		var actor := cohort[cursor]
		cursor += 1
		if actor.hp <= 0 or actor == attacked_by_player or _locked(actor) or npc_contacts.has(actor):
			_refresh_occupancy_for_combat(actor)
			continue
		if actor.profile.kind == EnemyProfile.Kind.DROWNED:
			var contact := _advance_drowned(actor)
			if not field_impacts.is_empty():
				return null  # authoritative impact ends this field action
			if contact:
				return actor
			continue
		var hero := world.player.cell
		var focus := _resident_challenge(actor)
		if focus != null:
			if _close_on_resident(actor, focus):
				return actor
			continue
		if not _hostile_to_hero(actor):
			FieldAggro.forget(actor)
			actor.behavior = EnemyState.Behavior.IDLE
			for substep in range(budgets.get(actor, 0)):
				budgets[actor] -= 1
				_step(actor, _wander(actor))
			continue
		if world.map.can_step(actor.cell, hero, occupied, true):
			return actor
		# Pack reports are snapshots. A combat pause or a knockback can
		# move the player between the report and this member's turn.
		var sighting: Vector2i = pack_sight.get(actor.patrol_id, NONE)
		if sighting != hero and _sees_hero(actor):
			sighting = hero
		if sighting != NONE:
			FieldAggro.observe(actor, HERO_ID, sighting)
			if actor.behavior == EnemyState.Behavior.IDLE:
				actor.behavior = EnemyState.Behavior.ALERT
				continue
		else:
			FieldAggro.age_trail(actor)
		var chasing := actor.patrol_memory > 0
		actor.behavior = EnemyState.Behavior.CHASE if chasing else EnemyState.Behavior.IDLE
		for substep in range(budgets.get(actor, 0)):
			# A quick actor can see a new, closer enemy after the first tile.
			if substep > 0:
				focus = _resident_challenge(actor)
				if focus != null:
					if _close_on_resident(actor, focus):
						return actor
					break
				if world.map.can_step(actor.cell, hero, occupied, true):
					return actor
				if _sees_hero(actor):
					FieldAggro.observe(actor, HERO_ID, hero)
					chasing = true
					actor.behavior = EnemyState.Behavior.CHASE
			budgets[actor] -= 1
			_step(actor, _chase(actor) if chasing else _wander(actor))
	if npc_contacts.is_empty() and not resident_already_acted:
		resident_already_acted = true
		_advance_resident(attacked_by_player)
	return null


func _advance_drowned(actor: EnemyState) -> bool:
	var available: int = budgets.get(actor, 0)
	var steps := 0
	# Crossing the threshold during this enemy action is presentation-only
	# until the hero has had one decision with the threatened lane visible.
	var readied_last_turn := actor.charge_ready()
	while steps <= available:
		var targets: Array[FieldAggro.Target] = [
			FieldAggro.Target.new(HERO_ID, world.player.cell, FieldAggro.EXPLORERS),
		]
		if _resident_available() and not _in_disengagement(actor):
			targets.append(FieldAggro.Target.new(RESIDENT_ID, world.map.mentor_cell, world.map.mentor_field_faction()))
		var choice := FieldAggro.pick(world, actor.cell, actor.profile.field_faction, actor.detection,
			targets, occupied, actor.field_focus, actor.field_footprint())
		if choice == null:
			actor.reset_field_charge()
			if steps == 0:
				FieldAggro.age_trail(actor)
			if actor.patrol_memory <= 0:
				actor.behavior = EnemyState.Behavior.IDLE
				if steps < available:
					_step(actor, _wander(actor))
				return false
			actor.behavior = EnemyState.Behavior.CHASE
			if steps >= available:
				return false
			_step(actor, _large_trail_step(actor))
			steps += 1
			continue
		FieldAggro.observe(actor, choice.target.id, choice.target.cell)
		actor.behavior = EnemyState.Behavior.CHASE
		if choice.distance == 0:
			var direction := EnemyFieldGeometry.contact_direction(world.map, actor.cell, actor.field_footprint(),
				choice.target.cell, occupied)
			if actor.charge_ready() and actor.charge_can_correct(direction) and EnemyFieldGeometry.can_step(
					world.map, actor.cell, actor.cell + direction, actor.field_footprint(), occupied, choice.target.cell):
				if not readied_last_turn:
					return false
				_drive_hit(actor, choice.target, direction)
				return false
			actor.reset_field_charge()
			if choice.target.id == RESIDENT_ID:
				_register_contact(actor)
				return false
			return true
		if steps >= available:
			return false
		var direction := choice.step - actor.cell
		if actor.start_charge_step(direction):
			actor.field_step_remainder = 0
			available = steps + 1
		_step(actor, choice.step)
		actor.gain_field_charge()
		steps += 1
	return false


func _drive_hit(actor: EnemyState, victim: FieldAggro.Target, direction: Vector2i) -> void:
	var sector := world.map
	var path: Array[Vector2i] = []
	var origin := victim.cell
	var finish := origin
	var impact := origin + direction
	var wall := false
	occupied.erase(origin)
	# Straight flight cannot cross an edge, an occupied tile, a closed door,
	# a corner, or a gate. Only a solid impact owns the 50% wall damage.
	for _sample in range(sector.size.x + sector.size.y):
		var next := finish + direction
		impact = next
		if sector.portals.has(next) or next == sector.exit or occupied.has(next):
			break
		if not sector.can_step(finish, next, occupied):
			wall = _solid_field_barrier(sector, next)
			if not wall and direction.x != 0 and direction.y != 0:
				for flank in [finish + Vector2i(direction.x, 0), finish + Vector2i(0, direction.y)]:
					if _solid_field_barrier(sector, flank):
						wall = true
						impact = flank
						break
			break
		finish = next
		path.append(finish)
	occupied[finish] = true
	var player_hit := victim.id == HERO_ID
	var hp_before := world.player.hp if player_hit else FieldEncounter.mentor_snapshot(sector).hp
	@warning_ignore("integer_division")
	var damage := hp_before / 2 if wall else 0
	var hp_after := hp_before - damage
	if player_hit:
		world.player.hp = hp_after
		world.player.cell = finish
		world.reveal_from_player()
	else:
		sector.mentor_battle_hp = hp_after
		sector.mentor_cell = finish
		sector.mentor_step_origin = origin
		sector.mentor_step_path.assign(path)
	actor.reset_field_charge()
	actor.field_step_remainder = 0
	field_impacts.append({
		"source": actor, "source_cell": actor.cell, "victim": &"player" if player_hit else &"mentor",
		"origin": origin, "path": path, "finish": finish, "direction": direction, "impact": impact,
		"wall": wall, "damage": damage, "hp_before": hp_before, "hp_after": hp_after,
	})


func _solid_field_barrier(sector: DungeonMap, tile: Vector2i) -> bool:
	var door := sector.door_at(tile)
	return not sector.is_surface(tile) or (door != null and not door.passable())


func _hostile_to_hero(actor: EnemyState) -> bool:
	return FieldAggro.hostile(world.map.field_hostilities, actor.profile.field_faction, FieldAggro.EXPLORERS)


func _resident_available() -> bool:
	var sector := world.map
	return sector.mentor_battle_hp != 0 and sector.is_floor(sector.mentor_cell) \
		and (sector.npc_battle == null or not sector.npc_battle.is_active())


func _in_disengagement(actor: EnemyState) -> bool:
	# Cooldown is for the same opponents after an inconclusive fight, not
	# immunity for a different fighter who arrives during those turns.
	var sector := world.map
	return sector.npc_battle_cooldown > 0 and sector.npc_battle != null and sector.npc_battle.opponents.has(actor)


func _resident_challenge(actor: EnemyState) -> FieldAggro.Choice:
	if not _resident_available() or _in_disengagement(actor):
		return null
	var sector := world.map
	var delta := (actor.cell - sector.mentor_cell).abs()
	if maxi(delta.x, delta.y) > actor.detection or not world._visible_from(actor.cell, sector.mentor_cell) \
			or not FieldAggro.hostile(sector.field_hostilities, actor.profile.field_faction, sector.mentor_field_faction()):
		return null
	var candidates: Array[FieldAggro.Target] = [
		FieldAggro.Target.new(HERO_ID, world.player.cell, FieldAggro.EXPLORERS),
		FieldAggro.Target.new(RESIDENT_ID, sector.mentor_cell, sector.mentor_field_faction()),
	]
	var preferred := actor.field_focus
	if preferred == 0 and (actor.behavior == EnemyState.Behavior.CHASE or actor.patrol_memory > 0):
		preferred = HERO_ID
	var choice := FieldAggro.pick(world, actor.cell, actor.profile.field_faction, actor.detection, candidates, occupied, preferred)
	return choice if choice != null and choice.target.id == RESIDENT_ID else null


func _close_on_resident(actor: EnemyState, choice: FieldAggro.Choice) -> bool:
	FieldAggro.observe(actor, RESIDENT_ID, choice.target.cell)
	actor.behavior = EnemyState.Behavior.CHASE
	if choice.distance == 0:
		_register_contact(actor)
		return false
	while budgets.get(actor, 0) > 0:
		budgets[actor] -= 1
		_step(actor, choice.step)
		choice = _resident_challenge(actor)
		if choice == null:
			# The next available tile may be toward the hero again.
			var hero := world.player.cell
			if _hostile_to_hero(actor) and _sees_hero(actor):
				FieldAggro.observe(actor, HERO_ID, hero)
				while budgets.get(actor, 0) > 0 and not world.map.can_step(actor.cell, hero, occupied, true):
					budgets[actor] -= 1
					_step(actor, _chase(actor))
				return world.map.can_step(actor.cell, hero, occupied, true)
			return false
		if choice.distance == 0:
			_register_contact(actor)
			return false
	return false


func _advance_resident(attacked_by_player: EnemyState) -> void:
	var sector := world.map
	if not _resident_available():
		return
	_field_pursuers.clear()
	if sector.mentor_hostile:
		_field_pursuers.append(FieldAggro.Target.new(HERO_ID, world.player.cell, FieldAggro.EXPLORERS))
	for enemy in cohort:
		if enemy != attacked_by_player and enemy.hp > 0 and not _locked(enemy) and not _in_disengagement(enemy):
			_field_pursuers.append(FieldAggro.Target.new(enemy.get_instance_id(), enemy.cell, enemy.profile.field_faction, enemy))
	var speed := int(sector.mentor_traits.get("speed", 100))
	var credit := sector.mentor_step_remainder + maxi(0, speed)
	sector.mentor_step_remainder = credit % EnemyState.FIELD_STEP_UNIT
	@warning_ignore("integer_division")
	var steps: int = credit / EnemyState.FIELD_STEP_UNIT
	for i in range(steps + 1):
		var origin := sector.mentor_cell
		var choice := FieldAggro.pick(world, origin, sector.mentor_field_faction(), RESIDENT_SIGHT,
			_field_pursuers, occupied, sector.mentor_focus)
		if choice == null:
			sector.mentor_focus = 0
			if sector.mentor_hostile:
				sector.mentor_home_activity = -1
				break
			var wander := MentorHome.idle_step(sector, occupied, i < steps)
			if wander != NONE:
				var entry := sector.door_at(wander)
				if wander == sector.mentor_home_entry and entry != null and entry.allows(DungeonDoor.Action.OPEN):
					entry.state = DungeonDoor.State.OPEN
					world.reveal_from_player()
					break
				occupied.erase(origin)
				sector.mentor_cell = wander
				occupied[wander] = true
				sector.mentor_step_path.append(wander)
				fields.clear()
			break
		sector.mentor_home_activity = -1
		sector.mentor_focus = choice.target.id
		if choice.distance == 0:
			if choice.target.id == HERO_ID:
				resident_ambush = true
			else:
				_register_contact(choice.target.body)
			break
		if i >= steps:
			break
		occupied.erase(origin)
		sector.mentor_cell = choice.step
		occupied[choice.step] = true
		sector.mentor_step_path.append(choice.step)
		fields.clear()


func _register_contact(actor: EnemyState) -> void:
	if not npc_contacts.has(actor):
		npc_contacts.append(actor)


func _locked(actor: EnemyState) -> bool:
	return world.map.npc_battle != null and world.map.npc_battle.locks(actor)


func refresh_after_combat() -> void:
	# Reinforcements can move from their planned starting cells, and some
	# can die. Rebuild only occupancy on resume; never hand out a second turn.
	occupied = world.traversal_occupancy()
	for gate: Vector2i in world.map.portals:
		if gate != world.player.cell:
			occupied[gate] = true
	occupied[world.player.cell] = true
	fields.clear()
	rat_fields.clear()


func _refresh_occupancy_for_combat(actor: EnemyState) -> void:
	if actor.hp == 0:
		for tile in actor.occupied_cells():
			if occupied.has(tile) and world.enemy_at(tile) == null and tile != world.player.cell and not world.map.portals.has(tile):
				occupied.erase(tile)


func _sees_hero(actor: EnemyState) -> bool:
	var relative := (actor.cell - world.player.cell).abs()
	return maxi(relative.x, relative.y) <= actor.detection and world._visible_from(actor.cell, world.player.cell)


func _step(actor: EnemyState, destination: Vector2i) -> void:
	if destination == actor.cell:
		return
	for tile in actor.occupied_cells():
		occupied.erase(tile)
	actor.patrol_heading = destination - actor.cell
	actor.move_on_field(destination)
	for tile in actor.occupied_cells():
		occupied[tile] = true


func _wander(actor: EnemyState) -> Vector2i:
	var map := world.map
	if not map.district_type.is_empty():
		# A provoked local is still a local when not chasing anyone.
		if not actor.outpost_role.is_empty():
			var next := DistrictRoutines.routine_step(world, actor, occupied)
			var door := map.door_at(next)
			if door != null and door.allows(DungeonDoor.Action.OPEN):
				door.state = DungeonDoor.State.OPEN
				return actor.cell
			return next
		var habitat := DistrictRoutines.habitat(actor.profile.kind)
		if not DistrictRoutines.footprint_allowed(map, actor.cell, actor.field_footprint(), habitat):
			return DistrictRoutines.home_step(map, actor, occupied, habitat, false)
	var leader: EnemyState = leaders.get(actor.patrol_id)
	var follows := leader != null and leader != actor and leader.hp > 0
	var target := leader.cell if follows else actor.cell
	if follows:
		var spacing := (target - actor.cell).abs()
		if maxi(spacing.x, spacing.y) <= 1:
			# Stay together rather than crowding the leader's former tile.
			# In a queue take the previous tile only as the leader advances.
			return actor.cell
	var best := actor.cell
	var score_best := -INF
	var initial := (target - actor.cell).length_squared()
	var previous: Vector2i = leader_old_cells.get(actor.patrol_id, target)
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value ^ (world.map.patrol_turns * 2113) ^ (world.map.index(actor.cell) * 157)
	for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
		var next := actor.cell + d
		if not _routine_step(actor, actor.cell, next):
			continue
		var score := rng.randf_range(-0.2, 0.9)
		if follows:
			var distance := (next - target).length_squared()
			if distance > initial or next == target:
				continue
			score += float(initial - distance) * 1.4
			if next == previous:
				score += 1.6
			if d == -actor.patrol_heading:
				score -= 0.35
		else:
			if d == actor.patrol_heading:
				score += 1.15
			elif d == -actor.patrol_heading:
				score -= 1.5
			if absi(d.x) + absi(d.y) == 1:
				score += 0.20
		if score > score_best:
			score_best = score
			best = next
	if follows and best == actor.cell and initial > 5:
		return _follow_corner(actor, previous if previous != actor.cell else target, true)
	if best == actor.cell and actor.patrol_leader and actor.patrol_id != 0:
		_yield_dead_end(actor)
		for d: Vector2i in DungeonMap.DIRECTIONS:
			if _routine_step(actor, actor.cell, actor.cell + d):
				return actor.cell + d
	return best


func _yield_dead_end(leader: EnemyState) -> void:
	# A front rank can reach a blind corridor with the whole tail pressed
	# behind it. The back ranks take their ordinary steps first to turn
	# around without walking through bodies or sticking forever.
	var tail: Array[EnemyState] = []
	for actor: EnemyState in cohort:
		if actor != leader and actor.patrol_id == leader.patrol_id and actor.hp > 0 and actor.patrol_memory == 0 and budgets.get(actor, 0) > 0:
			tail.append(actor)
	tail.sort_custom(func(a: EnemyState, b: EnemyState) -> bool:
		var da := (a.cell - leader.cell).length_squared()
		var db := (b.cell - leader.cell).length_squared()
		return da > db or (da == db and world.map.index(a.cell) < world.map.index(b.cell)))
	for follower: EnemyState in tail:
		var best := follower.cell
		var distance := (best - leader.cell).length_squared()
		for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var next := follower.cell + d
			var separation := (next - leader.cell).length_squared()
			if separation > distance and _routine_step(follower, follower.cell, next):
				best = next
				distance = separation
		if best != follower.cell:
			budgets[follower] -= 1
			_step(follower, best)


func _routine_step(actor: EnemyState, start: Vector2i, goal: Vector2i) -> bool:
	return DistrictRoutines.step_allowed(world.map, start, goal, actor.field_footprint(),
		DistrictRoutines.habitat(actor.profile.kind), occupied)


func _follow_corner(actor: EnemyState, target: Vector2i, routine := false) -> Vector2i:
	var start := actor.cell
	# Only a small local search to round a corner behind the group, not a
	# floor-long route. An occupied leader tile is an anchor, never a step.
	var queue: Array[Vector2i] = [start]
	var visited := {start: 0}
	var first := {start: start}
	var result := start
	var best_distance := (target - start).length_squared()
	var cursor_index := 0
	while cursor_index < queue.size():
		var cell := queue[cursor_index]
		cursor_index += 1
		if visited[cell] >= 3:
			continue
		for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var next := cell + d
			if visited.has(next) or not (_routine_step(actor, cell, next) if routine else world.map.can_step(cell, next, occupied)):
				continue
			visited[next] = int(visited[cell]) + 1
			first[next] = next if cell == start else first[cell]
			queue.append(next)
			var score := (target - next).length_squared()
			if score < best_distance:
				result = first[next]
				best_distance = score
	return result


# Large bodies must route whole footprints, not reuse the one-cell flood.
func _large_trail_step(actor: EnemyState) -> Vector2i:
	var extent := actor.field_footprint()
	var target := actor.patrol_target
	if actor.trail_searching or Rect2i(actor.cell, Vector2i.ONE * extent).has_point(target):
		return FieldAggro.search_step(world.map, actor, occupied)
	var blockers := occupied.duplicate()
	# The hidden player's current location can block the immediate step,
	# but must never redirect the route from afar.
	blockers.erase(world.player.cell)
	for here in actor.occupied_cells():
		blockers.erase(here)
	var queue: Array[Vector2i] = [actor.cell]
	var first := {actor.cell: actor.cell}
	var depth := {actor.cell: 0}
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		if depth[here] >= PURSUIT_HORIZON:
			continue
		for d in DungeonMap.MOVE_DIRECTIONS:
			var next := here + d
			var obstacles := occupied if here == actor.cell else blockers
			if first.has(next) or not EnemyFieldGeometry.can_step(world.map, here, next, extent, obstacles):
				continue
			first[next] = next if here == actor.cell else first[here]
			if Rect2i(next, Vector2i.ONE * extent).has_point(target):
				return first[next]
			depth[next] = depth[here] + 1
			queue.append(next)
	return FieldAggro.search_step(world.map, actor, occupied)


func _chase(actor: EnemyState) -> Vector2i:
	var target := actor.patrol_target
	if actor.trail_searching or target == actor.cell:
		return FieldAggro.search_step(world.map, actor, occupied)
	var bash := actor.profile.kind != EnemyProfile.Kind.RAT
	if not world.map.is_floor(target) and (not bash or world.map.door_at(target) == null):
		return actor.cell
	var lookup := fields if bash else rat_fields
	if not lookup.has(target):
		lookup[target] = _pursuit_distances(target, bash)
	var distances: PackedInt32Array = lookup[target]
	var current := distances[world.map.index(actor.cell)]
	if current <= 0:
		return actor.cell
	for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
		var next := actor.cell + d
		if not world.map.contains(next) or occupied.has(next) or distances[world.map.index(next)] != current - 1:
			continue
		if world.map.can_step(actor.cell, next, occupied):
			return next
		var door := world.map.door_at(next)
		if bash and door != null and not door.passable() and DungeonMap.DIRECTIONS.has(d):
			door.state = DungeonDoor.State.BROKEN
			door.foe_break_direction = d
			world.reveal_from_player(world.sight_radius)
			# Breaking costs this step, and restores the route for a later
			# step or other actors rather than crossing without paying.
			fields.clear()
			rat_fields.clear()
			return actor.cell
	return _follow_corner(actor, target)


func _pursuit_distances(origin: Vector2i, bash := true) -> PackedInt32Array:
	var sector := world.map
	var result := PackedInt32Array()
	result.resize(sector.tiles.size())
	result.fill(-1)
	var queue: Array[Vector2i] = [origin]
	result[sector.index(origin)] = 0
	var head := 0
	while head < queue.size():
		var here := queue[head]
		head += 1
		var distance := result[sector.index(here)]
		if distance >= PURSUIT_HORIZON:
			continue
		for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var next := here + d
			if not sector.contains(next) or sector.portals.has(next) or next == sector.mentor_cell 					or result[sector.index(next)] >= 0:
				continue
			if DungeonMap.DIRECTIONS.has(d):
				if not sector.is_floor(next) and (not bash or sector.door_at(next) == null):
					continue
			elif not sector.is_floor(here) or not sector.can_step(here, next):
				continue
			result[sector.index(next)] = distance + 1
			queue.append(next)
	return result


func _replenish() -> void:
	var sector := world.map
	var budget := MAX_LIVING - world.enemy_occupancy().size()
	if not sector.patrols_initialized:
		sector.patrols_initialized = true
		var ground := sector.tiles.count(1)
		var groups := clampi(ceili(float(ground) / 230.0), 2, 5)
		for batch in range(groups):
			if budget <= 0:
				break
			budget -= _spawn_batch(budget, batch + 1, batch == 0)
	elif sector.patrol_turns % SPAWN_PERIOD == 0 and budget > 0:
		_spawn_batch(budget, 0)
	# Defeated roaming creatures have no corpse UI. Keep old records from
	# accumulating forever during an exceptionally long expedition.
	while world.enemies.size() > MAX_RECORDS:
		var dead := world.enemies.find_custom(func(actor: EnemyState) -> bool: return actor.hp <= 0 and not _locked(actor))
		if dead < 0:
			break
		world.enemies.remove_at(dead)


func _spawn_batch(budget: int, stream: int, ensure_group := false, forced_kind := -1) -> int:
	var sector := world.map
	var rng := RandomNumberGenerator.new()
	rng.seed = world.seed_value ^ (sector.patrol_turns * 713) ^ (stream * 18269) ^ hash(world.coordinates)
	# Roll composition on its own stream; do not make a changed roster also
	# reshuffle every deterministic route and doorway encounter.
	var flavors := RandomNumberGenerator.new()
	flavors.seed = rng.seed ^ 0x7f21ad6551
	var kind := forced_kind
	if kind < 0:
		kind = EnemyProfile.Kind.SHIELD
		var flavor := flavors.randf()
		if not ensure_group and flavor < 0.22 and budget >= 5:
			kind = EnemyProfile.Kind.RAT
		elif not ensure_group and flavor < 0.28 and not world.enemies.any(func(enemy: EnemyState) -> bool:
				return enemy.hp > 0 and enemy.profile.kind == EnemyProfile.Kind.DROWNED):
			kind = EnemyProfile.Kind.DROWNED
	var roll := rng.randf()
	var wanted := 1
	if kind == EnemyProfile.Kind.RAT:
		wanted = flavors.randi_range(5, 11)
	elif kind != EnemyProfile.Kind.DROWNED:
		if roll < 0.035:
			wanted = rng.randi_range(10, MAX_GROUP)
		elif roll < 0.17:
			wanted = rng.randi_range(4, 9)
		elif roll < 0.72 or ensure_group:
			wanted = rng.randi_range(2, 3)
	wanted = mini(wanted, budget)
	if wanted <= 0:
		return 0
	var taken := world.traversal_occupancy()
	var spots: Array[Vector2i] = []
	var district_sites: Array[Vector2i] = []
	if not sector.district_type.is_empty():
		for tile: Vector2i in sector.district_at:
			if _safe_spawn(tile, taken, kind):
				district_sites.append(tile)
		if district_sites.is_empty():
			return 0
	for n in range(120):
		var anchor := Vector2i.ZERO
		if sector.district_type.is_empty():
			anchor = Vector2i(rng.randi_range(1, maxi(1, sector.size.x - 2)), rng.randi_range(1, maxi(1, sector.size.y - 2)))
		else:
			if district_sites.is_empty():
				break
			var index := rng.randi() % district_sites.size()
			anchor = district_sites[index]
			district_sites[index] = district_sites[-1]
			district_sites.pop_back()
		if not _safe_spawn(anchor, taken, kind):
			continue
		if kind == EnemyProfile.Kind.DROWNED:
			if _drowned_site(anchor, taken):
				spots.append(anchor)
				break
			continue
		spots = _spawn_group_cells(anchor, wanted, taken, kind)
		if spots.size() == wanted:
			break
		spots.clear()
	if spots.is_empty():
		return 0
	# Reusing an anchor at a later time must not merge two patrols.
	var group_id := (sector.patrol_turns * 8 + stream + 1) if wanted > 1 else 0
	var role := flavors.randf()
	for i in range(spots.size()):
		var elite := world.floor_number >= 2 and wanted >= 4 and i == 0 and rng.randf() < 0.38
		var profile := world.elite_profile if elite else world.regular_profile
		if kind == EnemyProfile.Kind.RAT or kind == EnemyProfile.Kind.DROWNED:
			profile = OutpostRoster.typed_profile(kind)
			elite = false
		elif kind == EnemyProfile.Kind.JESTER or kind == EnemyProfile.Kind.PRIEST:
			# Test/showcase composition can force a specialist into the last rank.
			if i == spots.size() - 1:
				profile = OutpostRoster.typed_profile(kind)
				elite = false
		elif i == spots.size() - 1 and spots.size() >= 2:
			if role < 0.13:
				profile = OutpostRoster.JESTER
			elif role < 0.165:
				profile = OutpostRoster.PRIEST
		var actor := EnemyState.new(profile, spots[i], world.floor_number, elite, world.balance)
		actor.apply_birth_variation(hash([world.seed_value, world.coordinates, sector.patrol_turns, stream, i, spots[i]]),
			profile.kind == EnemyProfile.Kind.SHIELD)
		actor.patrol_id = group_id
		actor.patrol_leader = group_id > 0 and i == 0
		actor.patrol_heading = DungeonMap.DIRECTIONS[rng.randi_range(0, DungeonMap.DIRECTIONS.size() - 1)]
		world.enemies.append(actor)
	return spots.size()


func _drowned_site(anchor: Vector2i, taken: Dictionary) -> bool:
	for tile in EnemyFieldGeometry.cells(anchor, 2):
		if not _safe_spawn(tile, taken, EnemyProfile.Kind.DROWNED):
			return false
	# Spawn only in halls or a corridor wide enough to start an actual run.
	for direction in DungeonMap.MOVE_DIRECTIONS:
		var spot := anchor
		var clear := 0
		for _step_index in range(4):
			if not DistrictRoutines.step_allowed(world.map, spot, spot + direction, 2,
					DistrictRoutines.DROWNED, taken):
				break
			spot += direction
			clear += 1
		if clear >= 4:
			return true
	return false


func _safe_spawn(cell: Vector2i, taken: Dictionary, kind := EnemyProfile.Kind.SHIELD) -> bool:
	var sector := world.map
	if not DistrictRoutines.footprint_allowed(sector, cell, 1, DistrictRoutines.habitat(kind)):
		return false
	if not sector.is_floor(cell) or taken.has(cell) or world.visible_cells().has(cell) 			or sector.doors.has(cell) or cell == sector.exit:
		return false
	if sector.mentor_home_floor.has(cell):
		return false
	var minimum := SPAWN_CLEARANCE * SPAWN_CLEARANCE
	if (cell - world.player.cell).length_squared() < minimum or (cell - sector.start).length_squared() < minimum:
		return false
	for gate: Vector2i in sector.portals:
		if (gate - cell).length_squared() <= 4:
			return false
	return true


func _spawn_group_cells(anchor: Vector2i, count: int, taken: Dictionary, kind := EnemyProfile.Kind.SHIELD) -> Array[Vector2i]:
	var result: Array[Vector2i] = [anchor]
	var seen := {anchor: true}
	var head := 0
	var reach := 4 if count > 8 else 3
	while head < result.size() and result.size() < count:
		var cell := result[head]
		head += 1
		for d: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var next := cell + d
			var offset := (anchor - next).abs()
			if seen.has(next) or maxi(offset.x, offset.y) > reach or not _safe_spawn(next, taken, kind) 					or not DistrictRoutines.step_allowed(world.map, cell, next, 1, DistrictRoutines.habitat(kind), {}):
				continue
			seen[next] = true
			result.append(next)
			if result.size() == count:
				break
	return result
