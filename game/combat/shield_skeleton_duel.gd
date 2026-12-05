class_name ShieldSkeletonDuel
extends ProfessorDuel
## Real expedition encounter using the sparring turn, action and question protocol.
## The inherited "professor" event slot names the opponent, not this archetype.

const BLOCKADE_EVERY := 3
const MAX_OPPONENTS := FieldEncounter.CAPACITY
const PLAYER_SLOT := -1
const BRACE_COST := 2

var enemy_state: EnemyState
var _ordinary_since_charge := 0
var _reassembling := false
var _exposed_round := -1
var _weapon_turns := 0
var _foe_turns := 0
var opponents: Array[EnemyState] = []
var friendly_actors: Array[BattleAlly] = []
var opening_friendly_hp: Array[int] = []
var selected_slot := 0
var _active_slot := 0
var _slots: Array[Dictionary] = []
var initiative_enabled := false
var opening_player_hp := 0
var opening_wound_hp := 0
var wound_hp := 0
var _wound_rng := RandomNumberGenerator.new()
var opening_player_stamina := 0
var _initiative: BattleInitiative
var _turn_actor_slot := PLAYER_SLOT
var _turn_index := 0


func _init(player: PlayerState, enemy: EnemyState, seed: int, school_rank: int = 1,
		question_rank: int = 2, stamina_stat: int = 1, allies: Array[EnemyState] = [],
		friendlies: Array[BattleAlly] = []) -> void:
	super(player, seed, school_rank, question_rank, stamina_stat)
	enemy_state = enemy
	wound_hp = player.wound_hp
	player_hp = clampi(player.hp, 0, player.recoverable_hp())
	_wound_rng.seed = seed ^ 0x71ac599
	# The training bonus does not carry into expedition encounters.
	# Full cast pairs preserve the ordinary reserve in the default physical encounter.
	player_calc_max = FORCE_COST * clampi(1 + floori((_intellect + _school_rank) * 0.5), 2, 9)
	player_calc = player_calc_max
	professor_hp_max = maxi(enemy.max_hp, 1)
	professor_hp = clampi(enemy.hp, 0, professor_hp_max)
	professor_calc_max = enemy.spell_reserve()
	professor_calc = professor_calc_max
	last_message = "Щитоносец перехватывает меч."
	opponents.append(enemy)
	for ally: EnemyState in allies:
		if opponents.size() < MAX_OPPONENTS and ally != null and ally.hp > 0 and not opponents.has(ally):
			opponents.append(ally)
	for foe: EnemyState in opponents:
		_slots.append({"hp": foe.hp, "guard": false, "charge": false, "ordinary": 0, "rebuild": false, "exposed_round": -1, "weapon_turns": 0, "calc": foe.spell_reserve(), "turns": 0})
	for friendly: BattleAlly in friendlies:
		if friendly != null and friendly.hp > 0 and not friendly_actors.has(friendly):
			friendly_actors.append(friendly)
	opening_friendly_hp = friendly_hp_snapshot()
	if is_group():
		match opponents.size():
			2: last_message = "Два щитоносца преграждают проход."
			3: last_message = "Три щитоносца преграждают проход."
			_: last_message = "Щитоносцы преграждают проход · %d врагов." % opponents.size()
	event_log.assign([last_message])


func begin_initiative(mode: StringName, spent_stamina := 0) -> void:
	# Legacy/test constructors still use round-based turns until the real field
	# entry point explicitly opts in. Beginning twice never grants bonus turns.
	if initiative_enabled:
		return
	initiative_enabled = true
	player_stamina = clampi(player_stamina_max - spent_stamina, 0, player_stamina_max)
	opening_player_stamina = player_stamina
	opening_player_hp = player_hp
	opening_wound_hp = wound_hp
	var speeds: Array[int] = []
	for foe in opponents:
		speeds.append(foe.speed)
	var friendly_speeds: Array[int] = []
	for friendly in friendly_actors:
		friendly_speeds.append(friendly.speed)
	_initiative = BattleInitiative.new(100 + (_agility - 1) * 7, speeds, mode, friendly_speeds)
	var notes: Array[String] = []
	_run_until_player(notes)
	_record(notes)


