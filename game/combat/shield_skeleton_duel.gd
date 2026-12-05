class_name ShieldSkeletonDuel
extends ProfessorDuel
## Real expedition encounter using the sparring turn, action and question protocol.
## The inherited "professor" event slot names the opponent, not this archetype.

const BLOCKADE_EVERY := 3

var enemy_state: EnemyState
var _ordinary_since_charge := 0
var _reassembling := false
var opponents: Array[EnemyState] = []
var selected_slot := 0
var _active_slot := 0
var _slots: Array[Dictionary] = []


func _init(player: PlayerState, enemy: EnemyState, seed: int, school_rank: int = 1,
		question_rank: int = 2, stamina_stat: int = 1, allies: Array[EnemyState] = []) -> void:
	super(player, seed, school_rank, question_rank, stamina_stat)
	enemy_state = enemy
	player_hp = clampi(player.hp, 0, player_hp_max)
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
		if opponents.size() < 3 and ally != null and ally.hp > 0 and not opponents.has(ally):
			opponents.append(ally)
	for foe: EnemyState in opponents:
		_slots.append({"hp": foe.hp, "guard": false, "charge": false, "ordinary": 0, "rebuild": false})
	if is_group():
		last_message = "Три щитоносца преграждают проход." if opponents.size() == 3 else "Два щитоносца преграждают проход."
	event_log.assign([last_message])


func is_group() -> bool:
	return opponents.size() > 1


func hp_at(slot: int) -> int:
	if slot == _active_slot:
		return professor_hp
	return int(_slots[slot]["hp"])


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
		"ordinary": _ordinary_since_charge, "rebuild": _reassembling}
	_active_slot = slot
	var state := _slots[slot]
	enemy_state = opponents[slot]
	professor_hp = int(state["hp"])
	professor_hp_max = enemy_state.max_hp
	professor_guarding = bool(state["guard"])
	professor_charged = bool(state["charge"])
	_ordinary_since_charge = int(state["ordinary"])
	_reassembling = bool(state["rebuild"])


func _event(actor: String, kind: String, extra: Dictionary = {}) -> void:
	if is_group():
		extra = extra.duplicate()
		extra["enemy_slot"] = _active_slot
		extra["target_alive"] = professor_hp > 0
	super(actor, kind, extra)


func _enemy_turn(notes: Array[String]) -> void:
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
		if hp_at(selected_slot) <= 0:
			for slot in range(opponents.size()):
				if hp_at(slot) > 0:
					selected_slot = slot
					break
		_load_slot(selected_slot)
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
	if player_guarding:
		outcome = "block"
		raw = maxi(1, roundi(float(raw) * 0.42)) if charged else 0
	elif not charged and _physical_evaded(true):
		outcome = "dodge"
		raw = 0
	var damage := _damage(true, raw)
	_event("professor", kind, {"outcome": outcome, "damage": damage, "charged": charged})
	if outcome == "dodge":
		notes.append("Вы увернулись.")
	elif outcome == "block":
		notes.append("Таран прошёл сквозь блок: −%d здоровья." % damage if charged else "Блок остановил удар.")
	else:
		var label := "Таран: удар о стену" if charged else ("Удар мечом" if kind == "sword" else "Удар щитом")
		notes.append("%s: −%d здоровья." % [label, damage])


func _physical_attack(player_attacks: bool, charged: bool, notes: Array[String]) -> void:
	if not player_attacks:
		_enemy_weapon_attack("ram" if charged else _normal_attack_kind(), notes)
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
