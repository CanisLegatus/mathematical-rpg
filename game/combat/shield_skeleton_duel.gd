class_name ShieldSkeletonDuel
extends ProfessorDuel
## Real expedition encounter using the sparring turn, action and question protocol.
## The inherited "professor" event slot names the opponent, not this archetype.

const BLOCKADE_EVERY := 3
const MAX_OPPONENTS := FieldEncounter.CAPACITY
const PLAYER_SLOT := -1
const BRACE_COST := 2
const GRAB_ESCAPE_COST := OutpostMoves.GRAB_ESCAPE_COST
const NO_ACTOR := BattleInitiative.NONE
const PRIEST_HEAL_COST := 2
const PRIEST_RAISE_COST := 3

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
var _wound_rng := RandomNumberGenerator.new()
var opening_player_stamina := 0
var _initiative: BattleInitiative
var _turn_actor_slot := PLAYER_SLOT
var _turn_index := 0
var _mud_skips: Dictionary[int, bool] = {}
var _confused: Dictionary[int, bool] = {}
var _grabs: Dictionary[int, int] = {}
var _raise_plans: Dictionary[int, int] = {}
var _raise_used: Dictionary[int, bool] = {}
var _raised_bodies: Dictionary[int, bool] = {}
var _spell_style := "force"
var _status_rng := RandomNumberGenerator.new()


enum Ward { NONE, PHYSICAL, MAGICAL, ABSOLUTE }
const WARD_NAMES := ["", "Физический щит", "Магический щит", "Абсолютный щит"]
# Slot IDs are stable even while the selected enemy changes.
var wards: Dictionary[int, int] = {}
var _ward_breaks: Dictionary[int, int] = {}


func give_ward(slot: int, kind: Ward) -> bool:
	if slot >= opponents.size() or _slot_hp(slot) <= 0 or kind == Ward.NONE or wards.has(slot):
		return false
	wards[slot] = kind
	return true


func _damage(target_is_player: bool, amount: int) -> int:
	# Inherited strike/counter code must go through the same gate as area hits.
	return _damage_slot(PLAYER_SLOT if target_is_player else _active_slot, amount)


func _captain_turn(source: int, turn: int, notes: Array[String]) -> void:
	var actor := "ally" if source < 0 else "professor"
	var company: Array[int] = [PLAYER_SLOT]
	for i in friendly_actors.size():
		if friendly_actors[i].hp > 0:
			company.append(friendly_slot(i))
	var opposition: Array[int] = []
	for i in opponents.size():
		if hp_at(i) > 0:
			opposition.append(i)
	var allies := company if source < 0 else opposition
	var targets := opposition if source < 0 else company
	if turn % 3 == 1:
		var candidate := NO_ACTOR
		for slot in allies:
			if slot == source or wards.has(slot):
				continue
			if candidate == NO_ACTOR or _slot_hp(slot) < _slot_hp(candidate):
				candidate = slot
		if candidate != NO_ACTOR:
			var kind := Ward.ABSOLUTE
			if turn % 9 != 1:
				kind = Ward.PHYSICAL if turn % 9 == 4 else Ward.MAGICAL
			if give_ward(candidate, kind):
				_event(actor, "ward", {"source_slot": source, "target_slot": candidate, "ward": kind})
				notes.append("%s: %s → %s." % [_npc_title(source), WARD_NAMES[kind], _npc_title(candidate)])
				return
	var stats := _stats_for(source)
	if source >= 0:
		_spend_foe_stamina(true)
	else:
		var ally := friendly_actors[BattleInitiative.friendly_index(source)]
		ally.stamina = maxi(0, ally.stamina - 2)
	# Roll separately, but spend stamina and initiative only once for the sweep.
	for target in targets:
		var defense := _stats_for(target)
		var guarding := _guarding(target)
		var miss := _physical_rng.randf() >= PhysicalAttack.hit_chance(
			stats.agility, defense.agility, stats.energy, defense.energy, guarding)
		var raw := 0 if miss else _roll_damage(stats.strength * 0.72, stats.level, PhysicalAttack.Move.STRIKE, stats.energy)
		var dealt := _damage_slot(target, PhysicalAttack.mitigate(raw, defense.armor, guarding))
		_event(actor, "captain_sweep", {"source_slot": source, "target_slot": target,
			"damage": dealt, "first": target == targets.front(), "last": target == targets.back(),
			"outcome": "dodge" if miss else ("block" if guarding else "hit")})
	notes.append("%s: круговой удар по строю (%d)." % [_npc_title(source), targets.size()])


func _init(player: PlayerState, enemy: EnemyState, seed: int, school_rank: int = 1,
		question_rank: int = 2, stamina_stat: int = 1, allies: Array[EnemyState] = [],
		friendlies: Array[BattleAlly] = []) -> void:
	super(player, seed, school_rank, question_rank, stamina_stat)
	enemy_state = enemy
	enable_combat_medkits(player.inventory)
	wound_hp = player.wound_hp
	player_hp = clampi(player.hp, 0, player.recoverable_hp())
	_wound_rng.seed = seed ^ 0x71ac599
	_status_rng.seed = seed ^ 0x4ab79d
	use_expedition_mana()
	professor_hp_max = maxi(enemy.max_hp, 1)
	professor_hp = clampi(enemy.hp, 0, professor_hp_max)
	professor_calc_max = enemy.spell_reserve()
	professor_calc = professor_calc_max
	_sync_enemy_reserves()
	last_message = "Щитоносец перехватывает меч." if _shield_only_kind(enemy) else "%s преграждает проход." % enemy.profile.title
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
		if opponents.all(_shield_only_kind):
			match opponents.size():
				2: last_message = "Два щитоносца преграждают проход."
				3: last_message = "Три щитоносца преграждают проход."
				_: last_message = "Щитоносцы преграждают проход · %d врагов." % opponents.size()
		else:
			last_message = "Путь преграждают противники · %d" % opponents.size()
	event_log.assign([last_message])


