class_name ProfessorDuel
extends RefCounted
## Rules for the optional, non-lethal outpost sparring match.
## All damage and resource changes stay in this instance. Animation/UI consume
## the resulting exchange events. The arena owns the monotonic clock and
## calls expire_question() once; rules resolve answers and timeouts identically.

enum Action { STRIKE, BLOCK, DODGE, REST, CAST, COUNTER }
enum Intent { BOOK, FORCE, WEAK_FORCE, REST }
enum Phase { CHOOSE, QUESTION, VICTORY, DEFEAT }

const QUESTION_MS := 10000
const EMERGENCY_QUESTION_MS := 13000
const FORCE_COST := 2
const STRIKE_COST := 2
const DODGE_COST := 3
const BOOK_COST := 2
const REST_AMOUNT := 5
const MAGIC_DODGE_CHANCE := 0.025
const MAX_LOG := 9

var phase: Phase = Phase.CHOOSE
var intent: Intent = Intent.BOOK
var round_number := 1
var player_hp: int
var player_hp_max: int
var player_stamina: int
var player_stamina_max: int
var player_calc: int
var player_calc_max: int
var professor_hp := 38
var professor_hp_max := 38
var professor_stamina := 11
var professor_stamina_max := 11
var professor_calc := 4
var professor_calc_max := 4
var question_prompt := ""
var question_duration_ms := 0
var question_options: Array[String] = []
var last_message := "Жульбэн берёт книгу поудобнее."
var event_log: Array[String] = []
var last_exchange: Array[Dictionary] = []
var weak_cast_used := false
var professor_weak_cast_used := false

var _strength: int
var _armor: int
var _agility: int
var _intellect: int
var _school_rank: int
var _question_rank: int
var _rng := RandomNumberGenerator.new()
var _quiz_rng := RandomNumberGenerator.new()
var _pending: Action = Action.CAST
var _pending_weak := false
var _answer_value := 0


func _init(player: PlayerState, seed: int, school_rank: int = 1, question_rank: int = 2,
		stamina_stat: int = 1) -> void:
	_strength = maxi(1, player.strength)
	_armor = maxi(0, player.defense)
	_agility = maxi(1, player.agility)
	_intellect = maxi(1, player.intellect)
	_school_rank = clampi(school_rank, 1, 50)
	_question_rank = clampi(question_rank, 1, 12)
	# Legacy PlayerState doesn't yet have a separate endurance field. The
	# sparring build can pass it independently, without repurposing agility.
	player_stamina_max = clampi(10 + 2 * maxi(1, stamina_stat) + roundi(_strength / 6.0), 12, 36)
	player_calc_max = clampi(2 * _intellect + 2 * _school_rank, 2, 24)
	player_hp_max = maxi(1, player.max_hp)
	# Sparring starts at full training health, then returns actual HP intact.
	player_hp = player_hp_max
	player_stamina = player_stamina_max
	player_calc = player_calc_max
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
			return intent == Intent.BOOK
		Action.DODGE:
			return intent != Intent.REST and player_stamina >= DODGE_COST
		Action.REST:
			return true
		Action.CAST:
			return player_calc >= FORCE_COST or (player_calc == 0 and not weak_cast_used)
		Action.COUNTER:
			return intent == Intent.FORCE
	return false


func choose(action: int) -> bool:
	if not can_choose(action):
		return false
	last_exchange.clear()
	if action == Action.CAST or action == Action.COUNTER:
		_pending = action as Action
		_pending_weak = action == Action.CAST and player_calc == 0
		_make_question()
		phase = Phase.QUESTION
		return true

	var notes: Array[String] = []
	match action:
		Action.STRIKE:
			var energy := _stamina_fraction()
			player_stamina -= STRIKE_COST
			var accuracy := clampf(0.75 + 0.19 * energy + 0.008 * (_agility - 3), 0.62, 0.97)
			if _rng.randf() < accuracy:
				var raw := maxi(2, roundi((_strength + 1) * lerpf(0.78, 1.0, energy)) - 1)
				var damage := _damage_professor(raw)
				_event("player", "strike", true, damage)
				notes.append("Ваш удар: −%d здоровья." % damage)
			else:
				_event("player", "strike", false)
				notes.append("Вы промахнулись.")
		Action.BLOCK:
			_event("player", "block", true)
		Action.DODGE:
			# Evasion uses energy available before paying, not after.
			_dodge_fraction = _stamina_fraction()
			player_stamina -= DODGE_COST
		Action.REST:
			var restored := mini(REST_AMOUNT, player_stamina_max - player_stamina)
			player_stamina += restored
			_event("player", "rest", true)
			notes.append("Вы переводите дух: +%d выносливости." % restored)
	_resolve_response(action, false, notes)
	return true


