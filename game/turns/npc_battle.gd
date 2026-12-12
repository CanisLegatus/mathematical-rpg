class_name NpcBattle
extends RefCounted
## Active-sector clash. Rosters contain the actual enemy records and friendly
## snapshots; attacks are planned from both living sides before applying losses.

enum Relation { ALLIED, NEUTRAL, HOSTILE }
const MAX_SIZE := 15
const MAX_TURNS := 30

var allies: Array[BattleAlly]
var opponents: Array[EnemyState]
var last_exchange: Array[Dictionary] = []
var elapsed_turns := 0
var duration_turns: int
var approaches: Array[Dictionary] = []
var field_allies: Dictionary[BattleAlly, EnemyState] = {}
var _gathered := false
var help_request_seen := false
var resolved := false
var joined := false
var last_world_turn := -1
var side_relations: Array[int] = [Relation.ALLIED, Relation.HOSTILE]
var side_names: Array[String] = ["Сторона Жульбэна", "Щитоносцы"]

func _init(friends: Array[BattleAlly], foes: Array[EnemyState]) -> void:
	allies = friends.duplicate()
	opponents = foes.duplicate()
	if not opponents.is_empty():
		if opponents[0].profile.kind == EnemyProfile.Kind.RAT:
			side_names[1] = "Сажные крысы"
		elif opponents.size() == 1 and opponents[0].profile.kind == EnemyProfile.Kind.DROWNED:
			side_names[1] = "Утонувший караульный"
		elif opponents.any(func(actor: EnemyState) -> bool: return actor.profile.kind != EnemyProfile.Kind.SHIELD):
			side_names[1] = "Нежить заставы"
	_recalculate_duration()


func _recalculate_duration() -> void:
	var reserves := 0
	for ally in allies:
		reserves += ally.stamina
	for foe in opponents:
		if foe.field_battle_stamina < 0:
			foe.field_battle_stamina = foe.field_stamina_max()
		reserves += foe.field_battle_stamina
	duration_turns = clampi(roundi(15.0 * sqrt(float(reserves) / 30.0)), 5, MAX_TURNS)

func gather_reinforcements(world: WorldState, friendly_candidates: Array[BattleAlly] = [],
		friendly_patrol_ids: Dictionary = {}, eligible_hostiles: Variant = null) -> void:
	if _gathered or elapsed_turns > 0 or not is_active():
		return
	_gathered = true
	var allied_anchor := allies[0].cell
	var foe_anchor := opponents[0].cell
	var occupied := world.traversal_occupancy()
	occupied[world.player.cell] = true
	occupied[world.map.exit] = true
	for gate: Vector2i in world.map.portals:
		occupied[gate] = true
	for ally in allies:
		occupied[ally.cell] = true
	for ally in friendly_candidates:
		if ally != null and ally.hp > 0:
			occupied[ally.cell] = true

	var hostile_ids := {}
	for foe in opponents:
		if foe.patrol_id > 0:
			hostile_ids[foe.patrol_id] = true
	var allied_ids := {}
	for ally in allies:
		var id := int(friendly_patrol_ids.get(ally, 0))
		if id > 0:
			allied_ids[id] = true

	# Recruitment follows each side's faction, not the animation/profile.
	var factions := {}
	for member in opponents:
		factions[member.profile.field_faction] = true
	var pool: Array = world.enemies if eligible_hostiles == null else eligible_hostiles
	var hostile_candidates: Array[Dictionary] = []
	var seen_foes := {}
	for item in pool:
		var foe := item as EnemyState
		if foe == null or seen_foes.has(foe) or foe.hp <= 0 or opponents.has(foe) or not world.enemies.has(foe):
			continue
		seen_foes[foe] = true
		if not world.map.is_floor(foe.cell) or not factions.has(foe.profile.field_faction):
			continue
		# A chase is not a committed fight. Once a clash begins, nearby
		# patrolmates peel off the pursuit and join its roster this turn.
		if foe.behavior == EnemyState.Behavior.FIGHT or (world.map.npc_battle != null and world.map.npc_battle.locks(foe)):
			continue
		_add_candidate(hostile_candidates, foe, allied_anchor, hostile_ids.has(foe.patrol_id), world.map)
	var ally_candidates: Array[Dictionary] = []
	var seen_allies: Dictionary = {}
	for ally in friendly_candidates:
		if ally == null or ally.hp <= 0 or allies.has(ally) or seen_allies.has(ally) or not world.map.is_floor(ally.cell):
			continue
		seen_allies[ally] = true
		_add_candidate(ally_candidates, ally, foe_anchor,
			allied_ids.has(int(friendly_patrol_ids.get(ally, 0))), world.map)

	hostile_candidates.sort_custom(_nearest_candidate)
	ally_candidates.sort_custom(_nearest_candidate)
	var hostile_formation := {}
	var allied_formation := {}
	for foe in opponents:
		_mark_formation(hostile_formation, foe)
	for candidate in hostile_candidates:
		_mark_formation(hostile_formation, candidate["actor"])
	for ally in allies:
		allied_formation[ally.cell] = true
	for candidate in ally_candidates:
		allied_formation[candidate["actor"].cell] = true
	# Plan with one shared reservation set even when both sides call at once.
	for i in range(maxi(hostile_candidates.size(), ally_candidates.size())):
		if i < hostile_candidates.size() and opponents.size() < MAX_SIZE:
			var candidate := hostile_candidates[i]
			if _reserve_reinforcement(world, candidate, allied_anchor, occupied, hostile_formation, 1):
				opponents.append(candidate["actor"])
		if i < ally_candidates.size() and allies.size() < MAX_SIZE:
			var candidate := ally_candidates[i]
			if _reserve_reinforcement(world, candidate, foe_anchor, occupied, allied_formation, 0):
				allies.append(candidate["actor"])

	# Commit only after every route shares the same occupied starts and
	# exclusively reserved endpoints. The renderer replays authoritative legs.
	for approach in approaches:
		var actor: Variant = approach["actor"]
		var route: Array[Vector2i] = approach["route"]
		actor.cell = route[-1]
		if actor is EnemyState:
			var foe := actor as EnemyState
			foe.field_step_path = []
			foe.field_step_origin = foe.cell
	_recalculate_duration()