func upcoming_turns(limit: int = 7) -> Array[int]:
	var turns: Array[int] = []
	if not initiative_enabled or limit <= 0 or phase in [Phase.VICTORY, Phase.DEFEAT]:
		return turns
	turns.append(_turn_actor_slot)
	turns.append_array(_initiative.peek(_living_slots(), limit - 1))
	return turns


func current_turn_slot() -> int:
	return _turn_actor_slot


func _living_slots() -> Array[bool]:
	var alive: Array[bool] = [player_hp > 0]
	for slot in range(opponents.size()):
		alive.append(hp_at(slot) > 0)
	for friendly in friendly_actors:
		alive.append(friendly.hp > 0)
	return alive


func _run_until_player(notes: Array[String]) -> void:
	while not _check_finished(notes):
		var next_slot := _initiative.consume(_living_slots())
		_turn_actor_slot = next_slot
		_turn_index += 1
		if next_slot == PLAYER_SLOT:
			_load_living_target()
			phase = Phase.CHOOSE
			return
		if next_slot >= 0:
			_load_slot(next_slot)
			_perform_enemy_turn(notes)
			if phase == Phase.REACTION:
				return
		else:
			var friendly_index := BattleInitiative.friendly_index(next_slot)
			assert(friendly_index >= 0 and friendly_index < friendly_actors.size())
			_perform_friendly_turn(friendly_index, notes)
	_load_living_target()


func _load_living_target() -> void:
	if hp_at(selected_slot) <= 0:
		for slot in range(opponents.size()):
			if hp_at(slot) > 0:
				selected_slot = slot
				break
	_load_slot(selected_slot)


func is_group() -> bool:
	return opponents.size() > 1


func has_friendlies() -> bool:
	return not friendly_actors.is_empty()


static func friendly_slot(index: int) -> int:
	return BattleInitiative.friendly_slot(index)


func friendly_hp_snapshot() -> Array[int]:
	var health: Array[int] = []
	for friendly in friendly_actors:
		health.append(friendly.hp)
	return health


func hp_at(slot: int) -> int:
	if slot == _active_slot:
		return professor_hp
	return int(_slots[slot]["hp"])


func exposed_at(slot: int) -> bool:
	if slot < 0 or slot >= opponents.size() or hp_at(slot) <= 0:
		return false
	var until := _exposed_round if slot == _active_slot else int(_slots[slot]["exposed_round"])
	return until == round_number


func select_target(slot: int) -> bool:
	if not is_group() or phase != Phase.CHOOSE or slot < 0 or slot >= opponents.size() or hp_at(slot) <= 0:
		return false
	selected_slot = slot
	_load_slot(slot)
	return true


func _load_slot(slot: int) -> void:
	if slot == _active_slot:
		return
	_slots[_active_slot] = {"hp": professor_hp, "guard": professor_guarding, "charge": professor_charged,
		"ordinary": _ordinary_since_charge, "rebuild": _reassembling, "exposed_round": _exposed_round,
		"weapon_turns": _weapon_turns, "calc": professor_calc, "turns": _foe_turns}
	_active_slot = slot
	var state := _slots[slot]
	enemy_state = opponents[slot]
	professor_hp = int(state["hp"])
	professor_hp_max = enemy_state.max_hp
	professor_guarding = bool(state["guard"])
	professor_charged = bool(state["charge"])
	_ordinary_since_charge = int(state["ordinary"])
	_reassembling = bool(state["rebuild"])
	_exposed_round = int(state["exposed_round"])
	_weapon_turns = int(state["weapon_turns"])
	_foe_turns = int(state["turns"])
	professor_calc_max = enemy_state.spell_reserve()
	professor_calc = int(state["calc"])


