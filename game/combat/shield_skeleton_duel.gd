class_name ShieldSkeletonDuel
extends ProfessorDuel
## Real expedition encounter using the sparring turn, action and question protocol.
## The inherited "professor" event slot names the opponent, not this archetype.

const BLOCKADE_EVERY := 3
const MAX_OPPONENTS := FieldEncounter.CAPACITY
const PLAYER_SLOT := -1
const BRACE_COST := 2
const COUNTER_MULTIPLIER := 1.30

var enemy_state: EnemyState
var _ordinary_since_charge := 0
var _reassembling := false
var _exposed_round := -1
var opponents: Array[EnemyState] = []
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
		question_rank: int = 2, stamina_stat: int = 1, allies: Array[EnemyState] = []) -> void:
	super(player, seed, school_rank, question_rank, stamina_stat)
	enemy_state = enemy
	wound_hp = player.wound_hp
	player_hp = clampi(player.hp, 0, player.recoverable_hp())
	_wound_rng.seed = seed ^ 0x71ac599
	# The training bonus does not carry into expedition encounters.
	# This strictly physical foe cannot spend the player's last point on a counterspell.
	# Full cast pairs prevent a one-point remainder from locking out the emergency cast.
	player_calc_max = FORCE_COST * clampi(1 + floori((_intellect + _school_rank) * 0.5), 2, 9)
	player_calc = player_calc_max
	professor_hp_max = maxi(enemy.max_hp, 1)
	professor_hp = clampi(enemy.hp, 0, professor_hp_max)
	professor_calc = 0
	professor_calc_max = 0
	last_message = "Щитоносец перехватывает меч."
	opponents.append(enemy)
	for ally: EnemyState in allies:
		if opponents.size() < MAX_OPPONENTS and ally != null and ally.hp > 0 and not opponents.has(ally):
			opponents.append(ally)
	for foe: EnemyState in opponents:
		_slots.append({"hp": foe.hp, "guard": false, "charge": false, "ordinary": 0, "rebuild": false, "exposed_round": -1})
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
		speeds.append(foe.profile.speed)
	_initiative = BattleInitiative.new(100 + (_agility - 1) * 7, speeds, mode)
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
		assert(next_slot >= 0)
		_load_slot(next_slot)
		_perform_enemy_turn(notes)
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
		"ordinary": _ordinary_since_charge, "rebuild": _reassembling, "exposed_round": _exposed_round}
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


func _event(actor: String, kind: String, extra: Dictionary = {}) -> void:
	if is_group():
		extra = extra.duplicate()
		extra["enemy_slot"] = _active_slot
		extra["target_alive"] = professor_hp > 0
	if initiative_enabled:
		extra = extra.duplicate()
		extra["enemy_slot"] = _active_slot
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
		player_guarding = false
		if phase == Phase.CHOOSE:
			round_number += 1
		return
	if _check_finished(notes):
		return
	if not is_group():
		_perform_enemy_turn(notes)
	else:
		for slot in range(opponents.size()):
			if player_hp <= 0:
				break
			if hp_at(slot) <= 0:
				continue
			_load_slot(slot)
			_perform_enemy_turn(notes)
		_load_living_target()
	_finish_round(notes)


func _perform_enemy_turn(notes: Array[String]) -> void:
	if _reassembling:
		_reassembling = false
		_event("professor", "reassemble")
		notes.append("Скелет собирается заново и теряет ответный ход.")
	elif professor_charged:
		professor_guarding = false
		professor_charged = false
		_enemy_weapon_attack("ram", notes)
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
	var charged := kind == "ram"
	var base_damage := maxi(1, enemy_state.damage)
	var raw := maxi(1, base_damage + 3 - _armor)
	if charged:
		raw = maxi(1, maxi(17, base_damage * 3) + 9 + maxi(0, enemy_state.level - 1) - _armor)
	var outcome := "hit"
	var braced := false
	if (not charged or player_guarding) and _physical_evaded(true):
		outcome = "dodge"
		raw = 0
	elif player_guarding:
		outcome = "block"
		raw = maxi(1, roundi(float(raw) * 0.42)) if charged else 0
		if charged and player_stamina >= BRACE_COST:
			braced = true
			player_stamina -= BRACE_COST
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
		var raw := _spend_basic_strike()
		player_stamina = maxi(0, player_stamina)
		var damage := _damage(false, maxi(raw + 1, roundi(raw * COUNTER_MULTIPLIER)))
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
	if interrupted:
		professor_charged = false
		professor_guarding = false
		_reassembling = professor_hp > 0
	_event(source, "spell", {"damage": damage, "outcome": "hit", "weak": _spell_weak,
		"hops": rally_hops, "spell_id": _spell_id, "timed_out": timed_out, "target": "professor",
		"interrupted": interrupted, "target_alive": professor_hp > 0})
	notes.append("Ваше заклинание: −%d здоровья." % damage)
	if interrupted:
		notes.append("Блокада сорвана.")
	_finish_spell(notes)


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
