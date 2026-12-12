class_name ProfessorDuel
extends RefCounted
## Rules for the optional, non-lethal outpost sparring match.
## One normal action per side, player first. A spell's original caster owns
## the interrupted turn until all of its legs resolve. Presentation consumes
## ordered snapshots and owns the real-time deadline, never the combat rules.

enum Action { STRIKE, BLOCK, CAST, DISPEL, REFLECT, ACCEPT }
enum Phase { CHOOSE, QUESTION, VICTORY, DEFEAT, REACTION }
enum EnemyAction { BOOK, HEAVY, GUARD, HEAL, PREPARE, CAST, REST }

const QUESTION_MS := 10000
const REACTION_MS := 8000
const REFLECT_MS := 4000
const EMERGENCY_QUESTION_MS := 13000
const FORCE_COST := 2
const DEFENSE_COST := 1
const MAX_REFLECTIONS := 8
const STANCE_EVASION_BONUS := PhysicalAttack.STANCE_EVASION
# Local to the sparring match; does not increase expedition resources.
const TRAINING_CALC := 10
const STRIKE_COST := 2
const BOOK_COST := 2
const CHARGED_BOOK_COST := 3
const DEFENSE_RECOVERY := 5
const REST_AMOUNT := 5 # NPC recovery only
const HEAL_AMOUNT := 10
const MAX_LOG := 9

var phase: Phase = Phase.CHOOSE
var round_number := 1
var player_hp: int
var player_hp_max: int
var wound_hp := 0
var _combat_inventory: FieldInventory
var player_stamina: int
var player_stamina_max: int
var player_calc: int
var player_calc_max: int
var professor_hp := 38
var professor_hp_max := 38
var professor_stamina := 11
var professor_stamina_max := 11
var professor_calc := TRAINING_CALC
var professor_calc_max := TRAINING_CALC

var question_prompt := ""
var question_duration_ms := 0
var question_options: Array[String] = []
var last_message := "Жульбэн берёт книгу поудобнее."
var event_log: Array[String] = []
var last_exchange: Array[Dictionary] = []
var weak_cast_used := false
var professor_weak_cast_used := false
var professor_charged := false
var player_guarding := false
var _defense_recovery_pending := false
var professor_guarding := false
var rally_hops := 0

var _strength: int
var _level: int
var _professor_strength := 10.0
var _professor_agility := 3.0
var _professor_level := 1
var _professor_armor := 0
var _professor_spell_damage := 13
var _physical_rng := RandomNumberGenerator.new()
var _armor: int
var _agility: int
var _intellect: int
var _school_rank: int
var _question_rank: int
var _rng := RandomNumberGenerator.new()
var _quiz_rng := RandomNumberGenerator.new()
var _pending_weak := false
var _answer_value := 0
var _spell_origin := ""
var _spell_id := 0
var _spell_power := 0
var _spell_weak := false
var _heal_charges := 1
var _learner: PlayerState
var _real_resources := false
var spell_tier := 1
var spell_family := "force"
var _spell_target := -1
var _cast_target := -1
var _cast_paid: Dictionary = {}
var _projectile_cost := FORCE_COST
var _resolved_impact := false


func _init(player: PlayerState, seed: int, school_rank: int = 1, question_rank: int = 2,
		stamina_stat: int = 1, combatant: BattleAlly = null) -> void:
	_learner = player
	_level = player.level
	_strength = maxi(1, player.strength)
	_armor = maxi(0, player.effective_defense())
	_agility = maxi(1, player.agility)
	_intellect = maxi(1, player.intellect)
	_school_rank = clampi(school_rank, 1, 50)
	_question_rank = clampi(question_rank, 1, 12)
	player_stamina_max = clampi(10 + 2 * maxi(1, stamina_stat) + roundi(_strength / 6.0), 12, 36)
	player_calc_max = maxi(TRAINING_CALC, player.knowledge.capacity(Knowledge.MATH, _intellect))
	player_hp_max = maxi(1, player.max_hp)
	player_hp = player_hp_max
	player_stamina = player_stamina_max
	player_calc = player_calc_max
	if combatant != null:
		_professor_strength = combatant.strength
		_professor_agility = combatant.agility
		_professor_level = combatant.level
		_professor_armor = combatant.armor
		_professor_spell_damage = combatant.spell_damage
		professor_hp_max = combatant.max_hp
		professor_hp = professor_hp_max
		professor_stamina_max = combatant.stamina_max
		professor_stamina = professor_stamina_max
		professor_calc_max = maxi(TRAINING_CALC, combatant.calc_max)
		professor_calc = professor_calc_max
	_physical_rng.seed = seed ^ 0x6da291
	_rng.seed = seed ^ 0x729bdc
	_quiz_rng.seed = seed ^ 0xcb814
	event_log.append(last_message)