static func _shield_only_kind(foe: EnemyState) -> bool:
	return not foe.profile.has_meta("role_id") and foe.profile.kind == EnemyProfile.Kind.SHIELD


func _sync_enemy_reserves() -> void:
	professor_stamina_max = enemy_state.field_stamina_max()
	professor_stamina = professor_stamina_max if enemy_state.field_battle_stamina < 0 else enemy_state.field_battle_stamina


func _slot_hp(slot: int) -> int:
	if slot == PLAYER_SLOT:
		return player_hp
	if slot >= 0:
		return hp_at(slot)
	var index := BattleInitiative.friendly_index(slot)
	return friendly_actors[index].hp if index >= 0 and index < friendly_actors.size() else 0


func _set_enemy_hp(slot: int, hp: int) -> void:
	if slot == _active_slot:
		professor_hp = hp
	else:
		_slots[slot]["hp"] = hp


func enemy_hp_snapshot() -> Array[int]:
	var health: Array[int] = []
	for slot in range(opponents.size()):
		health.append(hp_at(slot))
	return health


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


func guard_returned_without_attack() -> bool:
	return initiative_enabled and phase == Phase.CHOOSE and last_exchange.size() == 1 \
		and last_exchange[0].get("kind") == "guard" and last_exchange[0].get("actor") == "player"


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
			if _mud_skips.has(PLAYER_SLOT):
				player_guarding = false
				_consume_mud_skip(PLAYER_SLOT, notes)
				round_number += 1
				continue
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
	_sync_enemy_reserves()


func _event(actor: String, kind: String, extra: Dictionary = {}) -> void:
	extra = extra.duplicate()
	extra["enemy_slot"] = _active_slot
	if kind == "spell" and not extra.has("spell_style"):
		extra["spell_style"] = _spell_style
	var source := int(extra.get("source_slot", PLAYER_SLOT if actor == "player" else _active_slot))
	var target := source
	if kind in ["sword", "shield_bash", "ram", "strike", "book", "spell"]:
		target = _active_slot if actor in ["player", "ally"] else PLAYER_SLOT
	target = int(extra.get("target_slot", target))
	extra["source_slot"] = source
	extra["target_slot"] = target
	extra["target_alive"] = _slot_hp(target) > 0
	if target >= 0 and int(extra.get("damage", 0)) > 0 and _resolved_impact and opponents[target].profile.shatters_on_spell():
		extra["shatter"] = true
	extra["wards"] = wards.duplicate()
	extra["ward_breaks"] = _ward_breaks.duplicate()
	if _ward_breaks.has(target):
		extra["outcome"] = "block"
	_ward_breaks.clear()
	extra["friendly_hp"] = friendly_hp_snapshot()
	extra["enemy_hp"] = enemy_hp_snapshot()
	_sync_enemy_reserves()
	extra["professor_stamina_max"] = professor_stamina_max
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
	var slot := friendly_slot(index)
	if _consume_mud_skip(slot, notes):
		friendly.guarding = false
		return
	if _confused.erase(slot):
		var victim := _same_side_target(slot)
		if victim != NO_ACTOR:
			_confused_attack(slot, victim, notes)
			return
	var holder := _grabber_of(slot)
	if holder != NO_ACTOR and friendly.stamina >= GRAB_ESCAPE_COST:
		_load_slot(holder)
		friendly.stamina -= GRAB_ESCAPE_COST
		_break_grab(holder, slot, "ally", notes)
		return
	var rescuer_target := _hostile_grab_target(slot)
	if rescuer_target != NO_ACTOR and friendly.stamina >= BOOK_COST:
		_load_slot(rescuer_target)
		_friendly_book(friendly, slot, rescuer_target, friendly.charged, notes)
		return
	var best := -1
	for foe_slot in range(opponents.size()):
		if hp_at(foe_slot) <= 0:
			continue
		var threat := professor_charged if foe_slot == _active_slot else bool(_slots[foe_slot]["charge"])
		if threat and friendly.spell_damage > 0 and friendly.calc >= FORCE_COST:
			best = foe_slot
			break
		var guards := professor_guarding if foe_slot == _active_slot else bool(_slots[foe_slot]["guard"])
		var best_guards := best >= 0 and (professor_guarding if best == _active_slot else bool(_slots[best]["guard"]))
		# Prefer an open target, then focus wounded opponents. No input from the player.
		if best < 0 or (best_guards and not guards) or (guards == best_guards and hp_at(foe_slot) < hp_at(best)):
			best = foe_slot
	if best < 0:
		return
	_load_slot(best)
	friendly.turns_taken += 1
	friendly.guarding = false
	if friendly.role_id == "captain":
		_captain_turn(slot, friendly.turns_taken, notes)
		return
	if not friendly.role_id.is_empty():
		if friendly.spell_damage > 0 and friendly.calc >= FORCE_COST and friendly.turns_taken % 3 == 1:
			_friendly_cast(friendly, slot, best, notes)
		elif friendly.role_id == "guard" and friendly.turns_taken % 3 == 0:
			friendly.guarding = true
			_event("ally", "guard", {"source_slot": slot, "target_slot": slot})
		else:
			_friendly_book(friendly, slot, best, false, notes)
		return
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
		if friendly.role_id == "guard":
			move = PhysicalAttack.Move.SWORD
		elif not friendly.role_id.is_empty():
			move = PhysicalAttack.Move.STRIKE
		raw = PhysicalAttack.mitigate(_roll_damage(friendly.strength, friendly.level, move, energy),
			enemy_state.armor, outcome == "block", heavy)
	var damage := _damage(false, raw)
	if _ward_breaks.has(target):
		outcome = "block"
	var kind := "book" if friendly.role_id.is_empty() else "sword" if friendly.role_id == "guard" else "strike"
	_event("ally", kind, {"source_slot": slot, "target_slot": target,
		"damage": damage, "outcome": outcome, "charged": heavy})
	if damage > 0:
		notes.append("%s наносит −%d здоровья." % [friendly.title, damage])
		if _grabs.has(target) and int(_grabs[target]) != slot:
			_break_grab(target, slot, "ally", notes)
	elif outcome == "block":
		notes.append("Щит остановил удар союзника.")
	else:
		notes.append("%s уворачивается от союзника." % enemy_state.profile.title)


