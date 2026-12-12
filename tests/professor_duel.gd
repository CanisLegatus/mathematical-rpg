extends SceneTree

const BALANCE: GameBalance = preload("res://data/balance.tres")
const A = ProfessorDuel.Action
const E = ProfessorDuel.EnemyAction
const P = ProfessorDuel.Phase

class ScriptedDuel extends ProfessorDuel:
	var enemy_queue: Array[int] = []
	var defense_queue: Array[int] = []
	var enemy_turns := 0
	var defense_does_succeed := true
	var player_dodges := false
	var enemy_dodges := false
	var dodge_calls := 0

	func _enemy_action() -> EnemyAction:
		enemy_turns += 1
		return (enemy_queue.pop_front() as EnemyAction) if not enemy_queue.is_empty() else EnemyAction.BOOK

	func _enemy_spell_defense() -> Action:
		return (defense_queue.pop_front() as Action) if not defense_queue.is_empty() else Action.ACCEPT

	func _enemy_defense_success(_action: Action) -> bool:
		return defense_does_succeed

	func _physical_evaded(target_is_player: bool) -> bool:
		dodge_calls += 1
		return player_dodges if target_is_player else enemy_dodges

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_training_pools_and_pressure()
	_turns_and_physical()
	_player_rally()
	_enemy_rally()
	_reaction_boundaries()
	_guard_recovery()
	_timeout_and_defeat()
	_question_math()
	_live_ai()
	if _failures == 0:
		print("PROFESSOR_DUEL_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _fixture(enemy: Array = [], defenses: Array = [], seed := 42, rank := 2) -> ScriptedDuel:
	var duel := ScriptedDuel.new(PlayerState.new(BALANCE), seed, 1, rank)
	duel.enemy_queue.assign(enemy)
	duel.defense_queue.assign(defenses)
	# Fixed small reserves isolate exhaustion and price boundaries in these fixtures.
	duel.player_calc = 4
	duel.player_calc_max = 4
	duel.professor_calc = 4
	duel.professor_calc_max = 4
	return duel


func _training_pools_and_pressure() -> void:
	var book := 0
	var cast := 0
	var prepare := 0
	for seed in range(512):
		var duel := ProfessorDuel.new(PlayerState.new(BALANCE), seed)
		_check(duel.player_calc == duel.player_calc_max and duel.player_calc >= 10 and duel.professor_calc == 10,
			"Both fighters start a fresh training match with at least ten calculations")
		# Similar state to after the player landed a hit: do not waste a turn shielding.
		duel.professor_hp -= 5
		match duel._enemy_action():
			E.BOOK: book += 1
			E.CAST: cast += 1
			E.PREPARE: prepare += 1
			_: _check(false, "An active and healthy Zhulben does not select a passive turn")
	_check(book > 120 and cast > 120 and prepare > 20 and book + cast >= 400,
		"Immediate attacks are the clear majority, with some heavy preparation")
	print("RALLY_PRESSURE book=%d cast=%d prepare=%d" % [book, cast, prepare])


func _solve(duel: ProfessorDuel, elapsed_ms := 0) -> bool:
	return duel.answer("  %d  " % duel._answer_value, elapsed_ms)


func _event(duel: ProfessorDuel, i: int, kind: String, actor: String, outcome := "") -> bool:
	if i >= duel.last_exchange.size():
		return false
	var at := duel.last_exchange[i]
	return at["kind"] == kind and at["actor"] == actor and (outcome.is_empty() or at.get("outcome") == outcome)


func _turns_and_physical() -> void:
	var duel := _fixture([E.BOOK, E.GUARD, E.PREPARE, E.HEAVY, E.HEAL, E.BOOK])
	var hp := duel.player_hp
	duel.player_dodges = true
	duel.enemy_dodges = true
	_check(duel.choose(A.STRIKE) and _event(duel, 0, "strike", "player", "dodge")
		and _event(duel, 1, "book", "professor", "dodge") and duel.dodge_calls == 2, "Both physical attacks auto-roll evasion without a button")
	_check(duel.player_hp == hp and duel.professor_hp == duel.professor_hp_max
		and duel.player_stamina == duel.player_stamina_max - ProfessorDuel.STRIKE_COST
		and duel.round_number == 2 and duel.phase == P.CHOOSE, "One turn per actor, evasion spends no separate turn or stamina")

	_check(duel.choose(A.BLOCK) and _event(duel, 0, "guard", "player") and _event(duel, 1, "guard", "professor")
		and duel.professor_guarding, "Enemy shield is an entire normal turn")
	duel.enemy_dodges = false
	var rolls := duel.dodge_calls
	_check(duel.choose(A.STRIKE) and _event(duel, 0, "strike", "player", "block")
		and duel.last_exchange[0]["damage"] == 0 and duel.dodge_calls == rolls,
		"Shield stops a regular hit without also rolling dodge")
	_check(_event(duel, 1, "charge", "professor") and duel.professor_charged and not duel.professor_guarding,
		"Preparation is a separate turn and does not inherit the previous shield")
	duel.player_dodges = false
	_check(duel.choose(A.BLOCK) and _event(duel, 0, "guard", "player")
		and _event(duel, 1, "book", "professor", "block") and duel.last_exchange[1]["charged"],
		"Block spends the player's turn and intercepts the charged hit")
	_check(duel.last_exchange[1]["damage"] > 0 and duel.last_exchange[1]["damage"] < 12
		and duel.player_hp == hp - int(duel.last_exchange[1]["damage"]) and not duel.professor_charged,
		"Charged damage penetrates at reduced strength if not dodged")
	duel.professor_hp = 8
	_check(duel.choose(A.BLOCK) and _event(duel, 1, "heal", "professor")
		and duel.professor_hp == 18 and duel._heal_charges == 0, "Healing restores a fixed amount on its own turn and spends the single dose")
	hp = duel.player_hp
	rolls = duel.dodge_calls
	_check(duel.choose(A.BLOCK) and _event(duel, 1, "book", "professor", "block")
		and duel.player_hp == hp and duel.dodge_calls == rolls + 1 and not duel.player_guarding,
		"Normal physical deals zero through a block; that block expires when the next turn begins")

	var agile := _fixture([E.BOOK])
	var passive_odds := agile._physical_evasion_chance(true)
	agile.player_guarding = true
	_check(is_equal_approx(agile._physical_evasion_chance(true), passive_odds + ProfessorDuel.STANCE_EVASION_BONUS),
		"Active stance improves evasion odds until the next player turn")
	agile.player_dodges = true
	_check(agile.choose(A.BLOCK) and _event(agile, 1, "book", "professor", "dodge")
		and agile.player_hp == agile.player_hp_max, "Stance first rolls for evasion, then falls back to mitigation")

	var expired := _fixture([E.BOOK, E.BOOK])
	expired.choose(A.BLOCK)
	expired.choose(A.STRIKE)
	_check(_event(expired, 1, "book", "professor", "hit") and expired.player_hp < expired.player_hp_max,
		"Skipping block next turn no longer protects the player")


func _player_rally() -> void:
	var duel := _fixture([E.BOOK], [A.REFLECT, A.REFLECT])
	duel.player_calc = 6
	duel.player_calc_max = 6
	_check(duel.choose(A.CAST) and duel.phase == P.QUESTION and duel.last_exchange.is_empty()
		and duel.question_duration_ms == 10000 and duel.player_calc == 4 and duel.enemy_turns == 0,
		"Charging opens a timed question but never releases the spell before the answer")
	_check(not duel.answer("hello") and duel.player_calc == 4 and not duel.can_choose(A.BLOCK),
		"Invalid input neither pays a second time nor interrupts the committed cast")
	_check(_solve(duel) and duel.phase == P.REACTION and duel.enemy_turns == 0
		and _event(duel, 0, "spell", "player", "reflect") and _event(duel, 1, "spell", "professor", "pending")
		and duel.last_exchange[0]["hops"] == 0 and duel.last_exchange[1]["hops"] == 1
		and duel.player_calc == 4 and duel.professor_calc == 4,
		"Professor can reflect a charged cast immediately as a reaction, not as his normal turn")
	var spell_id: int = duel.last_exchange[0]["spell_id"]
	_check(not duel.choose(A.REFLECT) and not duel.choose(A.DISPEL) and not duel.choose(A.ACCEPT)
		and duel.phase == P.REACTION and duel.question_duration_ms == Knowledge.reaction_ms(3, 1, 1)
		and _operation_count(duel.question_prompt) == 1,
		"The pending leg opens one timed task immediately; there is no defense menu")
	_check(_solve(duel) and _event(duel, 0, "spell", "professor", "reflect")
		and _event(duel, 1, "spell", "player", "reflect") and _event(duel, 2, "spell", "professor", "pending")
		and duel.last_exchange[0]["hops"] == 1 and duel.last_exchange[1]["hops"] == 2
		and duel.last_exchange[2]["hops"] == 3 and duel.last_exchange[2]["spell_id"] == spell_id
		and duel.professor_calc == 4 and duel.player_calc == 4 and duel.enemy_turns == 0,
		"Ping-pong can return several times, maintaining the same spell without taxing reaction mana")
	_check(_solve(duel, ceili(duel.question_duration_ms / 2.0)) and _event(duel, 0, "spell", "professor", "dispel")
		and _event(duel, 1, "book", "professor") and duel.enemy_turns == 1 and duel.round_number == 2,
		"Dispel ends the rally and the professor takes exactly one normal reply to an originally player-cast spell")
	_check(duel.last_exchange[0]["damage"] == 0 and duel.player_calc == 5 and duel.professor_hp == duel.professor_hp_max,
		"No retained spell damage, independent of the following book strike")

	var double_cast := _fixture([E.CAST], [A.DISPEL])
	double_cast.choose(A.CAST)
	_solve(double_cast)
	_check(_event(double_cast, 0, "spell", "player", "dispel") and _event(double_cast, 1, "spell", "professor", "pending")
		and double_cast.last_exchange[1]["hops"] == 0
		and double_cast.last_exchange[0]["spell_id"] != double_cast.last_exchange[1]["spell_id"],
		"An actual subsequent enemy cast is distinguishable from a reflection")
	var attempted := _fixture([E.BOOK], [A.REFLECT])
	attempted.defense_does_succeed = false
	attempted.choose(A.CAST)
	_solve(attempted)
	_check(_event(attempted, 0, "spell", "player", "hit") and attempted.professor_calc == 4
		and attempted.last_exchange[0]["damage"] > 0, "Failed AI defense lands the hit without retroactively charging a reaction")


func _enemy_rally() -> void:
	var duel := _fixture([E.CAST], [A.REFLECT, A.DISPEL])
	_check(duel.choose(A.BLOCK) and _event(duel, 0, "guard", "player") and _event(duel, 1, "spell", "professor", "pending")
		and duel.player_guarding and duel.professor_calc == 2 and duel.phase == P.REACTION
		and not duel.can_choose(A.STRIKE), "Active ordinary block never disables defense against magic")
	_check(_solve(duel) and duel.phase == P.REACTION
		and _event(duel, 0, "spell", "professor", "reflect") and _event(duel, 1, "spell", "player", "reflect")
		and duel.enemy_turns == 1, "Professor can reflect again without using an extra normal turn")
	_check(_solve(duel) and _event(duel, 1, "spell", "player", "dispel")
		and duel.phase == P.CHOOSE and duel.round_number == 2 and duel.enemy_turns == 1
		and duel.professor_calc == 3 and duel.player_calc == 4 and not duel.player_guarding,
		"NPC has the option to dispel a later reflected leg; enemy-origin rally ends directly at next player turn")

	var exhausted := _fixture([E.CAST])
	exhausted.player_calc = 0
	_check(exhausted.choose(A.BLOCK) and exhausted.phase == P.REACTION, "Zero mana still allows a reaction")
	_check(_solve(exhausted, ceili(exhausted.question_duration_ms / 2.0)) and exhausted.player_calc == 1
		and exhausted.player_hp == exhausted.player_hp_max, "Absorption restores a share of the incoming mana")

func _reaction_boundaries() -> void:
	for case in [[0, "reflect"], [1, "reflect"], [2, "dispel"], [3, "dispel"], [4, "hit"], [5, "hit"]]:
		var duel := _fixture([E.CAST], [], 42, 12)
		var hp := duel.player_hp
		duel.choose(A.BLOCK)
		var duration := duel.question_duration_ms
		var half := ceili(duration / 2.0)
		_check(duel.phase == P.REACTION and _operation_count(duel.question_prompt) == 1
			and duration == Knowledge.reaction_ms(3, 1, 0), "Incoming window uses relative mastery, not educational difficulty")
		_check(not duel.answer("not a number", 1000) and duel.phase == P.REACTION and duel.player_calc == 4,
			"Invalid early input doesn't spend energy or interrupt the projectile")
		var times := [0, half - 1, half, duration - 1, duration, duration + 1]
		var elapsed_ms: int = times[int(case[0])]
		var expected := str(case[1])
		_check(_solve(duel, elapsed_ms) and _event(duel, 0, "spell", "professor", expected)
			and duel.player_calc == 4 and duel.last_exchange[0]["timed_out"] == (elapsed_ms >= duration),
			"Timing boundaries resolve once: %d → %s" % [elapsed_ms, expected])
		_check(duel.player_hp == (hp - duel._spell_power if expected == "hit" else hp)
			and duel.round_number == 2 and duel.enemy_turns == 1,
			"Reaction outcome never inserts an extra normal turn")


func _guard_recovery() -> void:
	var duel := _fixture([E.BOOK, E.CAST])
	duel.player_stamina -= 8
	var stamina := duel.player_stamina
	var hp := duel.player_hp
	_check(duel.choose(A.BLOCK) and _event(duel, 0, "guard", "player")
		and _event(duel, 1, "book", "professor", "block") and not duel.player_guarding
		and duel.player_hp == hp and duel.player_stamina == stamina + 5
		and duel.last_exchange[-1].defense_recovery == 5 and duel.enemy_turns == 1,
		"One action guards and restores stamina only after the opposing action")
	_check(duel.choose(A.BLOCK) and duel.phase == P.REACTION and _event(duel, 1, "spell", "professor", "pending")
		and duel.player_stamina == stamina + 5, "A magic response pauses guard recovery until it resolves")
	_check(duel.expire_question() and duel.phase == P.CHOOSE and duel.player_stamina == duel.player_stamina_max
		and duel.last_exchange[-1].defense_recovery == 3 and duel.enemy_turns == 2,
		"Reaction timeout is still timed, then the same defense restores only to cap")


func _timeout_and_defeat() -> void:
	for timeout in [false, true]:
		var failed := _fixture([E.CAST])
		failed.choose(A.BLOCK)
		var hp := failed.player_hp
		var mana := failed.player_calc
		var applied := failed.expire_question() if timeout else failed.answer(str(failed._answer_value + 1))
		_check(applied and _event(failed, 0, "spell", "professor", "hit") and failed.last_exchange[0]["timed_out"] == timeout
			and failed.player_hp == hp - failed._spell_power and failed.player_calc == mana
			and not failed.expire_question() and not _solve(failed),
			"Wrong or expired defense lands the original spell once")
	var late := _fixture([E.BOOK])
	late.choose(A.CAST)
	_check(late.expire_question() and _event(late, 0, "fizzle", "player")
		and _event(late, 1, "book", "professor") and late.player_calc == 2 and late.enemy_turns == 1,
		"Timed out cast spends magic and the professor still takes his one normal turn")
	var emergency := _fixture([E.BOOK])
	emergency.player_calc = 0
	emergency.choose(A.CAST)
	_check(emergency.expire_question() and emergency.weak_cast_used and not emergency.can_choose(A.CAST),
		"Emergency cast is single-use even when mistimed")
	var win := _fixture([E.CAST])
	win.professor_hp = 1
	win.choose(A.CAST)
	_check(_solve(win) and win.phase == P.VICTORY and win.enemy_turns == 0 and not win.choose(A.BLOCK),
		"A lethal training hit ends immediately without retaliation")
	var hero := PlayerState.new(BALANCE)
	hero.hp = 5
	var loss := ScriptedDuel.new(hero, 42)
	loss.player_hp = 1
	loss.choose(A.STRIKE)
	_check(loss.phase == P.DEFEAT and hero.hp == 5 and not loss.choose(A.BLOCK), "Defeat is non-lethal to expedition and locks further play")


func _question_math() -> void:
	var starter_formulas: Dictionary = {}
	var starter_operations: Dictionary = {}
	var negatives := 0
	for seed in range(1024):
		var duel := _fixture([E.CAST] if seed % 2 else [E.BOOK], [], seed)
		var reacting := seed % 2 != 0
		_check(duel.choose(A.BLOCK if reacting else A.CAST)
			and duel.phase == (P.REACTION if reacting else P.QUESTION),
			"Starter question reachable through a real action")
		var formula := duel.question_prompt.trim_suffix(" = ?")
		var fields := formula.split(" ")
		var expected := _evaluate(formula)
		_check(expected == duel._answer_value and duel.question_duration_ms == (Knowledge.reaction_ms(3, 1, 0) if reacting else 10000)
			and duel.question_options.is_empty(),
			"Starter and reaction tasks have independently verified open answers")
		if reacting and fields.size() == 3:
			starter_operations[fields[1]] = true
		starter_formulas[formula] = true
		_check(_solve(duel), "Generated answer is accepted as typed input")
		var emergency := _fixture([E.BOOK], [], seed)
		emergency.player_calc = 0
		emergency.choose(A.CAST)
		var harder := emergency.question_prompt.trim_suffix(" = ?")
		_check(_operation_count(harder) == 2 and emergency.question_duration_ms == 13000
			and _evaluate(harder) == emergency._answer_value and emergency._answer_value <= 52,
			"Emergency questions remain two small operations")
	for rank in [1, 3, 4, 5, 8, 12]:
		for seed in range(96):
			var duel := _fixture([E.CAST], [], seed, rank)
			duel.choose(A.CAST)
			var formula := duel.question_prompt.trim_suffix(" = ?")
			var minimum := 2 if rank + 2 >= 8 else 1
			_check(_operation_count(formula) >= minimum and duel._answer_value == _evaluate(formula),
				"Explicit ranks follow difficulty ramp with correct solutions")
			if duel._answer_value < 0:
				negatives += 1
				_check(duel.answer(str(duel._answer_value).replace("-", "−")), "Unicode minus keypad input is accepted")
	_check(negatives > 0 and starter_formulas.size() > 200 and starter_operations.size() == 3,
		"Advanced questions include negatives; starter math has varied basic operators")


func _live_ai() -> void:
	var wins := 0
	var losses := 0
	var varied: Dictionary = {}
	for seed in range(128):
		var duel := ProfessorDuel.new(PlayerState.new(BALANCE), seed)
		for step in range(70):
			match duel.phase:
				P.QUESTION:
					_solve(duel)
				P.REACTION:
					_solve(duel, 2800 if duel.player_calc >= 3 else 4900)
				P.CHOOSE:
					if duel.professor_charged:
						duel.choose(A.BLOCK)
					elif duel.player_calc >= 3 and duel.can_choose(A.CAST):
						duel.choose(A.CAST)
					elif duel.can_choose(A.STRIKE):
						duel.choose(A.STRIKE)
					else:
						duel.choose(A.BLOCK)
				_:
					break
			for event in duel.last_exchange:
				if event["actor"] == "professor":
					varied[event["kind"]] = true
			_check(duel.player_calc >= 0 and duel.professor_calc >= 0 and duel.player_stamina >= 0 and duel.professor_stamina >= 0,
				"Normal simulation never underflows resources")
		wins += int(duel.phase == P.VICTORY)
		losses += int(duel.phase == P.DEFEAT)
	_check(wins > 0 and wins + losses == 128 and varied.size() >= 5 and not varied.has("guard"),
		"Live CPU policy plays varied turns, fights finish, and a smart player can survive")
	print("RALLY_AI_POLICY wins=%d losses=%d actions=%s" % [wins, losses, varied.keys()])


func _operation_count(formula: String) -> int:
	return formula.count("+") + formula.count("−") + formula.count("×") + formula.count("÷")


func _evaluate(formula: String) -> int:
	var evaluation := Expression.new()
	var square := RegEx.new()
	square.compile("([0-9]+)²")
	var ascii := square.sub(formula, "($1 * $1)", true).replace("×", "*").replace("−", "-").replace("÷", "/")
	if evaluation.parse(ascii) != OK:
		return -99999
	var result: Variant = evaluation.execute([], null, false)
	return -99999 if evaluation.has_execute_failed() else int(result)