func can_choose(action: int) -> bool:
	if phase != Phase.CHOOSE:
		return false
	match action:
		Action.STRIKE:
			return player_stamina >= STRIKE_COST
		Action.BLOCK:
			return true
		Action.CAST:
			return spell_can_prepare(spell_family, spell_tier) and (spell_family != "heal" or _can_heal_target(_spell_target))
	return false


func choose(action: int) -> bool:
	if not can_choose(action):
		return false
	last_exchange.clear()
	var notes: Array[String] = []
	player_guarding = false
	match action:
		Action.CAST:
			var weak := not _can_pay_spell()
			_cast_target = _spell_target
			_cast_paid.clear()
			if weak:
				weak_cast_used = true
			else:
				_cast_paid = selected_spell()["cost"].duplicate()
				if _real_resources:
					_learner.knowledge.spend(_cast_paid, _intellect)
					player_calc = _learner.knowledge.energy(Knowledge.MATH, _intellect)
				else:
					player_calc -= cast_cost()
			_open_question(weak)
			return true
		Action.STRIKE:
			_physical_attack(true, false, notes)
		Action.BLOCK:
			player_guarding = true
			_defense_recovery_pending = true
			_event("player", "guard")
			notes.append("Вы принимаете защитную стойку.")
	_enemy_turn(notes)
	_record(notes)
	return true


func enable_combat_medkits(inventory: FieldInventory) -> void:
	_combat_inventory = inventory


func combat_inventory_available() -> bool:
	# A live expedition match opts in; sparring never consumes field items.
	return _combat_inventory != null


func can_open_combat_inventory() -> bool:
	return combat_inventory_available() and phase == Phase.CHOOSE and player_hp > 0


func can_use_combat_medkit() -> bool:
	return can_open_combat_inventory() and (player_hp < player_hp_max or wound_hp > 0) \
		and int(_combat_inventory.bag.get("medkit", 0)) > 0


func use_combat_medkit() -> bool:
	if not can_use_combat_medkit() or not _combat_inventory.consume("medkit"):
		return false
	last_exchange.clear()
	player_guarding = false
	var restored := player_hp_max - player_hp
	var cured := wound_hp
	player_hp = player_hp_max
	wound_hp = 0
	_event("player", "medkit", {"amount": restored, "wounds_cured": cured, "wound_total": 0})
	var notes: Array[String] = ["Вы использовали полевую аптечку: +%d здоровья." % restored]
	if cured > 0:
		notes.append("Тяжёлые ранения сняты.")
	_enemy_turn(notes)
	_record(notes)
	return true


func answer(input: String, elapsed_ms: int = 0) -> bool:
	if phase != Phase.QUESTION and phase != Phase.REACTION:
		return false
	if elapsed_ms >= question_duration_ms:
		return expire_question()
	# Invalid input neither spends a charge nor stops the clock.
	var normalized := input.strip_edges().replace("−", "-")
	if normalized.length() > 8 or not normalized.is_valid_int():
		return false
	_resolve_question(normalized.to_int() == _answer_value, false, elapsed_ms)
	return true


func expire_question() -> bool:
	if phase != Phase.QUESTION and phase != Phase.REACTION:
		return false
	_resolve_question(false, true, question_duration_ms)
	return true