func _friendly_cast(friendly: BattleAlly, slot: int, target: int, notes: Array[String]) -> void:
	friendly.calc -= FORCE_COST
	_resolve_npc_spell(slot, target, _roll_npc_magic(friendly.spell_damage, _npc_school(slot)), notes)


func _start_spell(source: String, power: int, weak: bool, notes: Array[String]) -> void:
	if source == "player":
		_spell_style = "force"
	super(source, power, weak, notes)


func _enemy_cast(target: int, notes: Array[String], style := "force", power := -1, cost := FORCE_COST) -> void:
	professor_calc -= cost
	power = enemy_state.spell_damage() if power < 0 else power
	if cost > 0:
		power = _roll_npc_magic(power, _opponent_school())
	if target == PLAYER_SLOT:
		_spell_style = style
		_start_spell("professor", power, cost == 0, notes)
		_projectile_cost = cost
	else:
		_resolve_npc_spell(_active_slot, target, power, notes, style, cost)


func _npc_spell_defense(slot: int) -> Action:
	var reflection := false
	var dispel := false
	if slot >= 0:
		reflection = opponents[slot].profile.can_reflect_spells
		dispel = opponents[slot].profile.can_dispel_spells
	elif slot < PLAYER_SLOT:
		var friendly := friendly_actors[BattleInitiative.friendly_index(slot)]
		reflection = friendly.can_reflect_spells
		dispel = friendly.can_dispel_spells
	if reflection and (not dispel or _rng.randf() < 0.58):
		return Action.REFLECT
	return Action.DISPEL if dispel else Action.ACCEPT

func _npc_school(slot: int) -> int:
	if slot >= 0:
		return maxi(1, opponents[slot].level + (2 if opponents[slot].spell_reserve() > 0 else 0))
	if slot < PLAYER_SLOT:
		var ally := friendly_actors[BattleInitiative.friendly_index(slot)]
		return maxi(1, ally.level + (2 if ally.spell_damage > 0 else 0))
	return _player_school()

func _opponent_school() -> int:
	return _npc_school(_active_slot)

func _absorb_npc(slot: int, cost: int) -> void:
	var gain := 0 if cost <= 0 else maxi(1, roundi(cost * 0.4))
	if slot >= 0:
		if slot == _active_slot:
			professor_calc = mini(professor_calc_max, professor_calc + gain)
		else:
			_slots[slot]["calc"] = mini(opponents[slot].spell_reserve(), int(_slots[slot]["calc"]) + gain)
	elif slot < PLAYER_SLOT:
		var friendly := friendly_actors[BattleInitiative.friendly_index(slot)]
		friendly.calc = mini(friendly.calc_max, friendly.calc + gain)


func _npc_defense_succeeds(source: int, target: int, defense: Action, hops: int) -> bool:
	var reaction := Knowledge.reaction_ms(_npc_school(source), _npc_school(target), hops)
	var odds := clampf((0.72 if defense == Action.REFLECT else 0.87) * float(reaction) / REACTION_MS, 0.1, 0.96)
	return _rng.randf() < odds