func _event(actor: String, kind: String, extra: Dictionary = {}) -> void:
	extra = extra.duplicate()
	extra["enemy_slot"] = _active_slot
	var source := int(extra.get("source_slot", PLAYER_SLOT if actor == "player" else _active_slot))
	var target := source
	if kind in ["sword", "shield_bash", "ram", "strike", "book", "spell"]:
		target = _active_slot if actor in ["player", "ally"] else PLAYER_SLOT
	target = int(extra.get("target_slot", target))
	extra["source_slot"] = source
	extra["target_slot"] = target
	extra["target_alive"] = player_hp > 0 if target == PLAYER_SLOT else (
		hp_at(target) > 0 if target >= 0 else friendly_actors[BattleInitiative.friendly_index(target)].hp > 0)
	extra["friendly_hp"] = friendly_hp_snapshot()
	if initiative_enabled:
		extra["turn_actor_slot"] = _turn_actor_slot
		extra["turn_index"] = _turn_index
		var horizon: Array[int] = [_turn_actor_slot]
		if player_hp > 0 and _has_living_enemy():
			horizon.append_array(_initiative.peek(_living_slots(), 6))
		extra["upcoming_turns"] = horizon
	super(actor, kind, extra)


func _enemy_turn(notes: Array[String]) -> void:
	if initiative_enabled:
		_run_until_player(notes)
		if phase != Phase.REACTION:
			player_guarding = false
		if phase == Phase.CHOOSE:
			round_number += 1
		return
	if _check_finished(notes):
		return
	for index in range(friendly_actors.size()):
		if friendly_actors[index].hp > 0:
			_perform_friendly_turn(index, notes)
			if _check_finished(notes):
				return
	if not is_group():
		_perform_enemy_turn(notes)
		if phase == Phase.REACTION:
			return
	else:
		for slot in range(opponents.size()):
			if player_hp <= 0:
				break
			if hp_at(slot) <= 0:
				continue
			_load_slot(slot)
			_perform_enemy_turn(notes)
			if phase == Phase.REACTION:
				return
		_load_living_target()
	_finish_round(notes)


func _perform_friendly_turn(index: int, notes: Array[String]) -> void:
	var friendly := friendly_actors[index]
	var best := -1
	for slot in range(opponents.size()):
		if hp_at(slot) <= 0:
			continue
		var threat := professor_charged if slot == _active_slot else bool(_slots[slot]["charge"])
		if threat and friendly.spell_damage > 0 and friendly.calc >= FORCE_COST:
			best = slot
			break
		var guards := professor_guarding if slot == _active_slot else bool(_slots[slot]["guard"])
		var best_guards := best >= 0 and (professor_guarding if best == _active_slot else bool(_slots[best]["guard"]))
		# Prefer an open target, then focus wounded opponents. No input from the player.
		if best < 0 or (best_guards and not guards) or (guards == best_guards and hp_at(slot) < hp_at(best)):
			best = slot
	if best < 0:
		return
	_load_slot(best)
	var slot := friendly_slot(index)
	friendly.turns_taken += 1
	friendly.guarding = false
	# He saves calculation for a charged foe whenever one threatens; otherwise
	# interleaves a cast with book attacks rather than opening every fight with it.
	if friendly.spell_damage > 0 and friendly.calc >= FORCE_COST and professor_charged:
		_friendly_cast(friendly, slot, best, notes)
		return
	if friendly.heal_charges > 0 and friendly.hp * 5 <= friendly.max_hp * 2:
		var amount := mini(HEAL_AMOUNT, friendly.max_hp - friendly.hp)
		friendly.hp += amount
		friendly.heal_charges -= 1
		_event("ally", "heal", {"source_slot": slot, "target_slot": slot, "amount": amount})
		notes.append("%s залечивает раны: +%d здоровья." % [friendly.title, amount])
		return
	if friendly.charged:
		_friendly_book(friendly, slot, best, true, notes)
		return
	if friendly.spell_damage > 0 and friendly.calc >= FORCE_COST and friendly.turns_taken % 4 == 3:
		_friendly_cast(friendly, slot, best, notes)
		return
	if professor_charged or (friendly.hp * 2 < friendly.max_hp and friendly.turns_taken % 3 == 0):
		friendly.guarding = true
		_event("ally", "guard", {"source_slot": slot, "target_slot": slot})
		notes.append("%s защищается." % friendly.title)
		return
	if friendly.stamina <= 2:
		var amount := mini(REST_AMOUNT, friendly.stamina_max - friendly.stamina)
		friendly.stamina += amount
		_event("ally", "rest", {"source_slot": slot, "target_slot": slot, "amount": amount})
		notes.append("%s переводит дух." % friendly.title)
		return
	if friendly.turns_taken % 5 == 4 and not professor_guarding and friendly.stamina >= CHARGED_BOOK_COST:
		friendly.charged = true
		_event("ally", "charge", {"source_slot": slot, "target_slot": slot})
		notes.append("%s готовит мощный удар." % friendly.title)
		return
	_friendly_book(friendly, slot, best, false, notes)