func _resolve_question(correct: bool, timed_out: bool, elapsed_ms: int) -> void:
	last_exchange.clear()
	var notes: Array[String] = []
	var incoming := phase == Phase.REACTION
	var duration := maxi(1, question_duration_ms)
	if timed_out:
		notes.append("Время вышло.")
	if not correct:
		notes.append("Верный ответ: %d." % _answer_value)
	question_prompt = ""
	question_duration_ms = 0
	if not incoming:
		if correct:
			var bounds: Vector2 = selected_spell()["bounds"] if not _pending_weak else Vector2(3, 8)
			var power := Knowledge.spell_damage(bounds, _learner.knowledge.combined_scale(_cast_paid) if _real_resources else Knowledge.scale(_player_school()),
				1.0 - float(elapsed_ms) / duration, _quiz_rng.randf())
			if not _pending_weak and _real_resources:
				_learner.knowledge.award_cast(_cast_paid, _intellect)
				player_calc_max = _learner.knowledge.capacity(Knowledge.MATH, _intellect)
			_train_player("cast")
			match spell_family:
				"heal": _apply_player_healing(_cast_target, power, notes)
				"starfall": _apply_starfall(power, notes)
				_: _start_spell("player", power, _pending_weak, notes)
		else:
			_event("player", "fizzle", {"weak": _pending_weak, "timed_out": timed_out})
			notes.append("Заклинание рассеялось. Мана и ход потрачены." if not _pending_weak else "Заклинание рассеялось.")
			_enemy_turn(notes)
	else:
		if not correct:
			_spell_hit("professor", notes, timed_out)
		elif elapsed_ms * 2 >= duration or rally_hops >= MAX_REFLECTIONS:
			var restored := _absorb_player()
			_train_player("absorb")
			_spell_event("professor", "dispel")
			notes.append("Вы поглотили снаряд: +%d Исчисления." % restored)
			_finish_spell(notes)
		else:
			_train_player("reflect")
			_spell_event("professor", "reflect")
			notes.append("Вы вернули снаряд Жульбэну.")
			rally_hops += 1
			_spell_leg("player", notes)
	_record(notes)


func _enemy_turn(notes: Array[String]) -> void:
	if _check_finished(notes):
		return
	# The shield lasted through the previous player attack and any ensuing rally.
	professor_guarding = false
	var action := _enemy_action()
	match action:
		EnemyAction.BOOK, EnemyAction.HEAVY:
			_physical_attack(false, action == EnemyAction.HEAVY, notes)
		EnemyAction.GUARD:
			professor_guarding = true
			_event("professor", "guard")
			notes.append("Жульбэн ставит щит.")
		EnemyAction.HEAL:
			var amount := mini(HEAL_AMOUNT, professor_hp_max - professor_hp)
			_heal_charges -= 1
			professor_hp += amount
			_event("professor", "heal", {"amount": amount})
			notes.append("Жульбэн восстанавливает %d здоровья." % amount)
		EnemyAction.PREPARE:
			professor_charged = true
			_event("professor", "charge")
			notes.append("Жульбэн готовит мощный удар.")
		EnemyAction.CAST:
			var weak := professor_calc < FORCE_COST
			if weak:
				professor_weak_cast_used = true
			else:
				professor_calc -= FORCE_COST
			_start_spell("professor", 6 if weak else _roll_npc_magic(_professor_spell_damage, _opponent_school()), weak, notes)
			return
		EnemyAction.REST:
			var amount := mini(REST_AMOUNT, professor_stamina_max - professor_stamina)
			professor_stamina += amount
			_event("professor", "rest", {"amount": amount})
			notes.append("Жульбэн переводит дух.")
	_finish_round(notes)


func _enemy_action() -> EnemyAction:
	if professor_charged:
		return EnemyAction.HEAVY
	if _heal_charges > 0 and professor_hp <= 9:
		return EnemyAction.HEAL
	if professor_stamina < BOOK_COST:
		# Switch to magic before giving up a turn to recover.
		return EnemyAction.CAST if professor_calc >= FORCE_COST else EnemyAction.REST

	var roll := _rng.randf()
	if professor_calc >= FORCE_COST:
		# Attack the open fighter directly; prefer magic against a physical block.
		var cast_odds := 0.66 if player_guarding else 0.44
		if roll < cast_odds:
			return EnemyAction.CAST
		if professor_stamina >= CHARGED_BOOK_COST and roll < cast_odds + (0.25 if player_guarding else 0.13):
			return EnemyAction.PREPARE
	else:
		if professor_calc == 0 and not professor_weak_cast_used and (player_guarding or professor_hp <= 16) and roll < 0.35:
			return EnemyAction.CAST
		if professor_stamina >= CHARGED_BOOK_COST and roll < (0.72 if player_guarding else 0.22):
			return EnemyAction.PREPARE
	# GUARD remains a supported combat action, but is not part of this sparring AI.
	return EnemyAction.BOOK