func _resolve_npc_spell(source: int, target: int, power: int, notes: Array[String], style := "force", cost := FORCE_COST) -> void:
	# Presentation sees every leg, but the initiative scheduler has consumed
	# exactly one turn. Each leg recalculates the defense odds. Resonance
	# weakens the returning spell so a volley cannot monopolize the turn.
	_spell_id += 1
	var hops := 0
	while true:
		var extra := {"source_slot": source, "target_slot": target, "hops": hops, "spell_id": _spell_id,
			"weak": false, "charged": false, "target": "ally" if target < PLAYER_SLOT else "professor",
			"npc_rally": true, "spell_style": style}
		var actor := "ally" if source < PLAYER_SLOT else "professor"
		var defense := _npc_spell_defense(target)
		if defense != Action.ACCEPT and _npc_defense_succeeds(source, target, defense, hops):
			if defense == Action.REFLECT and hops < MAX_REFLECTIONS:
				extra["outcome"] = "reflect"
				_event(actor, "spell", extra)
				notes.append("%s отражает снаряд." % _npc_title(target))
				var previous_source := source
				source = target
				target = previous_source
				hops += 1
				continue
			extra["outcome"] = "dispel"
			_absorb_npc(target, cost)
			_event(actor, "spell", extra)
			notes.append("%s рассеивает снаряд." % _npc_title(target))
			return
		extra["outcome"] = "hit"
		var damage := _damage_slot(target, power, true)
		extra["damage"] = damage
		if target >= 0 and damage > 0:
			var interrupted := professor_charged if target == _active_slot else bool(_slots[target]["charge"])
			var shatter := opponents[target].profile.shatters_on_spell() and _resolved_impact
			if target == _active_slot:
				professor_charged = false
				professor_guarding = false
				_reassembling = shatter and _slot_hp(target) > 0
			else:
				_slots[target]["charge"] = false
				_slots[target]["guard"] = false
				_slots[target]["rebuild"] = shatter and _slot_hp(target) > 0
			extra["shatter"] = shatter
			extra["interrupted"] = interrupted
			if interrupted: notes.append("Блокада сорвана.")
		elif target < PLAYER_SLOT:
			friendly_actors[BattleInitiative.friendly_index(target)].charged = false
			extra["ally_withdrawn"] = _slot_hp(target) == 0
		extra["status"] = _apply_spell_status(style, target, int(extra["damage"]), notes)
		_event(actor, "spell", extra)
		notes.append("%s получает магический удар: −%d здоровья." % [_npc_title(target), int(extra["damage"])])
		return


func _npc_title(slot: int) -> String:
	if slot == PLAYER_SLOT:
		return "Путник"
	return opponents[slot].profile.title if slot >= 0 else friendly_actors[BattleInitiative.friendly_index(slot)].title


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
	var damage := _damage_slot(target, raw)
	if _ward_breaks.has(target):
		outcome = "block"
	_event("professor", kind, {"target_slot": target, "outcome": outcome, "damage": damage, "charged": charged,
		"braced": false, "wound_added": 0, "wound_total": wound_hp, "ally_withdrawn": friendly.hp == 0})
	if damage > 0:
		notes.append("%s бьёт союзника: −%d здоровья." % [enemy_state.profile.title, damage])
	elif outcome == "dodge":
		notes.append("%s уклоняется." % friendly.title)
	else:
		notes.append("%s блокирует удар." % friendly.title)
	if friendly.hp == 0:
		notes.append("%s выходит из боя." % friendly.title)
	if charged:
		notes.append("Щитоносец открыт для контрудара.")


func _perform_enemy_turn(notes: Array[String]) -> void:
	if _consume_mud_skip(_active_slot, notes):
		return
	_foe_turns += 1
	if _reassembling:
		_reassembling = false
		_event("professor", "reassemble")
		notes.append("Скелет собирается заново и теряет ответный ход.")
	elif _confused.erase(_active_slot) and _same_side_target(_active_slot) != NO_ACTOR:
		_confused_attack(_active_slot, _same_side_target(_active_slot), notes)
	elif enemy_state.profile.has_meta("role_id"):
		var role := str(enemy_state.profile.get_meta("role_id"))
		if role == "captain":
			_captain_turn(_active_slot, _foe_turns, notes)
		elif enemy_state.spell_damage() > 0 and professor_calc >= FORCE_COST and _foe_turns % 3 == 1:
			_enemy_cast(_enemy_target_slot(), notes)
		else:
			_enemy_weapon_attack("shield_bash" if role == "guard" and _foe_turns % 3 == 0 else "sword", notes)
	elif enemy_state.profile.kind != EnemyProfile.Kind.SHIELD:
		_perform_outpost_turn(notes)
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
		_spend_foe_stamina(charged)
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
	_spend_foe_stamina(charged)
	var raw := 0
	if outcome != "dodge":
		raw = _roll_skeleton_damage(kind, energy, _armor, outcome == "block")
		if outcome == "block" and raw > 0:
			raw = maxi(1, raw - roundi(_learner.knowledge.skill_bonus("block")))
	var damage := _damage(true, raw)
	if _ward_breaks.has(PLAYER_SLOT):
		outcome = "block"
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
		if enemy_state.profile.get_meta("role_id", "guard") != "guard":
			label = "Удар"
		notes.append("%s: −%d здоровья." % [label, damage])
	if charged and player_hp > 0:
		notes.append("Щитоносец открыт для контрудара.")


func _roll_skeleton_damage(kind: String, energy: float, armor: int, blocked: bool) -> int:
	var move := PhysicalAttack.Move.SWORD if kind == "sword" else PhysicalAttack.Move.SHIELD
	if enemy_state.profile.get_meta("role_id", "guard") != "guard":
		move = PhysicalAttack.Move.STRIKE
	if kind == "ram":
		move = PhysicalAttack.Move.RAM
	return PhysicalAttack.mitigate(_roll_damage(enemy_state.strength, enemy_state.level, move, energy),
		armor, blocked, kind == "ram")