func _friendly_book(friendly: BattleAlly, slot: int, target: int, heavy: bool, notes: Array[String]) -> void:
	friendly.charged = false
	var energy := PhysicalAttack.freshness(friendly.stamina, friendly.stamina_max) if friendly.use_fatigue else 1.0
	var outcome := "hit"
	if professor_guarding:
		outcome = "block"
	elif _physical_rng.randf() >= PhysicalAttack.hit_chance(friendly.agility, enemy_state.agility,
			energy, _physical_energy(false)):
		outcome = "dodge"
	if friendly.use_fatigue:
		friendly.stamina = maxi(0, friendly.stamina - (CHARGED_BOOK_COST if heavy else BOOK_COST))
	var raw := 0
	if outcome != "dodge":
		var move := PhysicalAttack.Move.HEAVY if heavy else PhysicalAttack.Move.BOOK
		raw = PhysicalAttack.mitigate(_roll_damage(friendly.strength, friendly.level, move, energy),
			enemy_state.armor, outcome == "block", heavy)
	var damage := _damage(false, raw)
	_event("ally", "book", {"source_slot": slot, "target_slot": target,
		"damage": damage, "outcome": outcome, "charged": heavy})
	if damage > 0:
		notes.append("%s бьёт щитоносца: −%d здоровья." % [friendly.title, damage])
	elif outcome == "block":
		notes.append("Щит остановил удар союзника.")
	else:
		notes.append("Щитоносец увернулся от союзника.")


func _friendly_cast(friendly: BattleAlly, slot: int, target: int, notes: Array[String]) -> void:
	friendly.calc -= FORCE_COST
	_resolve_npc_spell(slot, target, friendly.spell_damage, notes)


func _enemy_cast(target: int, notes: Array[String]) -> void:
	professor_calc -= FORCE_COST
	if target == PLAYER_SLOT:
		var power := enemy_state.spell_damage()
		if player_calc >= DEFENSE_COST:
			_start_spell("professor", power, false, notes)
		else:
			# No asynchronous player reaction; the caller will continue the
			# same initiative pass. Do not recurse into the scheduler here.
			_spell_id += 1
			var damage := _damage(true, power)
			_event("professor", "spell", {"damage": damage, "outcome": "hit", "weak": false,
				"spell_id": _spell_id, "hops": 0, "source_slot": _active_slot, "target_slot": PLAYER_SLOT, "target": "player"})
			notes.append("%s применяет Исчисление: −%d здоровья." % [enemy_state.profile.title, damage])
	else:
		_resolve_npc_spell(_active_slot, target, enemy_state.spell_damage(), notes)


func _npc_spell_defense(slot: int) -> Action:
	var reserve := professor_calc
	var reflection := enemy_state.profile.can_reflect_spells
	var dispel := enemy_state.profile.can_dispel_spells
	if slot < PLAYER_SLOT:
		var friendly := friendly_actors[BattleInitiative.friendly_index(slot)]
		reserve = friendly.calc
		reflection = friendly.can_reflect_spells
		dispel = friendly.can_dispel_spells
	if reserve < DEFENSE_COST or not (reflection or dispel):
		return Action.ACCEPT
	# A combatant at the last point would rather stop the next leg than
	# expose itself with an ambitious return, if it knows both techniques.
	if reflection and (not dispel or (reserve > DEFENSE_COST and _rng.randf() < 0.58)):
		return Action.REFLECT
	return Action.DISPEL


func _spend_npc_defense(slot: int) -> void:
	if slot >= 0:
		professor_calc -= DEFENSE_COST
	else:
		friendly_actors[BattleInitiative.friendly_index(slot)].calc -= DEFENSE_COST


