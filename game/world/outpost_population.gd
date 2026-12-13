class_name OutpostPopulation
extends RefCounted
## Once per expedition; the old outpost is a shared map, not an NPC dispenser.
## Military, street and shop roles share ordinary actor occupancy and saves.

const SHOP_CHANCE := 0.26
# Matching room props give the shops a distinct pair of displays.
const SHOPS := {
	"merchant_magic": [12, 13],
	"merchant_knowledge": [10, 0],
	"merchant_weapons": [1, 6],
	"merchant_haberdashery": [11, 2],
}
const LOCALS := ["resident_keys", "resident_courier", "resident_baker", "resident_mason"]
const WATCH := ["captain", "guard"]


static func install(world: WorldState) -> void:
	var map := world.map
	if (world.coordinates != WorldAtlas.ORIGIN and map.district_type.is_empty()) or map.biome != RoomCatalog.Biome.STARTER \
			or map.outpost_populated or RoomDungeon.topology(map).is_empty():
		return
	map.outpost_populated = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.seed_value, &"outpost_streets"]) if map.district_type.is_empty() \
		else hash([world.seed_value, world.coordinates, &"outpost_streets"])
	var reserved := world.traversal_occupancy()
	reserved[world.player.cell] = true
	for gate in map.portals:
		reserved[gate] = true
		for delta in DungeonMap.DIRECTIONS:
			reserved[gate + delta] = true
	var sites: Array[Vector2i] = []
	var near: Array[Vector2i] = []
	var markets: Array[Vector2i] = []
	var wardens: Array[Vector2i] = []
	var distances := map.distances(map.start)
	for tile in map.room_index_at:
		if reserved.has(tile) or map.medkits.has(tile) or tile.distance_squared_to(map.start) < 16 \
				or not _open(map, tile):
			continue
		var district: String = map.district_at.get(tile, "")
		if not map.district_type.is_empty():
			if district == "military":
				wardens.append(tile)
			if district == "market":
				markets.append(tile)
			if district not in ["homes", "market", "library", "convoy"]:
				continue
		sites.append(tile)
		var walk := distances[map.index(tile)]
		if walk >= 4 and walk <= 20:
			near.append(tile)
	# A single patrol of two or three. Keep it together and in walking distance
	# when the start room is large enough; never create a one-man patrol.
	var places := near if not near.is_empty() else sites
	if not map.district_type.is_empty():
		places = wardens
	var offset := rng.randi() % maxi(1, places.size())
	for i in places.size():
		var origin := places[(offset + i) % places.size()]
		var escorts: Array[Vector2i] = []
		for delta in DungeonMap.MOVE_DIRECTIONS:
			var fellow := origin + delta
			if map.district_type.is_empty():
				if fellow in sites and map.can_step(origin, fellow, reserved):
					escorts.append(fellow)
			elif fellow in wardens and DistrictRoutines.step_allowed(map, origin, fellow, 1, ["military"], reserved):
				escorts.append(fellow)
		if escorts.is_empty():
			continue
		_spawn(world, origin, "captain", 1)
		sites.erase(origin)
		for j in mini(escorts.size(), rng.randi_range(1, 2)):
			_spawn(world, escorts[j], "guard", 1)
			sites.erase(escorts[j])
		break
	var residents := LOCALS.duplicate()
	var named_count := rng.randi_range(1, 3) if world.coordinates == WorldAtlas.ORIGIN else 0
	var variant := rng.randi_range(0, 3)
	for i in mini(sites.size(), named_count + rng.randi_range(2, 4)):
		var tile: Vector2i = sites.pop_at(rng.randi() % sites.size())
		if i < named_count:
			_spawn(world, tile, residents.pop_at(rng.randi() % residents.size()), i + 2)
		else:
			_spawn(world, tile, "citizen", i + 2, 1 + (variant + i) % 4)
	if rng.randf() < SHOP_CHANCE:
		if map.district_type.is_empty():
			_install_shop(world, sites, rng)
		else:
			_stock_district_shop(world, markets, rng)