func _physical_attack(player_attacks: bool, charged: bool, notes: Array[String]) -> void:
	var actor := "player" if player_attacks else "professor"
	var kind := "strike" if player_attacks else "book"
	var blocked := professor_guarding if player_attacks else player_guarding
	var evaded := _weapon_evaded(not player_attacks, blocked)
	var source_energy := _physical_energy(player_attacks)
	if player_attacks:
		_spend_basic_strike()
	else:
		professor_stamina = maxi(0, professor_stamina - (CHARGED_BOOK_COST if charged else BOOK_COST))
		if charged:
			professor_charged = false

	var outcome := "dodge" if evaded else ("block" if blocked else "hit")
	var raw := 0
	if not evaded:
		var move := PhysicalAttack.Move.HEAVY if charged else (
			PhysicalAttack.Move.STRIKE if player_attacks else PhysicalAttack.Move.BOOK)
		var strength := float(_strength) if player_attacks else _opponent_strength()
		var level := _level if player_attacks else _opponent_level()
		var armor := _opponent_armor() if player_attacks else _armor
		raw = PhysicalAttack.mitigate(_roll_damage(strength, level, move, source_energy), armor, blocked, charged)
		if not player_attacks and blocked and raw > 0:
			raw = maxi(1, raw - roundi(_learner.knowledge.skill_bonus("block")))
	var damage := _damage(not player_attacks, raw)
	_event(actor, kind, {"outcome": outcome, "damage": damage, "charged": charged})
	if outcome == "dodge":
		notes.append("Жульбэн увернулся." if player_attacks else "Вы увернулись.")
	elif outcome == "block":
		if player_attacks:
			notes.append("Щит Жульбэна остановил удар.")
		elif damage > 0:
			notes.append("Мощный удар сквозь блок: −%d здоровья." % damage)
		else:
			notes.append("Блок остановил удар.")
	else:
		var label := "Ваш удар" if player_attacks else ("Мощный удар книгой" if charged else "Удар книгой")
		notes.append("%s: −%d здоровья." % [label, damage])


func _spend_basic_strike() -> void:
	player_stamina = maxi(0, player_stamina - STRIKE_COST)


func _roll_damage(strength: float, level: int, move: PhysicalAttack.Move, energy: float) -> int:
	return PhysicalAttack.damage_roll(PhysicalAttack.bounds(strength, level, move), energy, _physical_rng.randf())


func _weapon_evaded(target_is_player: bool, blocked: bool) -> bool:
	# A raised shield wall intercepts rather than dodges; the player's active
	# defensive stance is different and gives an evasion roll before the block.
	return (not blocked or target_is_player) and _physical_evaded(target_is_player)


func _physical_evaded(target_is_player: bool) -> bool:
	return _physical_rng.randf() < _physical_evasion_chance(target_is_player)


func _physical_evasion_chance(target_is_player: bool) -> float:
	var aim := _opponent_agility() if target_is_player else float(_agility) + _learner.knowledge.skill_bonus("strike")
	var evasion := float(_agility) + _learner.knowledge.skill_bonus("dodge") if target_is_player else _opponent_agility()
	return 1.0 - PhysicalAttack.hit_chance(aim, evasion, _physical_energy(not target_is_player),
		_physical_energy(target_is_player), target_is_player and player_guarding)


func _physical_energy(is_player: bool) -> float:
	return PhysicalAttack.freshness(player_stamina, player_stamina_max) if is_player else (
		PhysicalAttack.freshness(professor_stamina, professor_stamina_max))


func _opponent_strength() -> float:
	return _professor_strength


func _opponent_agility() -> float:
	return _professor_agility


func _opponent_level() -> int:
	return _professor_level


func _opponent_armor() -> int:
	return _professor_armor


func _start_spell(source: String, power: int, weak: bool, notes: Array[String]) -> void:
	_spell_id += 1
	_spell_origin = source
	_spell_power = power
	_projectile_cost = 0 if weak else int(_cast_paid.get(Knowledge.MATH, FORCE_COST)) if source == "player" else FORCE_COST
	_spell_weak = weak
	rally_hops = 0
	_spell_leg(source, notes)