static func _add_candidate(output: Array[Dictionary], actor: Variant, focus: Vector2i, same_patrol: bool, map: DungeonMap) -> void:
	var reach := FieldEncounter.PATROL_APPROACH_LIMIT if same_patrol else FieldEncounter.APPROACH_LIMIT
	var delta: Vector2i = (actor.cell - focus).abs()
	if maxi(delta.x, delta.y) > reach:
		return
	output.append({"actor": actor, "same": same_patrol, "reach": reach, "distance": delta.length_squared(),
		"tile": map.index(actor.cell)})


static func _nearest_candidate(a: Dictionary, b: Dictionary) -> bool:
	if a["same"] != b["same"]:
		return a["same"]
	if a["distance"] != b["distance"]:
		return a["distance"] < b["distance"]
	return a["tile"] < b["tile"]


static func _mark_formation(formation: Dictionary, actor: EnemyState) -> void:
	for tile in actor.occupied_cells():
		formation[tile] = true


func _reserve_reinforcement(world: WorldState, candidate: Dictionary, focus: Vector2i, occupied: Dictionary, formation: Dictionary, side: int) -> bool:
	var actor: Variant = candidate["actor"]
	var extent := (actor as EnemyState).field_footprint() if actor is EnemyState else 1
	var route_info := FieldEncounter.reserve_route(world, actor.cell, focus, occupied, candidate["reach"], extent, formation)
	if not route_info["joined"]:
		return false
	var route: Array[Vector2i] = route_info["path"]
	if not route.is_empty():
		for tile in EnemyFieldGeometry.cells(route[-1], extent):
			occupied[tile] = true
			formation[tile] = true
		approaches.append({"actor": actor, "origin": actor.cell, "route": route, "side": side})
	return true



func living_friends() -> Array[BattleAlly]:
	return allies.filter(func(actor: BattleAlly) -> bool: return actor.hp > 0)

func living_foes() -> Array[EnemyState]:
	return opponents.filter(func(actor: EnemyState) -> bool: return actor.hp > 0)

func is_active() -> bool:
	return not resolved and not joined and elapsed_turns < duration_turns and not living_friends().is_empty() and not living_foes().is_empty()

func locks(enemy: EnemyState) -> bool:
	return is_active() and (opponents.has(enemy) or field_allies.values().has(enemy))


func sync_field_allies() -> void:
	for ally: BattleAlly in field_allies:
		var actor: EnemyState = field_allies[ally]
		actor.cell = ally.cell
		actor.hp = ally.hp
		actor.field_battle_stamina = ally.stamina
		if actor.hp <= 0:
			actor.behavior = EnemyState.Behavior.DEAD

func locks_mentor(mentor: Vector2i) -> bool:
	return is_active() and allies.any(func(actor: BattleAlly) -> bool: return actor.hp > 0 and actor.cell == mentor)