func _resolve_npc_spell(source: int, target: int, power: int, notes: Array[String]) -> void:
	# Presentation sees every leg, but the initiative scheduler has consumed
	# exactly one turn. Reserves strictly decrease after each successful
	# reflection, so there is no arbitrary hop cap or possibility of a loop.
	_spell_id += 1
	var hops := 0
	while true:
		var extra := {"source_slot": source, "target_slot": target, "hops": hops, "spell_id": _spell_id,
			"weak": false, "charged": false, "target": "ally" if target < PLAYER_SLOT else "professor",
			"npc_rally": true}
		var actor := "ally" if source < PLAYER_SLOT else "professor"
		var defense := _npc_spell_defense(target)
		if defense == Action.REFLECT or defense == Action.DISPEL:
			_spend_npc_defense(target)
			if defense == Action.REFLECT:
				extra["outcome"] = "reflect"
				_event(actor, "spell", extra)
				notes.append("%s отражает снаряд." % _npc_title(target))
				var previous_source := source
				source = target
				target = previous_source
				hops += 1
				continue
			extra["outcome"] = "dispel"
			_event(actor, "spell", extra)
			notes.append("%s рассеивает снаряд." % _npc_title(target))
			return
		extra["outcome"] = "hit"
		if target >= 0:
			var damage := _damage(false, power)
			var interrupted := professor_charged and damage > 0
			var shatter := enemy_state.profile.shatters_on_spell() and damage > 0
			if damage > 0:
				professor_charged = false
				professor_guarding = false
				_reassembling = shatter and professor_hp > 0
			extra["damage"] = damage
			extra["shatter"] = shatter
			extra["interrupted"] = interrupted
			if interrupted:
				notes.append("Блокада сорвана.")
		else:
			var friendly := friendly_actors[BattleInitiative.friendly_index(target)]
			var damage := mini(friendly.hp, power)
			friendly.hp -= damage
			friendly.charged = false
			extra["damage"] = damage
			extra["ally_withdrawn"] = friendly.hp == 0
		_event(actor, "spell", extra)
		notes.append("%s получает магический удар: −%d здоровья." % [_npc_title(target), int(extra["damage"])])
		return


func _npc_title(slot: int) -> String:
	return enemy_state.profile.title if slot >= 0 else friendly_actors[BattleInitiative.friendly_index(slot)].title


func _enemy_target_slot() -> int:
	var targets: Array[int] = [PLAYER_SLOT]
	for index in range(friendly_actors.size()):
		if friendly_actors[index].hp > 0:
			targets.append(friendly_slot(index))
	var slot := targets[(_active_slot + _weapon_turns) % targets.size()]
	_weapon_turns += 1
	return slot


func _attack_friendly(kind: String, target: int, energy: float, notes: Array[String]) -> void:
	var friendly := friendly_actors[BattleInitiative.friendly_index(target)]
	var charged := kind == "ram"
	var target_energy := PhysicalAttack.freshness(friendly.stamina, friendly.stamina_max)
	var odds := PhysicalAttack.hit_chance(enemy_state.agility, friendly.agility, energy, target_energy,
		friendly.guarding)
	var outcome := "hit"
	if (not charged or friendly.guarding) and _physical_rng.randf() >= odds:
		outcome = "dodge"
	elif friendly.guarding:
		outcome = "block"
	var raw := 0
	if outcome != "dodge":
		raw = _roll_skeleton_damage(kind, energy, friendly.armor, outcome == "block")
	if charged:
		_exposed_round = round_number + 1
	var damage := mini(friendly.hp, raw)
	friendly.hp -= damage
	_event("professor", kind, {"target_slot": target, "outcome": outcome, "damage": damage, "charged": charged,
		"braced": false, "wound_added": 0, "wound_total": wound_hp, "ally_withdrawn": friendly.hp == 0})
	if damage > 0:
		notes.append("Щитоносец бьёт союзника: −%d здоровья." % damage)
	elif outcome == "dodge":
		notes.append("%s уклоняется." % friendly.title)
	else:
		notes.append("%s блокирует удар." % friendly.title)
	if friendly.hp == 0:
		notes.append("%s выходит из боя." % friendly.title)
	if charged:
		notes.append("Щитоносец открыт для контрудара.")