func _spell_leg(source: String, notes: Array[String]) -> void:
	if source == "professor":
		_open_reaction()
		_spell_event(source, "pending")
		notes.append("Снаряд летит к вам.")
		return

	var defense := _enemy_spell_defense()
	if defense in [Action.DISPEL, Action.REFLECT] and _enemy_defense_success(defense):
		if defense == Action.REFLECT and rally_hops < MAX_REFLECTIONS:
			_spell_event(source, "reflect")
			notes.append("Противник вернул снаряд.")
			rally_hops += 1
			_spell_leg("professor", notes)
		else:
			professor_calc = mini(professor_calc_max, professor_calc + _absorb_value())
			_spell_event(source, "dispel")
			notes.append("Противник поглотил снаряд.")
			_finish_spell(notes)
		return
	_spell_hit(source, notes)

func _enemy_spell_defense() -> Action:
	var roll := _rng.randf()
	if roll < (0.48 if player_calc < DEFENSE_COST else 0.36):
		return Action.REFLECT
	if roll < 0.79:
		return Action.DISPEL
	return Action.ACCEPT


func _enemy_defense_success(action: Action) -> bool:
	# Return is harder than breaking the formula for both combatants.
	var odds := 0.68 if action == Action.REFLECT else 0.87
	if _spell_weak:
		odds += 0.08
	return _rng.randf() < clampf(odds * Knowledge.reaction_ms(_player_school(), _opponent_school(), rally_hops) / REACTION_MS, 0.1, 0.96)


func _spell_hit(source: String, notes: Array[String], timed_out := false) -> void:
	var damage := _damage(source == "professor", _spell_power)
	_spell_event(source, "hit", damage, timed_out)
	var label := "Магия Жульбэна" if source == "professor" else "Ваше заклинание"
	notes.append("%s: −%d здоровья." % [label, damage])
	_finish_spell(notes)


func _spell_event(source: String, outcome: String, damage := 0, timed_out := false) -> void:
	_event(source, "spell", {"damage": damage, "outcome": outcome, "weak": _spell_weak,
		"hops": rally_hops, "spell_id": _spell_id, "timed_out": timed_out,
		"target": "player" if source == "professor" else "professor"})


func _finish_spell(notes: Array[String]) -> void:
	var origin := _spell_origin
	_spell_origin = ""
	# A rally takes no extra normal turns, regardless of who lands the hit.
	if origin == "player":
		_enemy_turn(notes)
	else:
		_finish_round(notes)


func _finish_defense(notes: Array[String]) -> void:
	if not _defense_recovery_pending:
		return
	_defense_recovery_pending = false
	if player_hp <= 0:
		return
	# Recover after the exchange, so exhausted fighters cannot spend
	# stamina on stopping a ram before they actually catch their breath.
	var restored := mini(DEFENSE_RECOVERY, player_stamina_max - player_stamina)
	if restored > 0:
		player_stamina += restored
		if not last_exchange.is_empty():
			last_exchange[-1]["defense_recovery"] = restored
			last_exchange[-1]["stamina_after_defense"] = player_stamina
		notes.append("+%d выносливости в защите." % restored)


func _finish_round(notes: Array[String]) -> void:
	player_guarding = false
	_finish_defense(notes)
	if _check_finished(notes):
		return
	round_number += 1
	phase = Phase.CHOOSE


func _check_finished(notes: Array[String]) -> bool:
	if professor_hp <= 0:
		phase = Phase.VICTORY
		notes.append("Жульбэн опускает книгу. Спарринг выигран.")
	elif player_hp <= 0:
		phase = Phase.DEFEAT
		notes.append("Жульбэн останавливает спарринг. Здоровье экспедиции не изменилось.")
	else:
		return false
	player_guarding = false
	return true


func _open_question(weak: bool) -> void:
	_pending_weak = weak
	phase = Phase.QUESTION
	question_options.clear()
	if weak:
		question_duration_ms = EMERGENCY_QUESTION_MS
		_make_emergency_question()
	else:
		question_duration_ms = QUESTION_MS
		var required: int = selected_spell()["requires"][Knowledge.MATH]
		var rank := Knowledge.test_rank(required, _player_school(), _question_rank)
		var task := StudyProblem.generate(_quiz_rng, rank, false)
		question_prompt = task.prompt
		_answer_value = task.numerator
		return
	question_prompt += " = ?"


func _open_reaction() -> void:
	phase = Phase.REACTION
	question_options.clear()
	question_duration_ms = Knowledge.reaction_ms(_opponent_school(), _player_school(), rally_hops)
	# Both timing bands use the same single mental-math task.
	_make_basic_question()
	question_prompt += " = ?"