func joinable_sides() -> Array[int]:
	var result: Array[int] = []
	if is_active():
		for side in range(side_relations.size()):
			if side_relations[side] in [Relation.ALLIED, Relation.NEUTRAL]:
				result.append(side)
	return result

func side_label(side: int) -> String:
	return side_names[side] if side >= 0 and side < side_names.size() else ""

func advance() -> void:
	if not is_active():
		return
	elapsed_turns += 1
	var friends := living_friends()
	var foes := living_foes()
	var friend_power := 0.0
	var foe_power := 0.0
	var friend_hp := 0
	var foe_hp := 0
	for ally in friends:
		friend_power += _power(ally.strength * ally.agility, ally.armor, ally.hp, ally.max_hp, ally.stamina, ally.stamina_max)
		friend_hp += ally.max_hp
	for foe in foes:
		foe_power += _power(foe.strength * foe.agility, foe.armor, foe.hp, foe.max_hp, foe.field_battle_stamina, foe.field_stamina_max())
		foe_hp += foe.max_hp

	# One exchange for each side, calculated at the same moment. Defence,
	# greater numbers and reserves have an effect, but do not erase a turn.
	var ratio := maxf(0.01, friend_power) / maxf(0.01, foe_power)
	var ally_target := _friend_target(friends, foes, elapsed_turns)
	var foe_target := _foe_target(friends, foes, elapsed_turns)
	var fw := _engaged_friend(friends, foe_target)
	var ew := _engaged_foe(foes, ally_target)
	var friend_loss := mini(ally_target.hp, _loss(friend_hp, 1.0 / ratio))
	var magic := elapsed_turns % 3 == 0 and fw.calc >= ProfessorDuel.FORCE_COST
	if magic:
		fw.calc -= ProfessorDuel.FORCE_COST
	var foe_loss := mini(foe_target.hp, _loss(foe_hp, ratio) + int(magic))
	ally_target.hp -= friend_loss
	foe_target.hp -= foe_loss
	for ally in friends:
		ally.stamina = maxi(0, ally.stamina - 1)
	for foe in foes:
		foe.field_battle_stamina = maxi(0, foe.field_battle_stamina - 1)
	if foe_target.hp == 0:
		foe_target.behavior = EnemyState.Behavior.DEAD
	last_exchange = [
		_event(fw, foe_target, foe_loss, magic),
		_event(ew, ally_target, friend_loss, false),
	]
	if elapsed_turns >= duration_turns or living_friends().is_empty() or living_foes().is_empty():
		release()

func release() -> void:
	resolved = true
	for foe in opponents:
		if foe.hp > 0:
			foe.behavior = EnemyState.Behavior.IDLE
			FieldAggro.forget(foe)

func _loss(max_hp_sum: int, relative_power: float) -> int:
	# Round variation is deterministic on save/load. Clamp extreme parties
	# so even a hopeless fight allows a nearby player a chance to respond.
	var variation := [0.86, 1.03, 1.17, 0.99][elapsed_turns % 4] as float
	var factor := clampf(sqrt(relative_power), 0.55, 1.90)
	return maxi(1, roundi(float(max_hp_sum) / float(duration_turns) * variation * factor))

func _power(damage: float, armor: int, hp: int, maximum: int, stamina: int, stamina_max: int) -> float:
	var energy := float(stamina) / float(maxi(1, stamina_max))
	var health := float(hp) / float(maxi(1, maximum))
	return (damage + armor * 0.65) * lerpf(0.55, 1.0, energy) * lerpf(0.65, 1.0, health)

func _friend_target(friends: Array[BattleAlly], foes: Array[EnemyState], turn: int) -> BattleAlly:
	return _engaged_friend(friends, foes[posmod(turn - 1, foes.size())])

func _foe_target(friends: Array[BattleAlly], foes: Array[EnemyState], turn: int) -> EnemyState:
	var reference := friends[posmod(turn - 1, friends.size())]
	var nearest := _engaged_foe(foes, reference)
	var contact := foes.filter(func(foe: EnemyState) -> bool:
		return EnemyFieldGeometry.nearest_tile(foe, reference.cell).distance_squared_to(reference.cell) <= 2)
	return nearest if contact.is_empty() else contact[posmod(turn - 1, contact.size())]

func _engaged_friend(friends: Array[BattleAlly], foe: EnemyState) -> BattleAlly:
	var best := friends[0]
	for actor in friends:
		if actor.cell.distance_squared_to(foe.cell) < best.cell.distance_squared_to(foe.cell):
			best = actor
	return best

