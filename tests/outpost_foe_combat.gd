extends SceneTree

const RULES = preload("res://data/balance.tres")
const RAT = preload("res://data/outpost_rat.tres")
const JESTER = preload("res://data/outpost_jester.tres")
const PRIEST = preload("res://data/outpost_priest.tres")
const DROWNED = preload("res://data/outpost_drowned.tres")
const SHIELD = preload("res://data/skeleton.tres")

var _checks := 0
var _errors := 0


func _initialize() -> void:
	_test_rat()
	_test_arm_and_mud()
	_test_priest()
	_test_confusion()
	_test_drowned()
	_test_revived_initiative()
	print("OUTPOST_FOE_COMBAT_OK: %d checks, %d failures" % [_checks, _errors])
	quit(1 if _errors else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(message)


func _foe(profile: EnemyProfile) -> EnemyState:
	return EnemyState.new(profile, Vector2i.RIGHT, 1, false, RULES)


func _player() -> PlayerState:
	var hero := PlayerState.new(RULES)
	hero.max_hp = 180
	hero.hp = 180
	return hero


func _events(duel: ShieldSkeletonDuel, kind: String) -> Array[Dictionary]:
	return duel.last_exchange.filter(func(entry: Dictionary) -> bool: return entry["kind"] == kind)


func _test_rat() -> void:
	var duel := ShieldSkeletonDuel.new(_player(), _foe(RAT), 70)
	duel.begin_initiative(&"player")
	var bites := 0
	var max_damage := 0
	for i in range(7):
		# Exercise the rat's real initiative against an unguarded target
		# without killing the small fixture with seven player attacks.
		duel.last_exchange.clear()
		var notes: Array[String] = []
		duel._enemy_turn(notes)
		_check(duel.phase == ProfessorDuel.Phase.CHOOSE and duel.current_turn_slot() == ShieldSkeletonDuel.PLAYER_SLOT,
			"Real initiative returns control during rat encounter")
		for entry in _events(duel, "bite"):
			bites += 1
			max_damage = maxi(max_damage, int(entry["damage"]))
	_check(duel.hp_at(0) < 10 and bites > 7 and max_damage <= 2 and max_damage > 0,
		"Rat initiative is fast; its bite is frequent, frail and capped")
	_check(_events(duel, "blockade").is_empty() and _events(duel, "ram").is_empty(),
		"Rats don't inherit skeleton weapons or guards")


func _jester_after_throw() -> ShieldSkeletonDuel:
	var duel := ShieldSkeletonDuel.new(_player(), _foe(JESTER), 22)
	duel.begin_initiative(&"player")
	duel.choose(ProfessorDuel.Action.BLOCK)
	var tossed := _events(duel, "arm_throw")
	var pickup := _events(duel, "arm_collect")
	_check(tossed.size() == 1 and pickup.size() == 1 and tossed[0]["turn_index"] == pickup[0]["turn_index"]
		and tossed[0]["target_slot"] == pickup[0]["target_slot"], "Arm toss and retrieval are two readable beats of the same turn")
	duel.choose(ProfessorDuel.Action.BLOCK)
	var legs := _events(duel, "spell")
	_check(duel.phase == ProfessorDuel.Phase.REACTION and not legs.is_empty()
		and legs[-1]["spell_style"] == "mud" and legs[-1]["outcome"] == "pending",
		"Mud is a normal targetable projectile with a player defense opportunity")
	return duel


func _test_arm_and_mud() -> void:
	var hit := _jester_after_throw()
	hit.expire_question()
	var hit_spells := _events(hit, "spell")
	_check(not hit_spells.is_empty() and hit_spells[0]["status"] == "stagger"
		and _events(hit, "stagger").size() == 1 and hit.current_turn_slot() == ShieldSkeletonDuel.PLAYER_SLOT,
		"Mud hit uses exactly one player action, then restores player control")
	_check(hit.choose(ProfessorDuel.Action.BLOCK) and _events(hit, "stagger").is_empty(), "A mud status never consumes a second action")

	var absorb := _jester_after_throw()
	var health := absorb.player_hp
	absorb.answer(str(absorb._answer_value), ceili(absorb.question_duration_ms / 2.0) + 1)
	var absorbed := _events(absorb, "spell")
	_check(absorbed.size() == 1 and absorbed[0]["outcome"] == "dispel"
		and absorb.player_hp == health and _events(absorb, "stagger").is_empty(),
		"Absorption blocks both mud damage and lost-turn status")

	var reflected := _jester_after_throw()
	reflected.answer(str(reflected._answer_value), 300)
	var rally := _events(reflected, "spell")
	_check(rally.size() >= 2 and rally[0]["outcome"] == "reflect" and rally[1]["target_slot"] == 0
		and rally[1]["status"] == "stagger" and rally[1]["spell_style"] == "mud",
		"Reflection retains the mud type and transfers the status to the jester")
	reflected.choose(ProfessorDuel.Action.BLOCK)
	var skipped := _events(reflected, "stagger")
	_check(skipped.size() == 1 and skipped[0]["source_slot"] == 0 and skipped[0]["reassembled"] == bool(rally[1].get("shatter", false)),
		"Reflected mud costs one turn total, even if it also reaches the impact threshold")


func _test_priest() -> void:
	var duel := ShieldSkeletonDuel.new(_player(), _foe(PRIEST), 79, 1, 2, 1, [_foe(SHIELD)])
	duel.begin_initiative(&"player")
	duel._set_enemy_hp(1, 0)
	for i in range(3):
		duel.choose(ProfessorDuel.Action.BLOCK)
		if not _events(duel, "raise_prepare").is_empty():
			break
	var prep := _events(duel, "raise_prepare")
	_check(prep.size() == 1 and prep[0]["target_slot"] == 1 and prep[0]["enemy_hp"][1] == 0 and duel.hp_at(1) == 0,
		"Priest warns with a full turn of wind-up; defeated actor is still absent")
	for i in range(3):
		duel.choose(ProfessorDuel.Action.BLOCK)
		if not _events(duel, "raise").is_empty():
			break
	var raise := _events(duel, "raise")
	_check(raise.size() == 1 and raise[0]["target_slot"] == 1 and duel.hp_at(1) == duel.opponents[1].max_hp
		and raise[0]["enemy_hp"][1] == duel.opponents[1].max_hp, "The same roster slot returns at full HP, with an explicit HUD snapshot")
	duel._set_enemy_hp(1, 0)
	duel.choose(ProfessorDuel.Action.BLOCK)
	_check(_events(duel, "raise_prepare").is_empty() and _events(duel, "raise").is_empty(),
		"One priest and one body cannot create a repeated resurrection loop")

	var heal := ShieldSkeletonDuel.new(_player(), _foe(PRIEST), 81, 1, 2, 1, [_foe(JESTER)])
	var notes: Array[String] = []
	heal._set_enemy_hp(1, 4)
	heal._foe_turns = 1
	heal._perform_enemy_turn(notes)
	var support := _events(heal, "dark_heal")
	_check(support.size() == 1 and support[0]["target_slot"] == 1 and heal.hp_at(1) == 4 + ProfessorDuel.HEAL_AMOUNT,
		"Dark healing chooses a living wounded squad member, separate from resurrection")

	var deflect := ShieldSkeletonDuel.new(_player(), _foe(PRIEST), 2)
	_check(deflect._enemy_spell_defense() == ProfessorDuel.Action.REFLECT and deflect.professor_calc > 0,
		"Priest's own spell defense can reflect a projectile")


func _test_confusion() -> void:
	var ally := BattleAlly.new()
	var duel := ShieldSkeletonDuel.new(_player(), _foe(PRIEST), 123, 1, 2, 1, [], [ally])
	var notes: Array[String] = []
	var affected := 0
	for i in range(250):
		if duel._apply_spell_status("darkness", ShieldSkeletonDuel.PLAYER_SLOT, 1, notes) == "confused":
			affected += 1
	_check(affected >= 15 and affected <= 55, "Darkness confusion is real but uncommon")
	duel.begin_initiative(&"player")
	duel._confused[ShieldSkeletonDuel.PLAYER_SLOT] = true
	duel.choose(ProfessorDuel.Action.STRIKE)
	var attacks := _events(duel, "confused")
	_check(attacks.size() == 1 and attacks[0]["source_slot"] == ShieldSkeletonDuel.PLAYER_SLOT
		and attacks[0]["target_slot"] == ShieldSkeletonDuel.friendly_slot(0),
		"The next physical action is redirected to an actual same-side actor")
	var solo := ShieldSkeletonDuel.new(_player(), _foe(PRIEST), 123)
	var free := true
	for i in range(60):
		free = free and solo._apply_spell_status("darkness", ShieldSkeletonDuel.PLAYER_SLOT, 1, notes).is_empty()
	_check(free, "Solo target is never forced to attack itself")


func _live_grab() -> ShieldSkeletonDuel:
	for seed_value in range(1, 30):
		var duel := ShieldSkeletonDuel.new(_player(), _foe(DROWNED), seed_value)
		duel.begin_initiative(&"player")
		for i in range(5):
			duel.choose(ProfessorDuel.Action.STRIKE)
			if duel.player_grabbed():
				_check(_events(duel, "grab")[-1]["outcome"] == "hit" and duel.professor_hp_max > 100
					and duel.professor_stamina_max > 30, "Drowned really grabs in initiative and keeps its heavy stats")
				return duel
	_check(false, "At least one live grab with real hit RNG")
	return null


func _test_drowned() -> void:
	var escaped := _live_grab()
	if escaped == null:
		return
	var before := escaped.player_stamina
	escaped.choose(ProfessorDuel.Action.BLOCK)
	var break_events := _events(escaped, "break_grab")
	_check(break_events.size() == 1 and break_events[0]["cost"] == ShieldSkeletonDuel.GRAB_ESCAPE_COST
		and int(break_events[0]["player_stamina"]) == before - ShieldSkeletonDuel.GRAB_ESCAPE_COST
		and not escaped.player_grabbed() and _events(escaped, "slam").is_empty(),
		"Player spends stamina to break a live grip, not mana or an unavoidable slam")

	var ignored := _live_grab()
	if ignored == null:
		return
	for i in range(3):
		ignored.choose(ProfessorDuel.Action.STRIKE)
		if not _events(ignored, "slam").is_empty():
			break
	var slam := _events(ignored, "slam")
	_check(slam.size() == 1 and slam[0]["damage"] > 10 and ignored.wound_hp > 0,
		"Ignoring the grab telegraphs and then triggers a punishing actual slam")

	var ally := BattleAlly.new()
	var group := ShieldSkeletonDuel.new(_player(), _foe(DROWNED), 87, 1, 2, 1, [], [ally])
	var notes: Array[String] = []
	group._foe_turns = 3
	group._perform_enemy_turn(notes)
	var sweep := _events(group, "sweep")
	_check(sweep.size() == 2 and sweep[0]["target_slot"] != sweep[1]["target_slot"]
		and sweep[0]["sweep_index"] == 0 and sweep[1]["sweep_index"] == 1,
		"Heavy sweep has two real targets with clear event order")
	var rescue := false
	for i in range(20):
		group._grabs[0] = ShieldSkeletonDuel.PLAYER_SLOT
		group._perform_friendly_turn(0, notes)
		if not group.player_grabbed():
			rescue = true
			break
		ally.stamina = ally.stamina_max
	_check(rescue and _events(group, "break_grab")[-1]["source_slot"] == ShieldSkeletonDuel.friendly_slot(0),
		"A real ally's successful physical attack can free the player, with the correct visual source")


func _test_revived_initiative() -> void:
	var calendar := BattleInitiative.new(100, [84, 170], &"player")
	var dead: Array[bool] = [true, true, false]
	for i in range(10):
		calendar.consume(dead)
	calendar.defer_revived(1)
	var alive: Array[bool] = [true, true, true]
	var order := calendar.peek(alive, 6)
	var restored := order.find(1)
	_check(restored >= 0 and restored < 4 and order.count(1) < 4,
		"A resurrected fast actor re-enters using the current initiative, without old turns in a burst")