func _make_basic_question() -> void:
	# The starter sparring match tests recognition under pressure, not
	# multi-step working memory. Keep the numbers small enough for mental math.
	var rank := mini(_question_rank, 3)
	var left := _quiz_rng.randi_range(10, 23 + 4 * rank)
	var right := _quiz_rng.randi_range(2, 9)
	match _quiz_rng.randi_range(0, 2):
		0:
			question_prompt = "%d + %d" % [left, right]
			_answer_value = left + right
		1:
			question_prompt = "%d − %d" % [left, right]
			_answer_value = left - right
		_:
			var a := _quiz_rng.randi_range(2, 4 + rank)
			var b := _quiz_rng.randi_range(2, 6 + rank)
			question_prompt = "%d × %d" % [a, b]
			_answer_value = a * b


func _make_emergency_question() -> void:
	# A last cast without energy costs an extra operation, never algebra.
	var boost := mini(maxi(_question_rank - 3, 0), 5)
	var a := _quiz_rng.randi_range(3, 7 + boost)
	var b := _quiz_rng.randi_range(2, 6 + boost)
	var c := _quiz_rng.randi_range(2, 4 + boost)
	if _quiz_rng.randi_range(0, 1) == 0:
		question_prompt = "(%d + %d) × %d" % [a, b, c]
		_answer_value = (a + b) * c
	else:
		question_prompt = "%d × %d + %d" % [a, c, b]
		_answer_value = a * c + b


func _damage(target_is_player: bool, amount: int) -> int:
	_resolved_impact = Knowledge.powerful(amount, player_hp_max if target_is_player else professor_hp_max)
	if target_is_player:
		var applied := mini(player_hp, maxi(amount, 0))
		player_hp -= applied
		return applied
	var applied := mini(professor_hp, maxi(amount, 0))
	professor_hp -= applied
	return applied


func _event(actor: String, kind: String, extra: Dictionary = {}) -> void:
	var data := {
		"actor": actor, "kind": kind, "damage": 0, "round": round_number,
		"player_hp": player_hp, "professor_hp": professor_hp,
		"player_stamina": player_stamina, "professor_stamina": professor_stamina,
		"player_calc": player_calc, "professor_calc": professor_calc,
		"player_guarding": player_guarding, "professor_guarding": professor_guarding,
		"professor_charged": professor_charged,
	}
	data.merge(extra, true)
	data["powerful"] = int(data["damage"]) > 0 and _resolved_impact
	if actor == "player" and kind == "strike" and int(data["damage"]) > 0:
		_train_player("strike")
	elif actor == "professor" and kind in ["sword", "shield_bash", "ram", "book", "slam", "sweep", "bite", "arm_throw", "captain_sweep"] and data.get("target", "player") == "player" and int(data.get("target_slot", -1)) == -1:
		if data.get("outcome") == "dodge":
			_train_player("dodge")
		elif data.get("outcome") == "block" and not data.get("ward_breaks", {}).has(-1):
			_train_player("block")
	last_exchange.append(data)


func _record(notes: Array[String]) -> void:
	if notes.is_empty():
		return
	last_message = " ".join(notes)
	event_log.append(last_message)
	if event_log.size() > MAX_LOG:
		event_log.pop_front()


func selected_spell() -> Dictionary:
	return Knowledge.spell(spell_family, spell_tier)

func cast_cost() -> int:
	return int(selected_spell()["cost"].get(Knowledge.MATH, 0))

func _can_pay_spell() -> bool:
	return _learner.knowledge.afford(selected_spell()["cost"], _intellect) if _real_resources else player_calc >= cast_cost()

func spell_can_prepare(id: String, tier: int) -> bool:
	var spec := Knowledge.spell(id, tier)
	if spec.is_empty():
		return false
	return (_learner.knowledge.afford(spec["cost"], _intellect) if _real_resources
		else player_calc >= int(spec["cost"].get(Knowledge.MATH, 0))) 		or (id == "force" and player_calc < FORCE_COST and not weak_cast_used)

func select_spell(tier: int) -> void:
	select_spell_family(spell_family, clampi(tier, 1, 3))

func select_spell_family(id: String, tier: int, save_preference := false) -> bool:
	if phase != Phase.CHOOSE or Knowledge.spell(id, tier).is_empty():
		return false
	spell_family = id
	spell_tier = tier
	_spell_target = -1
	if save_preference:
		_learner.knowledge.set_quick_spell(id, tier)
	return true