func _perform_enemy_turn(notes: Array[String]) -> void:
	_foe_turns += 1
	if _reassembling:
		_reassembling = false
		_event("professor", "reassemble")
		notes.append("Скелет собирается заново и теряет ответный ход.")
	elif professor_charged:
		professor_guarding = false
		professor_charged = false
		_enemy_weapon_attack("ram", notes)
	elif enemy_state.spell_damage() > 0 and professor_calc >= FORCE_COST and _foe_turns % 3 == 1:
		_enemy_cast(_enemy_target_slot(), notes)
	elif _wants_blockade():
		_ordinary_since_charge = 0
		professor_guarding = true
		professor_charged = true
		_event("professor", "blockade")
		notes.append("Блокада: на следующем ходу щитоносец пойдёт на таран.")
	else:
		_ordinary_since_charge += 1
		_enemy_weapon_attack(_normal_attack_kind(), notes)


func _wants_blockade() -> bool:
	# Two opening strikes let the ordinary attacks establish a rhythm before
	# the first big threat. There is always a recovery window between rams.
	return _ordinary_since_charge >= BLOCKADE_EVERY or (
		_ordinary_since_charge == BLOCKADE_EVERY - 1 and _rng.randf() < 0.35)


func _normal_attack_kind() -> String:
	return "sword" if _rng.randi_range(0, 1) == 0 else "shield_bash"


func _enemy_weapon_attack(kind: String, notes: Array[String]) -> void:
	var target := _enemy_target_slot()
	var charged := kind == "ram"
	var energy := _physical_energy(false)
	if target != PLAYER_SLOT:
		_spend_skeleton_stamina(charged)
		_attack_friendly(kind, target, energy, notes)
		return
	var outcome := "hit"
	var braced := false
	if (not charged or player_guarding) and _physical_evaded(true):
		outcome = "dodge"
	elif player_guarding:
		outcome = "block"
		if charged and player_stamina >= BRACE_COST:
			braced = true
			player_stamina -= BRACE_COST
	_spend_skeleton_stamina(charged)
	var raw := 0
	if outcome != "dodge":
		raw = _roll_skeleton_damage(kind, energy, _armor, outcome == "block")
	var damage := _damage(true, raw)
	var wound := 0
	if not braced:
		wound = PlayerState.serious_wound(damage, player_hp_max, wound_hp, charged,
			_wound_rng.randi_range(0, 99) if damage > 0 and not charged else -1)
	wound_hp += wound
	if charged:
		_exposed_round = round_number + 1
	_event("professor", kind, {"outcome": outcome, "damage": damage, "charged": charged, "braced": braced,
		"wound_added": wound, "wound_total": wound_hp})
	if wound > 0:
		notes.append("Тяжёлое ранение: −%d к пределу здоровья." % wound)
	if outcome == "dodge":
		notes.append("Вы увернулись.")
	elif outcome == "block":
		if braced:
			notes.append("Вы выдержали таран: −%d здоровья, −%d выносливости." % [damage, BRACE_COST])
		elif charged:
			notes.append("Не хватило выносливости удержать таран: −%d здоровья." % damage)
		else:
			notes.append("Блок остановил удар.")
	else:
		var label := "Таран: удар о стену" if charged else ("Удар мечом" if kind == "sword" else "Удар щитом")
		notes.append("%s: −%d здоровья." % [label, damage])
	if charged and player_hp > 0:
		notes.append("Щитоносец открыт для контрудара.")


func _roll_skeleton_damage(kind: String, energy: float, armor: int, blocked: bool) -> int:
	var move := PhysicalAttack.Move.SWORD if kind == "sword" else PhysicalAttack.Move.SHIELD
	if kind == "ram":
		move = PhysicalAttack.Move.RAM
	return PhysicalAttack.mitigate(_roll_damage(enemy_state.strength, enemy_state.level, move, energy),
		armor, blocked, kind == "ram")


func _spend_skeleton_stamina(charged: bool) -> void:
	var current := enemy_state.field_stamina_max() if enemy_state.field_battle_stamina < 0 else enemy_state.field_battle_stamina
	enemy_state.field_battle_stamina = maxi(0, current - (2 if charged else 1))