func _spend_foe_stamina(charged: bool) -> void:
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
	if action == Action.BLOCK and phase == Phase.CHOOSE and player_grabbed():
		return player_stamina >= GRAB_ESCAPE_COST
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
		notes[i] = notes[i].replace("Жульбэн увернулся.", "%s уворачивается." % enemy_state.profile.title).replace(
			"Щит Жульбэна", "Щит скелета")


func _spell_hit(source: String, notes: Array[String], timed_out := false) -> void:
	if source != "player":
		var player_damage := _damage_slot(PLAYER_SLOT, _spell_power, true)
		var status := _apply_spell_status(_spell_style, PLAYER_SLOT, player_damage, notes)
		_event(source, "spell", {"damage": player_damage, "outcome": "hit", "weak": _spell_weak,
			"hops": rally_hops, "spell_id": _spell_id, "timed_out": timed_out, "target": "player", "status": status})
		notes.append("%s наносит магический удар: −%d здоровья." % [enemy_state.profile.title, player_damage])
		_finish_spell(notes)
		return
	var damage := _damage_slot(_active_slot, _spell_power, true)
	var interrupted := professor_charged and damage > 0
	var shatter := enemy_state.profile.shatters_on_spell() and damage > 0 and _resolved_impact
	if interrupted:
		professor_charged = false
		professor_guarding = false
	if interrupted or (shatter and not _shield_only_kind(enemy_state)):
		_reassembling = shatter and professor_hp > 0
	var status := _apply_spell_status(_spell_style, _active_slot, damage, notes)
	_event(source, "spell", {"damage": damage, "outcome": "hit", "weak": _spell_weak,
		"hops": rally_hops, "spell_id": _spell_id, "timed_out": timed_out, "target": "professor",
		"interrupted": interrupted, "shatter": shatter, "target_alive": professor_hp > 0, "status": status})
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
			notes.append("Противники одержали победу.")
		else:
			for slot in range(opponents.size()):
				if hp_at(slot) > 0:
					return false
			phase = Phase.VICTORY
			notes.append("Все противники повержены.")
		player_guarding = false
		return true
	if professor_hp <= 0:
		phase = Phase.VICTORY
		notes.append("Кости щитоносца больше не собираются." if _shield_only_kind(enemy_state) else "%s повержен." % enemy_state.profile.title)
	elif player_hp <= 0:
		phase = Phase.DEFEAT
		notes.append("%s одержал победу." % enemy_state.profile.title)
	else:
		return false
	player_guarding = false
	professor_guarding = false
	professor_charged = false
	return true


func _perform_outpost_turn(notes: Array[String]) -> void:
	match enemy_state.profile.kind:
		EnemyProfile.Kind.RAT:
			_outpost_attack("bite", _enemy_target_slot(), notes)
		EnemyProfile.Kind.JESTER:
			var target := _enemy_target_slot()
			if _foe_turns % 3 == 2 and professor_calc >= FORCE_COST:
				_enemy_cast(target, notes, "mud")
			else:
				_outpost_attack("arm_throw", target, notes)
				_event("professor", "arm_collect", {"source_slot": _active_slot, "target_slot": target})
		EnemyProfile.Kind.PRIEST:
			_priest_turn(notes)
		EnemyProfile.Kind.DROWNED:
			_drowned_turn(notes)


func _priest_turn(notes: Array[String]) -> void:
	var priest := _active_slot
	if _raise_plans.has(priest):
		var fallen := int(_raise_plans[priest])
		_raise_plans.erase(priest)
		if hp_at(fallen) == 0 and not _raised_bodies.has(fallen):
			var full := opponents[fallen].max_hp
			_set_enemy_hp(fallen, full)
			_raised_bodies[fallen] = true
			_mud_skips.erase(fallen)
			_confused.erase(fallen)
			_grabs.erase(fallen)
			_raise_plans.erase(fallen)
			_slots[fallen]["guard"] = false
			_slots[fallen]["charge"] = false
			_slots[fallen]["rebuild"] = false
			_slots[fallen]["exposed_round"] = -1
			if initiative_enabled:
				_initiative.defer_revived(fallen)
			_event("professor", "raise", {"source_slot": priest, "target_slot": fallen, "amount": full})
			notes.append("%s возвращается из мёртвых с полным здоровьем." % _npc_title(fallen))
		else:
			_event("professor", "raise_cancel", {"source_slot": priest, "target_slot": fallen})
			notes.append("Обряд воскрешения сорван.")
		return
	if professor_calc >= PRIEST_RAISE_COST and not _raise_used.has(priest):
		for slot in range(opponents.size()):
			if slot == priest or hp_at(slot) > 0 or _raised_bodies.has(slot) or _raise_plans.values().has(slot):
				continue
			# One rite per priest per encounter and at most one resurrection
			# per body. Keep the roster index, XP and normal initiative identity.
			_raise_used[priest] = true
			_raise_plans[priest] = slot
			professor_calc -= PRIEST_RAISE_COST
			_event("professor", "raise_prepare", {"source_slot": priest, "target_slot": slot})
			notes.append("%s начинает обряд воскрешения." % enemy_state.profile.title)
			return
	if professor_calc >= PRIEST_HEAL_COST and _foe_turns % 3 != 1:
		var wounded := _priest_heal_target()
		if wounded != NO_ACTOR:
			var amount := mini(HEAL_AMOUNT, opponents[wounded].max_hp - hp_at(wounded))
			_set_enemy_hp(wounded, hp_at(wounded) + amount)
			professor_calc -= PRIEST_HEAL_COST
			_event("professor", "dark_heal", {"source_slot": priest, "target_slot": wounded, "amount": amount})
			notes.append("Тёмный свет: %s восстанавливает %d здоровья." % [_npc_title(wounded), amount])
			return
	var reserve := professor_calc >= FORCE_COST
	var power := enemy_state.spell_damage()
	if not reserve:
		power = maxi(4, roundi(float(power) * 0.55))
	_enemy_cast(_enemy_target_slot(), notes, "darkness", maxi(1, power), FORCE_COST if reserve else 0)