func player_school_rank(school: String) -> int:
	return _player_school() if school == Knowledge.MATH else _learner.knowledge.rank(school)

func select_healing_target(slot: int) -> bool:
	if phase != Phase.CHOOSE or spell_family != "heal" or not _can_heal_target(slot):
		return false
	_spell_target = slot
	return true

func healing_targets() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if player_hp > 0:
		rows.append({"slot": -1, "title": "Путник (вы)", "hp": player_hp, "cap": maxi(1, player_hp_max - wound_hp), "side": "self"})
	if professor_hp > 0:
		rows.append({"slot": 0, "title": "Жульбэн", "hp": professor_hp, "cap": professor_hp_max, "side": "enemy"})
	return rows

func _can_heal_target(slot: int) -> bool:
	for target in healing_targets():
		if int(target["slot"]) == slot:
			return true
	return false

func _apply_player_healing(slot: int, power: int, notes: Array[String]) -> void:
	var amount := 0
	if slot == -1 and player_hp > 0:
		amount = clampi(maxi(1, player_hp_max - wound_hp) - player_hp, 0, power)
		player_hp += amount
	elif slot == 0 and professor_hp > 0:
		amount = clampi(professor_hp_max - professor_hp, 0, power)
		professor_hp += amount
	_emit_player_healing(slot, amount, notes)

func _emit_player_healing(slot: int, amount: int, notes: Array[String]) -> void:
	_resolved_impact = false
	_event("player", "green_whorl", {"target_slot": slot, "amount": amount})
	notes.append("Зелёный виток: +%d здоровья." % amount if amount > 0 else "Зелёный виток: цель уже здорова.")
	_enemy_turn(notes)

func _apply_starfall(power: int, notes: Array[String]) -> void:
	var impacts: Array[Dictionary] = []
	if professor_hp > 0:
		var damage := _damage(false, power)
		var interrupted := professor_charged and damage > 0
		if interrupted:
			professor_charged = false
			professor_guarding = false
		impacts.append({"slot": 0, "damage": damage, "hp": professor_hp,
			"powerful": Knowledge.powerful(power, professor_hp_max), "target_alive": professor_hp > 0, "interrupted": interrupted})
	_emit_starfall(impacts, notes)

func _emit_starfall(impacts: Array[Dictionary], notes: Array[String]) -> void:
	_resolved_impact = false
	_event("player", "starfall", {"impacts": impacts})
	notes.append("Звездопад: целей поражено %d." % impacts.size())
	_enemy_turn(notes)

func use_expedition_mana() -> void:
	_real_resources = true
	_question_rank = _learner.knowledge.difficulty
	player_calc_max = _learner.knowledge.capacity(Knowledge.MATH, _intellect)
	player_calc = _learner.knowledge.energy(Knowledge.MATH, _intellect)
	select_spell_family(_learner.knowledge.quick_spell_id, _learner.knowledge.quick_spell_tier)

func player_calc_total() -> int:
	return _learner.knowledge.total_capacity(Knowledge.MATH, _intellect) if _real_resources else player_calc_max

func _sync_player_mana() -> void:
	if _real_resources:
		_learner.knowledge.set_energy(Knowledge.MATH, player_calc, _intellect)

func _train_player(skill: String) -> void:
	if _real_resources:
		_learner.knowledge.train_skill(skill)

func _player_school() -> int:
	return _learner.knowledge.rank(Knowledge.MATH) if _real_resources else maxi(_school_rank, _learner.knowledge.rank(Knowledge.MATH))

func _opponent_school() -> int:
	return 3 + maxi(0, _professor_level - 1)

func _roll_npc_magic(nominal: int, school_rank: int) -> int:
	# NPCs use the same timing damage model; competence simulates their answer.
	return Knowledge.spell_damage(Vector2(maxi(1, nominal - 5), nominal + 2), Knowledge.scale(school_rank),
		_quiz_rng.randf_range(0.35, 0.85), _quiz_rng.randf())

func _absorb_value() -> int:
	return 0 if _projectile_cost <= 0 else maxi(1, roundi(_projectile_cost * 0.4))

func _absorb_player() -> int:
	var old := player_calc
	player_calc = mini(player_calc_max, player_calc + _absorb_value())
	_sync_player_mana()
	return player_calc - old
