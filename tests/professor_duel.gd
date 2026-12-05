extends SceneTree

const BALANCE: GameBalance = preload("res://data/balance.tres")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_review()
	if _failures == 0:
		print("PROFESSOR_DUEL_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _new(seed: int = 42) -> ProfessorDuel:
	return ProfessorDuel.new(PlayerState.new(BALANCE), seed)


func _review() -> void:
	var hero := PlayerState.new(BALANCE)
	hero.hp = 5
	var duel := ProfessorDuel.new(hero, 42)
	_check(duel.intent == ProfessorDuel.Intent.BOOK and duel.player_hp == duel.player_hp_max,
		"Sparring starts at full training health with book intent")
	var stamina := duel.player_stamina
	var mana := duel.player_calc
	_check(duel.choose(ProfessorDuel.Action.STRIKE) and duel.phase != ProfessorDuel.Phase.QUESTION
		and duel.player_stamina == stamina - ProfessorDuel.STRIKE_COST and duel.player_calc == mana
		and duel.last_exchange[0]["kind"] == "strike", "Basic attack takes stamina and no math")
	_check(duel.intent == ProfessorDuel.Intent.FORCE and duel.dodge_chance() <= 0.03
		and not duel.can_choose(ProfessorDuel.Action.BLOCK), "Full magic telegraph offers only desperate conventional evasion")
	var hp := duel.player_hp
	_check(duel.choose(ProfessorDuel.Action.COUNTER) and duel.phase == ProfessorDuel.Phase.QUESTION
		and duel.question_options.is_empty() and duel.question_duration_ms == 10000
		and not duel.can_choose(ProfessorDuel.Action.STRIKE),
		"Counter starts a timed open-answer question and locks the other actions")
	_check(not duel.answer("  ") and not duel.answer("text") and duel.player_hp == hp and duel.player_calc == mana,
		"Non-numeric input does not commit the answer")
	_check(duel.answer(str(duel._answer_value)) and duel.player_hp == hp and duel.player_calc == mana
		and duel.professor_calc == 2 and duel.last_exchange[0]["countered"], "Correct counter stops the push without spending mana")
	_check(hero.hp == 5, "Training HP is isolated")

	var block := _new()
	var exposed := _new()
	block.choose(ProfessorDuel.Action.BLOCK)
	exposed.choose(ProfessorDuel.Action.REST)
	_check(block.player_hp > exposed.player_hp and block.last_exchange[1]["blocked"]
		and block.player_hp < block.player_hp_max, "Blocking reduces rather than cancels physical damage")
	var worn := _new()
	worn.player_stamina = ProfessorDuel.DODGE_COST
	_check(worn.dodge_chance() < _new().dodge_chance(), "Exhaustion lowers ordinary dodge odds")
	worn.choose(ProfessorDuel.Action.DODGE)
	_check(worn.player_stamina == 0 and not worn.can_choose(ProfessorDuel.Action.DODGE)
		and not worn.can_choose(ProfessorDuel.Action.STRIKE), "Empty stamina prevents further paid actions")
	worn.choose(ProfessorDuel.Action.REST)
	_check(worn.player_stamina == ProfessorDuel.REST_AMOUNT, "Rest recovers stamina in combat")

	var spell := _new()
	mana = spell.player_calc
	spell.choose(ProfessorDuel.Action.CAST)
	var normal := spell.question_prompt
	var correct := spell._answer_value
	_check(spell.player_calc == mana and not normal.is_empty() and spell.question_options.is_empty()
		and spell.question_duration_ms == 10000,
		"Spell does not spend charge before answer and never shows the solution among choices")
	spell.answer(str(correct))
	var full_damage: int = spell.last_exchange[0]["damage"]
	_check(full_damage >= 10 and spell.player_calc == mana - 2 and spell.last_exchange[0]["knockback"],
		"Correct powered math consumes charge, deals damage and pushes")
	spell.choose(ProfessorDuel.Action.CAST)
	correct = spell._answer_value
	hp = spell.professor_hp
	spell.answer(str(correct + 1))
	_check(spell.player_calc == 0 and spell.professor_hp == hp
		and spell.last_message.contains(str(correct)), "Wrong math still costs the charge, discloses correct answer, and deals no damage")
	spell.choose(ProfessorDuel.Action.CAST)
	_check(_operation_count(spell.question_prompt) == 2 and not spell.question_prompt.contains("x")
		and spell.question_duration_ms == 13000,
		"Emergency cast requires two simple operations and gives thirteen seconds")
	spell.answer(str(spell._answer_value))
	_check(spell.weak_cast_used and spell.last_exchange[0]["kind"] == "weak_force"
		and int(spell.last_exchange[0]["damage"]) < full_damage
		and not spell.can_choose(ProfessorDuel.Action.CAST), "Emergency cast is weaker and can only be used once")

	var weak := _new()
	weak.choose(ProfessorDuel.Action.BLOCK)
	weak.choose(ProfessorDuel.Action.COUNTER)
	weak.answer(str(weak._answer_value))
	weak.choose(ProfessorDuel.Action.BLOCK)
	weak.choose(ProfessorDuel.Action.COUNTER)
	weak.answer(str(weak._answer_value))
	_check(weak.intent == ProfessorDuel.Intent.WEAK_FORCE and weak.professor_calc == 0
		and weak.dodge_chance() > ProfessorDuel.MAGIC_DODGE_CHANCE
		and not weak.can_choose(ProfessorDuel.Action.COUNTER), "Unpowered professor cast uses ordinary dodge after charges deplete")
	weak.choose(ProfessorDuel.Action.DODGE)
	_check(weak.professor_weak_cast_used and weak.intent != ProfessorDuel.Intent.WEAK_FORCE,
		"Professor also gets only one emergency cast")

	var won := _new()
	won.professor_hp = 1
	won.choose(ProfessorDuel.Action.CAST)
	hp = won.player_hp
	won.answer(str(won._answer_value))
	_check(won.phase == ProfessorDuel.Phase.VICTORY and won.player_hp == hp
		and not won.choose(ProfessorDuel.Action.REST), "A winning attack stops retaliation and future turns")
	var lost := ProfessorDuel.new(hero, 42)
	lost.player_hp = 1
	lost.choose(ProfessorDuel.Action.REST)
	_check(lost.phase == ProfessorDuel.Phase.DEFEAT and hero.hp == 5
		and not lost.can_choose(ProfessorDuel.Action.REST), "Loss ends the duel without harming the expedition")

	for seed in range(24):
		var first := _new(seed)
		var replay := _new(seed)
		_check(first.choose(ProfessorDuel.Action.CAST) and replay.choose(ProfessorDuel.Action.CAST)
			and first.question_prompt == replay.question_prompt
			and first.question_duration_ms == replay.question_duration_ms, "Question generation replays fixed seeds")
		first.answer(str(first._answer_value))
		replay.answer(str(replay._answer_value))
		_check(first.last_exchange == replay.last_exchange and first.last_message == replay.last_message, "Exchanges replay fixed seeds")

	var standard := ProfessorDuel.new(hero, 42, 1, 2, 1)
	hero.intellect += 4
	var adept := ProfessorDuel.new(hero, 42, 3, 2, 3)
	standard.choose(ProfessorDuel.Action.CAST)
	adept.choose(ProfessorDuel.Action.CAST)
	_check(adept.player_calc_max > standard.player_calc_max and adept.player_stamina_max > standard.player_stamina_max
		and adept.question_prompt == standard.question_prompt, "Resource stats do not raise educational difficulty")


	_question_deadlines()
	_question_math()


func _question_deadlines() -> void:
	var late_cast := _new()
	var start_calc := late_cast.player_calc
	var enemy_hp := late_cast.professor_hp
	_check(not late_cast.expire_question(), "Cannot expire when there is no question")
	late_cast.choose(ProfessorDuel.Action.CAST)
	var solution := late_cast._answer_value
	_check(late_cast.expire_question() and late_cast.player_calc == start_calc - ProfessorDuel.FORCE_COST
		and late_cast.professor_hp == enemy_hp and late_cast.last_exchange[0]["timed_out"],
		"Expired cast spends one charge, does no damage and records timeout")
	_check(late_cast.last_message.contains("Время вышло") and late_cast.last_message.contains(str(solution)),
		"Timeout explains both the cause and the solution")
	_check(late_cast.question_duration_ms == 0 and late_cast.question_prompt.is_empty()
		and not late_cast.answer(str(solution)) and not late_cast.expire_question(),
		"Answer rejected after expiry and duplicate expiry has no effect")

	for timeout in [false, true]:
		var failed := _new()
		failed.choose(ProfessorDuel.Action.BLOCK)
		failed.choose(ProfessorDuel.Action.COUNTER)
		var hp := failed.player_hp
		var mana := failed.player_calc
		var applied := failed.expire_question() if timeout else failed.answer(str(failed._answer_value + 1))
		_check(applied and failed.last_exchange[1]["timed_out"] == timeout and failed.last_exchange[0]["damage"] == 13
			and failed.player_hp == hp - 13 and failed.player_calc == mana and failed.professor_calc == 2,
			"Both a wrong counter and an expired counter let one full hit through without costing player mana")

	var emergency := _new()
	emergency.player_calc = 0
	emergency.choose(ProfessorDuel.Action.CAST)
	_check(emergency.expire_question() and emergency.weak_cast_used and emergency.player_calc == 0
		and not emergency.can_choose(ProfessorDuel.Action.CAST),
		"Timed-out emergency cast still consumes the single desperate attempt")


func _question_math() -> void:
	var negative_count := 0
	var starter_formulas: Dictionary = {}
	var starter_operations: Dictionary = {}
	var hero := PlayerState.new(BALANCE)
	for seed in range(1024):
		var duel := ProfessorDuel.new(hero, seed)
		# Alternate real entry points; casting and countering share the starter difficulty.
		var action := ProfessorDuel.Action.CAST
		if seed % 2:
			duel.choose(ProfessorDuel.Action.BLOCK)
			action = ProfessorDuel.Action.COUNTER
		_check(duel.choose(action), "Starter question is reachable by its actual duel action")
		var formula := duel.question_prompt.trim_suffix(" = ?")
		var fields := formula.split(" ")
		var expected := _evaluate(formula)
		_check(fields.size() == 3 and _operation_count(formula) == 1
			and expected >= 0 and expected <= 48 and expected == duel._answer_value
			and duel.question_duration_ms == 10000 and duel.question_options.is_empty(),
			"Starter math is one short open-answer operation verified by an independent evaluator")
		if fields.size() == 3:
			var op := fields[1]
			var a := fields[0].to_int()
			var b := fields[2].to_int()
			starter_operations[op] = true
			_check((a >= 2 and a <= 6 and b >= 2 and b <= 8) if op == "×"
				else (a >= 10 and a <= 31 and b >= 2 and b <= 9),
				"Starter operands are times tables or two-digit plus/minus one-digit")
		starter_formulas[formula] = true
		_check(duel.answer("  %d  " % expected) and _player_solved_last(duel, action),
			"The generated answer is accepted as typed input")
		var emergency := ProfessorDuel.new(hero, seed)
		emergency.player_calc = 0
		emergency.choose(ProfessorDuel.Action.CAST)
		var harder := emergency.question_prompt.trim_suffix(" = ?")
		_check(_operation_count(harder) == 2 and not harder.contains("x")
			and emergency.question_duration_ms == 13000 and emergency.question_options.is_empty()
			and _evaluate(harder) == emergency._answer_value
			and emergency._answer_value >= 0 and emergency._answer_value <= 52,
			"Emergency starter cast is still bounded and needs exactly one extra operation")
	for rank in [1, 3, 4, 5, 8, 12]:
		for seed in range(96):
			var duel := ProfessorDuel.new(hero, seed, 1, rank)
			duel.choose(ProfessorDuel.Action.CAST)
			var formula := duel.question_prompt.trim_suffix(" = ?")
			var expected_steps := 1 if rank <= 3 else 2 if rank == 4 else 3
			_check(_operation_count(formula) == expected_steps and duel._answer_value == _evaluate(formula),
				"Explicit ranks follow the difficulty ramp and preserve correct solutions")
			if duel._answer_value < 0:
				negative_count += 1
				var minus := str(duel._answer_value).replace("-", "−")
				_check(duel.answer(minus) and duel.last_exchange[0]["correct"],
					"Unicode minus from the keypad is accepted at advanced ranks")
	_check(negative_count > 0 and starter_formulas.size() > 200 and starter_operations.size() == 3,
		"Advanced questions include negatives and starter questions vary across all simple operations")


func _player_solved_last(duel: ProfessorDuel, action: ProfessorDuel.Action) -> bool:
	if action == ProfessorDuel.Action.CAST:
		return duel.last_exchange[0]["correct"]
	return duel.last_exchange[0]["countered"]


func _operation_count(formula: String) -> int:
	return formula.count("+") + formula.count("−") + formula.count("×") + formula.count("÷")


func _evaluate(formula: String) -> int:
	var evaluation := Expression.new()
	var ascii := formula.replace("×", "*").replace("−", "-").replace("÷", "/")
	if evaluation.parse(ascii) != OK:
		return -99999
	var result: Variant = evaluation.execute([], null, false)
	return -99999 if evaluation.has_execute_failed() else int(result)