func _priest_heal_target() -> int:
	var wounded := NO_ACTOR
	var best_ratio := 0.65
	for slot in range(opponents.size()):
		# This is a support move: the priest sacrifices damage to save another
		# fighter rather than dragging out solo fights with self-healing.
		if slot == _active_slot or hp_at(slot) <= 0:
			continue
		var ratio := float(hp_at(slot)) / float(maxi(1, opponents[slot].max_hp))
		if ratio < best_ratio:
			wounded = slot
			best_ratio = ratio
	return wounded


func _drowned_turn(notes: Array[String]) -> void:
	if _grabs.has(_active_slot):
		var held := int(_grabs[_active_slot])
		_grabs.erase(_active_slot)
		if _slot_hp(held) > 0:
			_outpost_attack("slam", held, notes)
			return
	var target := _enemy_target_slot()
	match _foe_turns % 4:
		2:
			if _grabber_of(target) == NO_ACTOR:
				_try_grab(target, notes)
			else:
				_outpost_attack("palm", target, notes)
		0:
			var second := _same_side_target(target)
			_outpost_attack("sweep", target, notes, 0)
			if second != NO_ACTOR and _slot_hp(second) > 0:
				_outpost_attack("sweep", second, notes, 1)
		_:
			_outpost_attack("palm", target, notes)


func _guarding(slot: int) -> bool:
	if slot == PLAYER_SLOT:
		return player_guarding
	if slot >= 0:
		return professor_guarding if slot == _active_slot else bool(_slots[slot]["guard"])
	return friendly_actors[BattleInitiative.friendly_index(slot)].guarding


func _stats_for(slot: int) -> Dictionary:
	if slot == PLAYER_SLOT:
		return {"strength": float(_strength), "level": _level, "agility": float(_agility), "armor": _armor,
			"energy": _physical_energy(true)}
	if slot >= 0:
		var foe := opponents[slot]
		var energy := 1.0 if foe.field_battle_stamina < 0 else (
			PhysicalAttack.freshness(foe.field_battle_stamina, foe.field_stamina_max()))
		return {"strength": foe.strength, "level": foe.level, "agility": foe.agility, "armor": foe.armor, "energy": energy}
	var ally := friendly_actors[BattleInitiative.friendly_index(slot)]
	return {"strength": ally.strength, "level": ally.level, "agility": ally.agility, "armor": ally.armor,
		"energy": PhysicalAttack.freshness(ally.stamina, ally.stamina_max) if ally.use_fatigue else 1.0}


func _damage_slot(slot: int, amount: int, magical := false) -> int:
	var ward := int(wards.get(slot, Ward.NONE))
	if amount > 0 and _slot_hp(slot) > 0 and (ward == Ward.ABSOLUTE or ward == (Ward.MAGICAL if magical else Ward.PHYSICAL)):
		wards.erase(slot)
		_ward_breaks[slot] = ward
		_resolved_impact = false
		return 0
	var maximum := player_hp_max if slot == PLAYER_SLOT else opponents[slot].max_hp if slot >= 0 else friendly_actors[BattleInitiative.friendly_index(slot)].max_hp
	_resolved_impact = Knowledge.powerful(amount, maximum)
	var applied := mini(_slot_hp(slot), maxi(amount, 0))
	if slot == PLAYER_SLOT:
		player_hp -= applied
	elif slot >= 0:
		_set_enemy_hp(slot, hp_at(slot) - applied)
	else:
		friendly_actors[BattleInitiative.friendly_index(slot)].hp -= applied
	if _slot_hp(slot) <= 0:
		wards.erase(slot)
	return applied


func healing_targets() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if player_hp > 0:
		rows.append({"slot": PLAYER_SLOT, "title": "Путник (вы)", "hp": player_hp,
			"cap": maxi(1, player_hp_max - wound_hp), "side": "self"})
	for index in range(friendly_actors.size()):
		var ally := friendly_actors[index]
		if ally.hp > 0:
			var slot := BattleInitiative.friendly_slot(index)
			rows.append({"slot": slot, "title": _npc_title(slot), "hp": ally.hp, "cap": ally.max_hp, "side": "ally"})
	for slot in range(opponents.size()):
		var hp := hp_at(slot)
		if hp > 0:
			rows.append({"slot": slot, "title": "%s %d" % [_npc_title(slot), slot + 1] if is_group() else _npc_title(slot),
				"hp": hp, "cap": opponents[slot].max_hp, "side": "enemy"})
	return rows