static func _stock_district_shop(world: WorldState, markets: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	var map := world.map
	var occupied := world.traversal_occupancy()
	var offset := rng.randi() % maxi(1, markets.size())
	for i in markets.size():
		var tile := markets[(i + offset) % markets.size()]
		# Merchants use an actual generated room. A market square/road
		# without a suitable enclosed shop doesn't guarantee a vendor.
		var room: int = map.room_index_at.get(tile, -1)
		if room < 0 or room >= map.room_bounds.size() or occupied.has(tile):
			continue
		var bounds := map.room_bounds[room]
		if bounds.size.x < 4 or bounds.size.y < 4:
			continue
		var choices := SHOPS.keys()
		var trader := _spawn(world, tile, choices[rng.randi() % choices.size()], 10)
		trader.home_bounds = bounds
		return


static func _open(map: DungeonMap, tile: Vector2i) -> bool:
	if not map.is_floor(tile) or map.doors.has(tile) or map.mentor_home_floor.has(tile):
		return false
	var exits := 0
	for delta in DungeonMap.DIRECTIONS:
		if map.is_floor(tile + delta):
			exits += 1
	return exits >= 3


# A dedicated annex with a walkable centre aisle, two stalls at the back
# and one open doorway. No replacement of existing terrain or furnishings.
static func _install_shop(world: WorldState, sites: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	var map := world.map
	if sites.is_empty():
		return
	var offset := rng.randi() % sites.size()
	for index in sites.size():
		var tile := sites[(index + offset) % sites.size()]
		for forward in DungeonMap.DIRECTIONS:
			var door := tile + forward
			if map.is_surface(door):
				continue
			var side := Vector2i(-forward.y, forward.x)
			var centre := door + forward * 3
			var bounds := Rect2i(centre - Vector2i(2, 2), Vector2i(5, 5))
			if not _empty_annex(map, bounds.grow(1)):
				continue
			var role: String = SHOPS.keys()[rng.randi() % SHOPS.size()]
			var displays: Array = SHOPS[role]
			var parent_room := map.room_index_at[tile]
			map.carve(door)
			map.add_door(DungeonDoor.new(door, forward))
			for y in range(bounds.position.y, bounds.end.y):
				for x in range(bounds.position.x, bounds.end.x):
					map.carve(Vector2i(x, y))
			for i in 2:
				var corner := centre + forward * 2 + side * (4 * i - 2)
				var other := corner - forward - side * (2 * i - 1)
				map.add_object(FieldObject.new(map.biome, parent_room, displays[i],
					Rect2i(corner.min(other), Vector2i(2, 2))))
			var trader := _spawn(world, centre, role, 10)
			trader.home_bounds = bounds
			return


static func _empty_annex(map: DungeonMap, area: Rect2i) -> bool:
	if not map.contains(area.position) or not map.contains(area.end - Vector2i.ONE):
		return false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if map.is_surface(Vector2i(x, y)):
				return false
	return true


static func _spawn(world: WorldState, tile: Vector2i, role: String, squad: int, variant := 1) -> EnemyState:
	var actor := _make(world.balance, tile, role, squad, variant)
	actor.apply_birth_variation(hash([world.seed_value, role, tile]))
	world.enemies.append(actor)
	return actor


static func _make(balance: GameBalance, tile: Vector2i, role: String, squad: int, variant: int) -> EnemyState:
	var art := "crowd_%d" % variant if role == "citizen" else ""
	var actor := EnemyState.new(OutpostCombat.profile_for(role, art), tile, 1, false, balance)
	actor.outpost_role = role
	actor.outpost_squad = squad
	actor.crowd_variant = variant
	actor.neutral = true
	return actor


static func restore(map: DungeonMap, tile: Vector2i, data: Variant, balance: GameBalance) -> EnemyState:
	if not data is Dictionary or not data.get("role") is String or not OutpostCombat.ROLES.has(data.role) \
			or not data.get("variant") is int or data.variant not in range(1, 5) \
			or not data.get("squad") is int or data.squad < 1 or data.squad > 10000 \
			or not data.get("neutral") is bool or not data.get("bounds") is Rect2i:
		return null
	var actor := _make(balance, tile, data.role, data.squad, data.variant)
	actor.home_bounds = data.bounds
	if actor.is_shopkeeper() and (not actor.home_bounds.has_point(tile) \
			or not map.contains(actor.home_bounds.position) or not map.contains(actor.home_bounds.end - Vector2i.ONE)):
		return null
	if not data.neutral:
		_turn_hostile(map, actor)
	return actor


static func can_swap(world: WorldState, actor: EnemyState) -> bool:
	if actor == null or actor.hp <= 0 or not actor.neutral:
		return false
	var map := world.map
	var from := world.player.cell
	if map.portals.has(from) or map.portals.has(actor.cell) or map.exit in [from, actor.cell] \
			or (actor.is_shopkeeper() and (not actor.home_bounds.has_point(from) \
			or (not map.district_type.is_empty() and map.district_at.get(from, "") != "market"))) \
			or (map.npc_battle != null and map.npc_battle.locks(actor)):
		return false
	var occupied := world.traversal_occupancy()
	return map.can_step(from, actor.cell, occupied, true) and map.can_step(actor.cell, from, occupied)


static func provoke(world: WorldState, actor: EnemyState) -> void:
	if actor == null or not actor.neutral or actor.outpost_squad <= 0:
		return
	for other in world.enemies:
		if other.outpost_squad == actor.outpost_squad and other.hp > 0:
			_turn_hostile(world.map, other)


static func _turn_hostile(map: DungeonMap, actor: EnemyState) -> void:
	var faction := StringName("outpost_hostile_%d" % actor.outpost_squad)
	actor.neutral = false
	actor.profile.field_faction = faction
	map.field_hostilities[faction] = [FieldAggro.EXPLORERS]
	if faction not in map.field_hostilities[FieldAggro.EXPLORERS]:
		map.field_hostilities[FieldAggro.EXPLORERS].append(faction)


const WATCH_SIGHT := WorldState.FOG_RADIUS
const FLEE_LOOKAHEAD := 6


static func is_watch(actor: EnemyState) -> bool:
	return actor.outpost_role in WATCH


static func hostile_to(world: WorldState, actor: EnemyState, foe: EnemyState) -> bool:
	var relations := world.map.field_hostilities
	return FieldAggro.hostile(relations, actor.profile.field_faction, foe.profile.field_faction)


static func advance(world: WorldState) -> Dictionary:
	var map := world.map
	if not map.outpost_populated:
		return {}
	var occupied := world.traversal_occupancy()
	occupied[world.player.cell] = true
	var candidates: Array[FieldAggro.Target] = []
	var captain: EnemyState
	var clash := map.npc_battle
	for actor in world.enemies:
		if actor.hp <= 0:
			continue
		if actor.neutral and actor.outpost_role == "captain":
			captain = actor
		elif not actor.neutral:
			candidates.append(FieldAggro.Target.new(actor.get_instance_id(), actor.cell, actor.profile.field_faction, actor))
	var contact := {}
	for actor in world.enemies:
		if not actor.neutral or actor.hp <= 0 or actor.outpost_role.is_empty() or (clash != null and clash.locks(actor)):
			continue
		var budget := actor.take_field_steps()
		if actor.outpost_pause:
			actor.outpost_pause = false
			continue
		if is_watch(actor):
			if _advance_watch(world, actor, candidates, occupied, budget, contact):
				continue
		else:
			var threats: Array[FieldAggro.Target] = []
			for candidate in candidates:
				var foe: EnemyState = candidate.body
				if (hostile_to(world, actor, foe) or hostile_to(world, foe, actor)) \
				and FieldAggro.can_see(world, actor.cell, 1, candidate, WATCH_SIGHT):
					threats.append(candidate)
			if not threats.is_empty():
				actor.field_alarm = 3
				for _step in budget:
					var escape := _escape_step(world, actor, threats, occupied)
					if escape == actor.cell:
						break
					_move_actor(actor, escape, occupied)
				continue
			if actor.field_alarm > 0:
				actor.field_alarm -= 1
				continue
		_idle(world, actor, captain, occupied, budget)
	return contact


static func _advance_watch(world: WorldState, actor: EnemyState, candidates: Array[FieldAggro.Target],
		occupied: Dictionary, budget: int, contact: Dictionary) -> bool:
	var eligible: Array[FieldAggro.Target] = []
	var clash := world.map.npc_battle
	for candidate in candidates:
		var foe: EnemyState = candidate.body
		if clash != null and (clash.locks(foe) or (world.map.npc_battle_cooldown > 0 \
				and clash.field_allies.values().has(actor) and clash.opponents.has(foe))):
			continue
		eligible.append(candidate)
	for step in range(budget + 1):
		var choice := FieldAggro.pick(world, actor.cell, actor.profile.field_faction, WATCH_SIGHT,
			eligible, occupied, actor.field_focus)
		if choice == null:
			actor.field_focus = 0
			return step > 0
		actor.field_focus = choice.target.id
		if choice.distance == 0:
			var foe: EnemyState = choice.target.body
			# Keep a direct ambush on the hero discoverable: this watchman will
			# instead be recruited into that very encounter from the map.
			var attacks_hero := FieldAggro.hostile(world.map.field_hostilities, foe.profile.field_faction, FieldAggro.EXPLORERS) \
				and EnemyFieldGeometry.contact_direction(world.map, foe.cell, foe.field_footprint(), world.player.cell, occupied) != Vector2i.ZERO
			if contact.is_empty() and not attacks_hero and (clash == null or not clash.is_active()):
				contact["guard"] = actor
				contact["foe"] = foe
			return true
		if step < budget:
			_move_actor(actor, choice.step, occupied)
	return true


static func _escape_step(world: WorldState, actor: EnemyState, threats: Array[FieldAggro.Target],
		occupied: Dictionary) -> Vector2i:
	var map := world.map
	var origin := actor.cell
	var queue: Array[Vector2i] = [origin]
	var depth: Dictionary[Vector2i, int] = {origin: 0}
	var first: Dictionary[Vector2i, Vector2i] = {origin: origin}
	var danger := {}
	for threat in threats:
		var foe: EnemyState = threat.body
		for cell in foe.occupied_cells():
			danger[cell] = true
	var closest := func(tile: Vector2i) -> int:
		var nearest := 999
		for cell: Vector2i in danger:
			var delta := (tile - cell).abs()
			nearest = mini(nearest, maxi(delta.x, delta.y))
		return nearest
	var initial := closest.call(origin) as int
	var head := 0
	var best := origin
	var best_score := -INF
	while head < queue.size():
		var tile := queue[head]
		head += 1
		var steps := depth[tile]
		var distance := closest.call(tile) as int
		# Prefer a reachable corner over standing exposed. Break horizon ties
		# with usable distance, and don't run through a creature to reach it.
		var covered := distance > 1
		for cell: Vector2i in danger:
			if world._visible_from(cell, tile):
				covered = false
				break
		var score := 100.0 - 4.0 * steps + mini(distance, 8) if covered \
				else 4.0 * mini(distance, 9) - 0.6 * steps
		if covered and map.district_at.get(tile, "") in ["homes", "military"]:
			score += 8.0
		if tile != origin and (closest.call(first[tile]) as int) < initial:
			score -= 35.0
		if score > best_score:
			best = tile
			best_score = score
		if steps >= FLEE_LOOKAHEAD:
			continue
		for delta in DungeonMap.MOVE_DIRECTIONS:
			var next := tile + delta
			if depth.has(next) or map.portals.has(next) or next == map.exit \
				or (actor.is_shopkeeper() and (not actor.home_bounds.has_point(next) \
					or (not map.district_type.is_empty() and map.district_at.get(next, "") != "market"))) \
				or (not map.district_type.is_empty() and not actor.is_shopkeeper() \
					and not DistrictRoutines.step_allowed(map, tile, next, 1, DistrictRoutines.CIVIL, occupied)) \
				or not map.can_step(tile, next, occupied):
				continue
			depth[next] = steps + 1
			first[next] = next if steps == 0 else first[tile]
			queue.append(next)
	return first[best]


static func _move_actor(actor: EnemyState, tile: Vector2i, occupied: Dictionary) -> void:
	occupied.erase(actor.cell)
	occupied[tile] = true
	actor.patrol_heading = tile - actor.cell
	actor.move_on_field(tile)


static func _idle(world: WorldState, actor: EnemyState, captain: EnemyState, occupied: Dictionary, budget: int) -> void:
	var map := world.map
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.seed_value, map.patrol_turns, actor.outpost_squad, actor.cell])
	for _step in budget:
		if rng.randf() < (0.25 if is_watch(actor) else 0.52):
			continue
		if not map.district_type.is_empty() and not actor.is_shopkeeper():
			var next := DistrictRoutines.routine_step(world, actor, occupied)
			if next != actor.cell:
				var door := map.door_at(next)
				if door != null and door.allows(DungeonDoor.Action.OPEN):
					door.state = DungeonDoor.State.OPEN
				else:
					_move_actor(actor, next, occupied)
			continue
		var best := actor.cell
		var top := -INF
		for delta in DungeonMap.DIRECTIONS:
			var dest := actor.cell + delta
			if occupied.has(dest) or not map.is_floor(dest) or map.portals.has(dest) or map.medkits.has(dest) \
				or map.doors.has(dest) or map.mentor_home_floor.has(dest) or dest == map.start:
				continue
			if actor.is_shopkeeper():
				if not actor.home_bounds.has_point(dest) or (not map.district_type.is_empty() and map.district_at.get(dest, "") != "market"):
					continue
			elif not map.room_index_at.has(dest) or not _open(map, dest):
				continue
			var score := rng.randf()
			if delta == actor.patrol_heading:
				score += 0.6
			if actor.outpost_role == "guard" and captain != null:
				score -= maxf(0, dest.distance_to(captain.cell) - 1.5)
			if score > top:
				top = score
				best = dest
		if best != actor.cell:
			_move_actor(actor, best, occupied)