func _engaged_foe(foes: Array[EnemyState], ally: BattleAlly) -> EnemyState:
	var best := foes[0]
	for actor in foes:
		if actor.cell.distance_squared_to(ally.cell) < best.cell.distance_squared_to(ally.cell):
			best = actor
	return best

func _event(source: Variant, target: Variant, damage: int, magic: bool) -> Dictionary:
	return {
		"source": source, "target": target, "from": source.cell, "to": target.cell,
		"source_cell": source.cell, "target_cell": target.cell, "damage": damage, "magic": magic,
		"kind": "withdraw" if target.hp <= 0 else "hit", "step": elapsed_turns,
	}

func encode(enemies: Array[EnemyState]) -> Dictionary:
	var roster: Array[int] = []
	for foe in opponents:
		var id := enemies.find(foe)
		if id < 0:
			return {}
		roster.append(id)
	var friend_data: Array[Dictionary] = []
	for actor in allies:
		var snapshot := actor.encode_traits()
		snapshot.merge({"title": actor.title, "cell": actor.cell, "hp": actor.hp,
			"stamina": actor.stamina, "calc": actor.calc})
		if field_allies.has(actor):
			var source_index := enemies.find(field_allies[actor])
			if source_index < 0:
				return {}
			snapshot["field_actor"] = source_index
		friend_data.append(snapshot)
	return {"foes": roster, "allies": friend_data, "elapsed": elapsed_turns, "duration": duration_turns,
		"resolved": resolved or joined, "last_world_turn": last_world_turn,
		"relations": side_relations, "names": side_names, "help_request_seen": help_request_seen}

static func decode(data: Variant, enemies: Array[EnemyState], map: DungeonMap) -> NpcBattle:
	if not data is Dictionary or not data.get("foes") is Array or not data.get("allies") is Array:
		return null
	if data["foes"].is_empty() or data["foes"].size() > MAX_SIZE or data["allies"].is_empty() or data["allies"].size() > MAX_SIZE:
		return null
	if not data.get("elapsed") is int or not data.get("duration") is int or not data.get("resolved") is bool:
		return null
	var foes: Array[EnemyState] = []
	for id in data["foes"]:
		if not id is int or id < 0 or id >= enemies.size() or foes.has(enemies[id]):
			return null
		foes.append(enemies[id])
	var friends: Array[BattleAlly] = []
	var field_sources: Dictionary[BattleAlly, EnemyState] = {}
	for entry in data["allies"]:
		if not entry is Dictionary or not entry.get("title") is String or not entry.get("cell") is Vector2i or not map.is_floor(entry["cell"]):
			return null
		for field in ["hp", "max_hp", "speed", "damage", "armor", "stamina", "stamina_max"]:
			if not entry.get(field) is int:
				return null
		var actor := BattleAlly.new(entry["title"], entry["cell"], entry["hp"], entry["max_hp"], entry["speed"])
		if entry.has("field_actor"):
			var id: Variant = entry["field_actor"]
			if not id is int or id < 0 or id >= enemies.size() or foes.has(enemies[id]) \
					or field_sources.values().has(enemies[id]) or enemies[id].cell != entry["cell"] \
					or enemies[id].outpost_role not in ["guard", "captain"]:
				return null
			actor = OutpostCombat.as_ally(enemies[id])
			actor.hp = clampi(entry["hp"], 0, actor.max_hp)
			field_sources[actor] = enemies[id]
		actor.restore_traits(entry)
		actor.stamina = clampi(entry["stamina"], 0, actor.stamina_max)
		var calc: Variant = entry.get("calc")
		actor.calc = clampi(calc, 0, actor.calc_max) if calc is int else actor.calc_max
		friends.append(actor)
	var battle := NpcBattle.new(friends, foes)
	battle.field_allies = field_sources
	battle.duration_turns = clampi(data["duration"], 5, MAX_TURNS)
	battle.elapsed_turns = clampi(data["elapsed"], 0, battle.duration_turns)
	battle.resolved = data["resolved"]
	battle.help_request_seen = data.get("help_request_seen", false) == true
	battle._gathered = true
	var timestamp: Variant = data.get("last_world_turn", -1)
	battle.last_world_turn = maxi(-1, timestamp) if timestamp is int else -1
	var relations: Variant = data.get("relations")
	if relations is Array and relations.size() == 2 and relations.all(func(value: Variant) -> bool:
		return value is int and value in [Relation.ALLIED, Relation.NEUTRAL, Relation.HOSTILE]):
		battle.side_relations.assign(relations)
	var names: Variant = data.get("names")
	if names is Array and names.size() == 2 and names.all(func(value: Variant) -> bool: return value is String):
		battle.side_names.assign(names)
	return battle