func _apply_player_healing(slot: int, power: int, notes: Array[String]) -> void:
	var amount := 0
	if _can_heal_target(slot):
		if slot == PLAYER_SLOT:
			amount = clampi(maxi(1, player_hp_max - wound_hp) - player_hp, 0, power)
			player_hp += amount
		elif slot >= 0:
			amount = clampi(opponents[slot].max_hp - hp_at(slot), 0, power)
			_set_enemy_hp(slot, hp_at(slot) + amount)
		else:
			var ally := friendly_actors[BattleInitiative.friendly_index(slot)]
			amount = clampi(ally.max_hp - ally.hp, 0, power)
			ally.hp += amount
	_emit_player_healing(slot, amount, notes)

func _apply_starfall(power: int, notes: Array[String]) -> void:
	var impacts: Array[Dictionary] = []
	var original := _active_slot
	for slot in range(opponents.size()):
		if hp_at(slot) <= 0:
			continue
		_load_slot(slot)
		var damage := _damage_slot(slot, power, true)
		var heavy := _resolved_impact
		var interrupted := professor_charged and damage > 0
		var shatter := heavy and enemy_state.profile.shatters_on_spell()
		if interrupted:
			professor_charged = false
			professor_guarding = false
		if interrupted or (shatter and not _shield_only_kind(enemy_state)):
			_reassembling = shatter and professor_hp > 0
		impacts.append({"slot": slot, "damage": damage, "hp": professor_hp, "powerful": heavy,
			"shatter": shatter, "target_alive": professor_hp > 0, "interrupted": interrupted})
	_load_slot(original)
	_emit_starfall(impacts, notes)


func _same_side_target(source: int) -> int:
	if source >= 0:
		for slot in range(opponents.size()):
			if slot != source and hp_at(slot) > 0:
				return slot
	elif source == PLAYER_SLOT:
		for index in range(friendly_actors.size()):
			if friendly_actors[index].hp > 0:
				return friendly_slot(index)
	elif player_hp > 0:
		return PLAYER_SLOT
	else:
		for index in range(friendly_actors.size()):
			var slot := friendly_slot(index)
			if slot != source and friendly_actors[index].hp > 0:
				return slot
	return NO_ACTOR


func _outpost_attack(kind: String, target: int, notes: Array[String], sweep_index := -1) -> void:
	var source := _active_slot
	var stats := _stats_for(source)
	var defense := _stats_for(target)
	var guarding := _guarding(target)
	# A pinned target can't dodge the slam but can still absorb some damage
	# with a previously established guard if this is an NPC defending itself.
	var charged := kind == "slam"
	var evaded := not charged and _physical_rng.randf() >= PhysicalAttack.hit_chance(
		stats["agility"], defense["agility"], stats["energy"], defense["energy"], guarding)
	var outcome := "dodge" if evaded else ("block" if guarding else "hit")
	var amount := 0
	if not evaded:
		var window := OutpostMoves.bounds(kind, stats["strength"], stats["level"])
		var raw := PhysicalAttack.damage_roll(window, stats["energy"], _physical_rng.randf())
		amount = PhysicalAttack.mitigate(raw, defense["armor"], guarding, charged)
	if sweep_index < 1:
		_spend_foe_stamina(charged or kind == "sweep")
	var damage := _damage_slot(target, amount)
	var wound := 0
	if target == PLAYER_SLOT and damage > 0 and kind != "bite":
		wound = PlayerState.serious_wound(damage, player_hp_max, wound_hp, charged, _wound_rng.randi_range(0, 99))
		wound_hp += wound
	_event("professor", kind, {"source_slot": source, "target_slot": target, "damage": damage,
		"outcome": outcome, "charged": charged, "sweep_index": sweep_index, "wound_added": wound, "wound_total": wound_hp,
		"ally_withdrawn": target < PLAYER_SLOT and _slot_hp(target) <= 0})
	var label := str(OutpostMoves.LABELS[kind])
	notes.append("%s: −%d здоровья." % [label, damage] if damage > 0 else (
		"%s: цель увернулась." % label if evaded else "%s остановлен защитой." % label))
	if wound > 0:
		notes.append("Тяжёлое ранение: −%d к пределу здоровья." % wound)


func _try_grab(target: int, notes: Array[String]) -> void:
	var stats := _stats_for(_active_slot)
	var defense := _stats_for(target)
	var guarding := _guarding(target)
	var evaded := _physical_rng.randf() >= PhysicalAttack.hit_chance(
		stats["agility"], defense["agility"], stats["energy"], defense["energy"], guarding)
	var outcome := "dodge" if evaded else ("block" if guarding else "hit")
	_spend_foe_stamina(true)
	if outcome == "hit":
		_grabs[_active_slot] = target
		notes.append("Утопленник хватает цель. Следующим ходом он ударит её о пол.")
	else:
		notes.append("Хватка не удалась.")
	_event("professor", "grab", {"source_slot": _active_slot, "target_slot": target, "outcome": outcome,
		"escape_cost": GRAB_ESCAPE_COST})


func _grabber_of(slot: int) -> int:
	for holder in _grabs:
		if _grabs[holder] == slot and hp_at(holder) > 0:
			return holder
	return NO_ACTOR


func _hostile_grab_target(rescuer: int) -> int:
	for holder in _grabs:
		var victim := int(_grabs[holder])
		if hp_at(holder) > 0 and victim != rescuer and _slot_hp(victim) > 0:
			return holder
	return NO_ACTOR


func player_grabbed() -> bool:
	return _grabber_of(PLAYER_SLOT) != NO_ACTOR