func _physical_energy(is_player: bool) -> float:
	if is_player:
		return super(is_player)
	if enemy_state.field_battle_stamina < 0:
		return 1.0
	return PhysicalAttack.freshness(enemy_state.field_battle_stamina, enemy_state.field_stamina_max())


func _opponent_strength() -> float:
	return enemy_state.strength


func _opponent_agility() -> float:
	return enemy_state.agility


func _opponent_level() -> int:
	return enemy_state.level


func _opponent_armor() -> int:
	return enemy_state.armor


func can_choose(action: int) -> bool:
	# A last-ditch brace must not take away the answer it just earned.
	if action == Action.STRIKE and phase == Phase.CHOOSE and exposed_at(_active_slot) and not professor_guarding:
		return true
	return super(action)


func _physical_attack(player_attacks: bool, charged: bool, notes: Array[String]) -> void:
	if not player_attacks:
		_enemy_weapon_attack("ram" if charged else _normal_attack_kind(), notes)
		return
	if exposed_at(_active_slot) and not professor_guarding:
		var energy := _physical_energy(true)
		_spend_basic_strike()
		var raw := _roll_damage(float(_strength), _level, PhysicalAttack.Move.COUNTER, energy)
		var damage := _damage(false, PhysicalAttack.mitigate(raw, enemy_state.armor))
		_event("player", "strike", {"outcome": "hit", "damage": damage, "counter": true, "target_alive": professor_hp > 0})
		notes.append("Контрудар: −%d здоровья." % damage)
		return
	var before := notes.size()
	super(player_attacks, charged, notes)
	for i in range(before, notes.size()):
		notes[i] = notes[i].replace("Жульбэн увернулся", "Скелет увернулся").replace(
			"Щит Жульбэна", "Щит скелета")


func _spell_hit(source: String, notes: Array[String], timed_out := false) -> void:
	if source != "player":
		super(source, notes, timed_out)
		return
	var damage := _damage(false, _spell_power)
	var interrupted := professor_charged and damage > 0
	var shatter := enemy_state.profile.shatters_on_spell() and damage > 0
	if interrupted:
		professor_charged = false
		professor_guarding = false
		_reassembling = shatter and professor_hp > 0
	_event(source, "spell", {"damage": damage, "outcome": "hit", "weak": _spell_weak,
		"hops": rally_hops, "spell_id": _spell_id, "timed_out": timed_out, "target": "professor",
		"interrupted": interrupted, "shatter": shatter, "target_alive": professor_hp > 0})
	notes.append("Ваше заклинание: −%d здоровья." % damage)
	if interrupted:
		notes.append("Блокада сорвана.")
	_finish_spell(notes)


func _enemy_spell_defense() -> Action:
	return _npc_spell_defense(_active_slot)


func _finish_spell(notes: Array[String]) -> void:
	if _spell_origin != "professor" or not initiative_enabled:
		super(notes)
		return
	# Resume AFTER casting enemy's already-consumed initiative slot, not at
	# a fake new round. Set away from REACTION so only a new prompt can pause.
	_spell_origin = ""
	phase = Phase.CHOOSE
	_enemy_turn(notes)


func _has_living_enemy() -> bool:
	for slot in range(opponents.size()):
		if hp_at(slot) > 0:
			return true
	return false


func _check_finished(notes: Array[String]) -> bool:
	if is_group():
		if player_hp <= 0:
			phase = Phase.DEFEAT
			notes.append("Щитоносцы одержали победу.")
		else:
			for slot in range(opponents.size()):
				if hp_at(slot) > 0:
					return false
			phase = Phase.VICTORY
			notes.append("Все щитоносцы повержены.")
		player_guarding = false
		return true
	if professor_hp <= 0:
		phase = Phase.VICTORY
		notes.append("Кости щитоносца больше не собираются.")
	elif player_hp <= 0:
		phase = Phase.DEFEAT
		notes.append("Щитоносец одержал победу.")
	else:
		return false
	player_guarding = false
	professor_guarding = false
	professor_charged = false
	return true