func answer(input: String) -> bool:
	if phase != Phase.QUESTION:
		return false
	# Invalid or empty UI input neither spends a charge nor stops the clock.
	var normalized := input.strip_edges().replace("−", "-")
	if normalized.length() > 8 or not normalized.is_valid_int():
		return false
	_resolve_question(normalized.to_int() == _answer_value, false)
	return true


func expire_question() -> bool:
	if phase != Phase.QUESTION:
		return false
	_resolve_question(false, true)
	return true


func _resolve_question(correct: bool, timed_out: bool) -> void:
	var notes: Array[String] = []
	var action := _pending
	if timed_out:
		notes.append("Время вышло.")
	if not correct:
		notes.append("Верный ответ: %d." % _answer_value)
	question_prompt = ""
	question_duration_ms = 0
	if action == Action.CAST:
		if _pending_weak:
			weak_cast_used = true
		else:
			player_calc -= FORCE_COST
		var kind := "weak_force" if _pending_weak else "force"
		# The professor may duck the unpowered spell in the normal way.
		# Full-strength magic is not ordinarily evaded.
		var evaded := false
		if correct and _pending_weak and professor_stamina >= DODGE_COST and _rng.randf() < 0.30:
			professor_stamina -= DODGE_COST
			evaded = true
		var damage := 0
		if correct and not evaded:
			var power := 4 + roundi(_intellect * 0.55) if _pending_weak else 13 + _intellect + _school_rank
			damage = _damage_professor(power)
			notes.append("Ваше заклинание: −%d здоровья." % damage)
		elif evaded:
			notes.append("Жульбэн увернулся от слабого толчка.")
		else:
			notes.append("Заклинание рассеялось.")
		_event("player", kind, correct and not evaded, damage, {
			"correct": correct, "knockback": damage > 0, "timed_out": timed_out,
		})
		if evaded:
			_event("professor", "dodge", true)
	elif action == Action.COUNTER:
		# Resolve the visual as the professor's spell followed by the counter.
		if correct:
			notes.append("Вы правильно рассчитали вектор и отразили толчок.")
		else:
			notes.append("Контрприём не сработал.")
	_resolve_response(action, correct, notes, timed_out)


var _dodge_fraction := 0.0


func dodge_chance() -> float:
	if intent == Intent.FORCE:
		return MAGIC_DODGE_CHANCE
	if intent == Intent.REST:
		return 0.0
	return _ordinary_dodge_chance(_stamina_fraction())


func _ordinary_dodge_chance(fraction: float) -> float:
	const PROFESSOR_SPEED := 3
	return clampf(lerpf(0.24, 0.66, fraction) + 0.035 * (_agility - PROFESSOR_SPEED), 0.12, 0.83)


func _stamina_fraction() -> float:
	return float(player_stamina) / float(player_stamina_max)


func _resolve_response(action: int, correct: bool, notes: Array[String], timed_out := false) -> void:
	if professor_hp <= 0:
		phase = Phase.VICTORY
		notes.append("Жульбэн опускает книгу. «Вот теперь можно и познакомиться».")
		_record(notes)
		return

	var avoided := false
	if action == Action.DODGE:
		var chance := MAGIC_DODGE_CHANCE if intent == Intent.FORCE else _ordinary_dodge_chance(_dodge_fraction)
		avoided = _rng.randf() < chance
		_event("player", "dodge", avoided)
		notes.append("Вы увернулись." if avoided else "Уклонение не удалось.")

	match intent:
		Intent.BOOK:
			professor_stamina -= BOOK_COST
			var blocked := action == Action.BLOCK
			var force := 9 + roundi(2.0 * float(professor_stamina + BOOK_COST) / professor_stamina_max)
			var damage := maxi(1, force - _armor)
			if blocked:
				# Armour and agility make the reduction better, not a second
				# independent chance roll; block should always be legible.
				var residual := clampf(0.55 - 0.025 * _armor - 0.02 * (_agility - 1), 0.21, 0.55)
				damage = maxi(1, roundi(damage * residual))
			damage = _damage_player(0 if avoided else damage)
			_event("professor", "book", not avoided, damage, {"blocked": blocked})
			if damage > 0:
				notes.append("Удар книгой%s: −%d здоровья." % [" по блоку" if blocked else "", damage])
		Intent.FORCE:
			professor_calc -= FORCE_COST
			var countered := action == Action.COUNTER and correct
			var damage := _damage_player(0 if avoided or countered else 13)
			_event("professor", "force", not avoided and not countered, damage,
				{"countered": countered, "knockback": damage > 0})
			if action == Action.COUNTER:
				_event("player", "counter", countered, 0, {"correct": correct, "timed_out": timed_out})
			if damage > 0:
				notes.append("Силовое заклинание: −%d здоровья." % damage)
		Intent.WEAK_FORCE:
			professor_weak_cast_used = true
			var damage := _damage_player(0 if avoided else 6)
			_event("professor", "weak_force", not avoided, damage, {"knockback": damage > 0})
			if damage > 0:
				notes.append("Слабый толчок: −%d здоровья." % damage)
		Intent.REST:
			professor_stamina = mini(professor_stamina_max, professor_stamina + REST_AMOUNT)
			_event("professor", "rest", true)
			notes.append("Жульбэн переводит дух.")
	if player_hp <= 0:
		phase = Phase.DEFEAT
		notes.append("Жульбэн прекращает спарринг. Здоровье в экспедиции не изменилось.")
	else:
		round_number += 1
		intent = _next_intent()
		phase = Phase.CHOOSE
	_record(notes)