func _break_grab(holder: int, rescuer: int, actor: String, notes: Array[String]) -> void:
	var freed := int(_grabs[holder])
	_grabs.erase(holder)
	_event(actor, "break_grab", {"source_slot": rescuer, "target_slot": holder,
		"freed_slot": freed, "cost": GRAB_ESCAPE_COST if freed == rescuer else 0})
	notes.append("Путник вырывается из хватки." if freed == PLAYER_SLOT and rescuer == PLAYER_SLOT else "Хватка сорвана.")


func _apply_spell_status(style: String, target: int, damage: int, notes: Array[String]) -> String:
	if damage <= 0 or _slot_hp(target) <= 0:
		return ""
	if style == "mud":
		_mud_skips[target] = true
		notes.append("%s пропустит следующий ход." % _npc_title(target))
		return "stagger"
	if style == "darkness" and _same_side_target(target) != NO_ACTOR and _status_rng.randf() < OutpostMoves.CONFUSION_CHANCE:
		_confused[target] = true
		notes.append("%s сбит с толку. Следующий физический удар может попасть по союзнику." % _npc_title(target))
		return "confused"
	return ""


func _consume_mud_skip(slot: int, notes: Array[String]) -> bool:
	if not _mud_skips.erase(slot):
		return false
	_confused.erase(slot)
	# The mud effect eats one action, not an extra action after reassembly.
	var rebuilt := slot >= 0 and _reassembling
	if rebuilt:
		_reassembling = false
	var actor := "player" if slot == PLAYER_SLOT else ("professor" if slot >= 0 else "ally")
	_event(actor, "stagger", {"source_slot": slot, "target_slot": slot, "reassembled": rebuilt})
	notes.append("%s теряет ход из-за грязи." % _npc_title(slot))
	return true


func _confused_attack(source: int, target: int, notes: Array[String]) -> void:
	var stats := _stats_for(source)
	var defense := _stats_for(target)
	var guarding := _guarding(target)
	var evaded := _physical_rng.randf() >= PhysicalAttack.hit_chance(
		stats["agility"], defense["agility"], stats["energy"], defense["energy"], guarding)
	var amount := 0
	if not evaded:
		var window := PhysicalAttack.bounds(stats["strength"], stats["level"], PhysicalAttack.Move.STRIKE)
		var raw := PhysicalAttack.damage_roll(window, stats["energy"], _physical_rng.randf())
		amount = PhysicalAttack.mitigate(raw, defense["armor"], guarding)
	var actor := "player" if source == PLAYER_SLOT else ("professor" if source >= 0 else "ally")
	if source == PLAYER_SLOT:
		_spend_basic_strike()
	elif source >= 0:
		_spend_foe_stamina(false)
	else:
		var friendly := friendly_actors[BattleInitiative.friendly_index(source)]
		if friendly.use_fatigue:
			friendly.stamina = maxi(0, friendly.stamina - BOOK_COST)
	var damage := _damage_slot(target, amount)
	_event(actor, "confused", {"source_slot": source, "target_slot": target, "damage": damage,
		"outcome": "dodge" if evaded else ("block" if guarding else "hit"),
		"ally_withdrawn": target < PLAYER_SLOT and _slot_hp(target) <= 0})
	notes.append("%s ошибается целью: %s (−%d здоровья)." % [_npc_title(source), _npc_title(target), damage])


func choose(action: int) -> bool:
	if not can_choose(action):
		return false
	var holder := _grabber_of(PLAYER_SLOT)
	if action == Action.BLOCK and holder != NO_ACTOR:
		last_exchange.clear()
		player_guarding = false
		player_stamina -= GRAB_ESCAPE_COST
		_confused.erase(PLAYER_SLOT)
		var notes: Array[String] = []
		_break_grab(holder, PLAYER_SLOT, "player", notes)
		_enemy_turn(notes)
		_record(notes)
		return true
	if _confused.erase(PLAYER_SLOT) and action == Action.STRIKE:
		var victim := _same_side_target(PLAYER_SLOT)
		if victim != NO_ACTOR:
			last_exchange.clear()
			player_guarding = false
			var notes: Array[String] = []
			_confused_attack(PLAYER_SLOT, victim, notes)
			_enemy_turn(notes)
			_record(notes)
			return true
	return super(action)


func use_combat_medkit() -> bool:
	if can_use_combat_medkit():
		# This still spends the next action after confusion, not a second move.
		_confused.erase(PLAYER_SLOT)
	return super()


func expire_choice() -> bool:
	if phase == Phase.CHOOSE:
		_confused.erase(PLAYER_SLOT)
	return super()


func _finish_round(notes: Array[String]) -> void:
	super(notes)
	if not initiative_enabled and phase == Phase.CHOOSE and _consume_mud_skip(PLAYER_SLOT, notes):
		_enemy_turn(notes)


func _record(notes: Array[String]) -> void:
	# The inherited arithmetic reaction protocol labels its sparring caster.
	# In an expedition the actual caster may be any of several foes.
	for i in range(notes.size()):
		notes[i] = notes[i].replace("Вы вернули снаряд Жульбэну.", "Вы отразили снаряд.").replace(
			"Жульбэн вернул снаряд.", "Противник отразил снаряд.").replace(
			"Жульбэн погасил снаряд.", "Противник погасил снаряд.")
	super(notes)
