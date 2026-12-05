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
var resolved := false
var joined := false
var last_world_turn := -1
var side_relations: Array[int] = [Relation.ALLIED, Relation.HOSTILE]
var side_names: Array[String] = ["Сторона Жульбэна", "Щитоносцы"]

func _init(friends: Array[BattleAlly], foes: Array[EnemyState]) -> void:
	allies = friends.duplicate()
	opponents = foes.duplicate()
	var reserves := 0
	for ally in allies:
		reserves += ally.stamina
	for foe in opponents:
		if foe.field_battle_stamina < 0:
			foe.field_battle_stamina = foe.field_stamina_max()
		reserves += foe.field_battle_stamina
	duration_turns = clampi(roundi(15.0 * sqrt(float(reserves) / 30.0)), 5, MAX_TURNS)

func living_friends() -> Array[BattleAlly]:
	return allies.filter(func(actor: BattleAlly) -> bool: return actor.hp > 0)

func living_foes() -> Array[EnemyState]:
	return opponents.filter(func(actor: EnemyState) -> bool: return actor.hp > 0)

func is_active() -> bool:
	return not resolved and not joined and elapsed_turns < duration_turns and not living_friends().is_empty() and not living_foes().is_empty()

func locks(enemy: EnemyState) -> bool:
	return is_active() and opponents.has(enemy)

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
		friend_power += _power(ally.damage, ally.armor, ally.hp, ally.max_hp, ally.stamina, ally.stamina_max)
		friend_hp += ally.max_hp
	for foe in foes:
		foe_power += _power(foe.damage, 1, foe.hp, foe.max_hp, foe.field_battle_stamina, foe.field_stamina_max())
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
			foe.patrol_memory = 0
			foe.patrol_target = Vector2i(-1, -1)

func _loss(max_hp_sum: int, relative_power: float) -> int:
	# Round variation is deterministic on save/load. Clamp extreme parties
	# so even a hopeless fight allows a nearby player a chance to respond.
	var variation := [0.86, 1.03, 1.17, 0.99][elapsed_turns % 4] as float
	var factor := clampf(sqrt(relative_power), 0.55, 1.90)
	return maxi(1, roundi(float(max_hp_sum) / float(duration_turns) * variation * factor))

func _power(damage: int, armor: int, hp: int, maximum: int, stamina: int, stamina_max: int) -> float:
	var energy := float(stamina) / float(maxi(1, stamina_max))
	var health := float(hp) / float(maxi(1, maximum))
	return (damage + armor * 0.65) * lerpf(0.55, 1.0, energy) * lerpf(0.65, 1.0, health)

func _friend_target(friends: Array[BattleAlly], foes: Array[EnemyState], turn: int) -> BattleAlly:
	return _engaged_friend(friends, foes[posmod(turn - 1, foes.size())])

func _foe_target(friends: Array[BattleAlly], foes: Array[EnemyState], turn: int) -> EnemyState:
	var reference := friends[posmod(turn - 1, friends.size())]
	var nearest := _engaged_foe(foes, reference)
	var contact := foes.filter(func(foe: EnemyState) -> bool: return foe.cell.distance_squared_to(reference.cell) <= 2)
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
		friend_data.append({"title": actor.title, "cell": actor.cell, "hp": actor.hp, "max_hp": actor.max_hp,
			"speed": actor.speed, "damage": actor.damage, "armor": actor.armor, "stamina": actor.stamina, "stamina_max": actor.stamina_max,
			"calc": actor.calc, "calc_max": actor.calc_max})
	return {"foes": roster, "allies": friend_data, "elapsed": elapsed_turns, "duration": duration_turns,
		"resolved": resolved or joined, "last_world_turn": last_world_turn,
		"relations": side_relations, "names": side_names}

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
	for entry in data["allies"]:
		if not entry is Dictionary or not entry.get("title") is String or not entry.get("cell") is Vector2i or not map.is_floor(entry["cell"]):
			return null
		for field in ["hp", "max_hp", "speed", "damage", "armor", "stamina", "stamina_max"]:
			if not entry.get(field) is int:
				return null
		var actor := BattleAlly.new(entry["title"], entry["cell"], entry["hp"], entry["max_hp"], entry["speed"])
		actor.damage = clampi(entry["damage"], 1, 1000)
		actor.armor = clampi(entry["armor"], 0, 1000)
		actor.stamina_max = clampi(entry["stamina_max"], 1, 100)
		actor.stamina = clampi(entry["stamina"], 0, actor.stamina_max)
		var calc_max: Variant = entry.get("calc_max")
		if calc_max is int:
			actor.calc_max = clampi(calc_max, 0, 30)
		var calc: Variant = entry.get("calc")
		actor.calc = clampi(calc, 0, actor.calc_max) if calc is int else actor.calc_max
		friends.append(actor)
	var battle := NpcBattle.new(friends, foes)
	battle.duration_turns = clampi(data["duration"], 5, MAX_TURNS)
	battle.elapsed_turns = clampi(data["elapsed"], 0, battle.duration_turns)
	battle.resolved = data["resolved"]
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