func _next_intent() -> Intent:
	if professor_calc >= FORCE_COST and round_number % 2 == 0:
		return Intent.FORCE
	if professor_calc == 0 and not professor_weak_cast_used and round_number >= 5:
		return Intent.WEAK_FORCE
	if professor_stamina < BOOK_COST or (round_number > 5 and round_number % 4 == 2):
		return Intent.REST
	return Intent.BOOK


func _make_question() -> void:
	question_options.clear()
	question_duration_ms = EMERGENCY_QUESTION_MS if _pending_weak else QUESTION_MS
	if _pending_weak:
		_make_emergency_question()
	elif _question_rank <= 3:
		_make_basic_question()
	else:
		_make_advanced_question()
	question_prompt += " = ?"


func _make_basic_question() -> void:
	# The starter sparring match tests recognition under pressure, not
	# multi-step working memory. Keep the numbers small enough for mental math.
	var left := _quiz_rng.randi_range(10, 23 + 4 * _question_rank)
	var right := _quiz_rng.randi_range(2, 9)
	match _quiz_rng.randi_range(0, 2):
		0:
			question_prompt = "%d + %d" % [left, right]
			_answer_value = left + right
		1:
			question_prompt = "%d − %d" % [left, right]
			_answer_value = left - right
		_:
			var a := _quiz_rng.randi_range(2, 4 + _question_rank)
			var b := _quiz_rng.randi_range(2, 6 + _question_rank)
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


func _make_advanced_question() -> void:
	var boost := mini(_question_rank - 1, 5)
	var a := _quiz_rng.randi_range(5, 13 + boost)
	var b := _quiz_rng.randi_range(3, 8 + boost)
	var c := _quiz_rng.randi_range(4, 9)
	var d := _quiz_rng.randi_range(3, 8)
	if _question_rank == 4:
		question_prompt = "%d × %d + %d" % [a, b, c]
		_answer_value = a * b + c
		return
	match _quiz_rng.randi_range(0, 3):
		0:
			question_prompt = "%d × %d + %d × %d" % [a, b, c, d]
			_answer_value = a * b + c * d
		1:
			var reduction := _quiz_rng.randi_range(7, 26 + boost)
			question_prompt = "(%d + %d) × %d − %d" % [a, b, c, reduction]
			_answer_value = (a + b) * c - reduction
		2:
			question_prompt = "%d ÷ %d + %d × %d" % [a * b, b, c, d]
			_answer_value = a + c * d
		_:
			question_prompt = "%d − (%d + %d) × %d" % [a, b, c, d]
			_answer_value = a - (b + c) * d


func _damage_professor(amount: int) -> int:
	var damage := mini(professor_hp, maxi(amount, 0))
	professor_hp -= damage
	return damage


func _damage_player(amount: int) -> int:
	var damage := mini(player_hp, maxi(amount, 0))
	player_hp -= damage
	return damage


func _event(actor: String, kind: String, hit: bool, damage: int = 0, extra: Dictionary = {}) -> void:
	var data := {"actor": actor, "kind": kind, "hit": hit, "damage": damage}
	data.merge(extra)
	last_exchange.append(data)


func _record(notes: Array[String]) -> void:
	last_message = " ".join(notes)
	event_log.append(last_message)
	if event_log.size() > MAX_LOG:
		event_log.pop_front()
