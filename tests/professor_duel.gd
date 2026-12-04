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
		and duel.question_options.size() == 4 and not duel.can_choose(ProfessorDuel.Action.STRIKE),
		"Counter starts one question and locks the other actions")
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
	_check(spell.player_calc == mana and not normal.is_empty() and spell.question_options.has(str(correct)),
		"Spell does not spend charge before answer, and presents the correct option")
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
	_check(spell.question_prompt.contains("(") and spell.question_prompt.contains("×"),
		"Emergency cast is a genuinely two-step expression")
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
			and first.question_options == replay.question_options, "Question generation replays fixed seeds")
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
