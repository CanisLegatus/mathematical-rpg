extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_calendar()
	_battle_openings()
	_guard_double_turn()
	_crowd()
	_friendly_combat()
	if _failed == 0:
		print("BATTLE_INITIATIVE_OK: %d checks" % _checks)
	quit(int(_failed > 0))


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error(why)


func _calendar() -> void:
	var all: Array[bool] = [true, true, true]
	var speeds: Array[int] = [125, 100]
	var race := BattleInitiative.new(100, speeds)
	var sequence := race.peek(all, 36)
	_check(sequence[0] == 0 and sequence[1] == -1, "A faster actor wins the normal opening")
	_check(race.peek(all, 36) == sequence, "Preview leaves initiative unchanged")
	for expected in sequence:
		_check(race.consume(all) == expected, "Preview matches actual gauge consumption")
	var duel := BattleInitiative.new(100, speeds)
	var two: Array[bool] = [true, true, false]
	var fast := duel.peek(two, 60)
	var doubles := 0
	for i in range(1, fast.size()):
		if fast[i] == 0 and fast[i - 1] == 0:
			doubles += 1
	_check(doubles > 0 and doubles < 15, "A faster enemy sometimes acts twice before the player")
	_check(not fast.has(1), "A fallen slot cannot reappear in preview")
	var equal_speeds: Array[int] = [100, 100]
	var player_open := BattleInitiative.new(100, equal_speeds, &"player")
	_check(player_open.peek(all, 7) == [-1, 0, 1, -1, 0, 1, -1], "Equal-speed tie is stable and all waiting actors get their turn")
	var failed := BattleInitiative.new(100, speeds, &"failed_flee")
	_check(failed.peek(all, 4) == [0, 1, -1, 0], "Failed flee gives each enemy exactly one compulsory opener followed by the player")


func _fixture(enemy_count: int, fast := false, friendlies: Array[BattleAlly] = []) -> ShieldSkeletonDuel:
	var balance := GameBalance.new()
	balance.initial_health = 500
	var player := PlayerState.new(balance)
	var archetype := EnemyProfile.new()
	archetype.health = 36
	archetype.speed = 125 if fast else 100
	var enemy := EnemyState.new(archetype, Vector2i.RIGHT, 1, false, balance)
	var allies: Array[EnemyState] = []
	for row in range(1, enemy_count):
		var other := EnemyProfile.new()
		other.health = 36
		allies.append(EnemyState.new(other, Vector2i(1, row), 1, false, balance))
	return ShieldSkeletonDuel.new(player, enemy, 42, 1, 2, 1, allies, friendlies)


func _battle_openings() -> void:
	var ambush := _fixture(3, true)
	ambush.begin_initiative(&"enemy")
	_check(ambush.last_exchange.size() == 1 and ambush.last_exchange[0]["enemy_slot"] == 0,
		"Accepting a battle by a fast opponent triggers a renderable enemy opener")
	_check(ambush.last_exchange[0]["upcoming_turns"].slice(0, 2) == [0, -1], "The opener event carries its own icon timeline")
	_check(ambush.current_turn_slot() == -1 and ambush.upcoming_turns()[0] == -1 and ambush.phase == ProfessorDuel.Phase.CHOOSE,
		"Player regains control after the opener")
	var hostile := _fixture(3, true)
	hostile.begin_initiative(&"player")
	_check(hostile.last_exchange.is_empty() and hostile.upcoming_turns()[0] == -1,
		"The initiating player always acts before a faster foe")
	var failed := _fixture(3, true)
	failed.begin_initiative(&"failed_flee", 5)
	_check(failed.player_stamina == failed.player_stamina_max - 5 and failed.opening_player_stamina == failed.player_stamina,
		"A paid flee attempt starts combat depleted even before the forced volley")
	_check(failed.opening_player_hp == 500 and failed.last_exchange.size() == 3,
		"The entrance HUD can read the original HP and all compulsory enemy actions")
	var flags: Array[int] = []
	for event in failed.last_exchange:
		flags.append(event["enemy_slot"])
	_check(flags == [0, 1, 2], "Each forced foe acts precisely once")
	var old := failed.last_exchange.duplicate(true)
	failed.begin_initiative(&"failed_flee", 5)
	_check(failed.last_exchange == old, "Repeated entry cannot double-apply enemy damage")


func _guard_double_turn() -> void:
	var duel := _fixture(1)
	duel.enemy_state.speed = 60
	duel.enemy_state.profile.kind = EnemyProfile.Kind.SHIELD
	duel.begin_initiative(&"player", 7)
	duel.professor_charged = true
	_check(duel.choose(ProfessorDuel.Action.BLOCK) and duel.guard_returned_without_attack() and duel.professor_charged,
		"The first guard is spent and the second player turn is recognized before any enemy action")
	_check(duel.player_stamina == duel.player_stamina_max - 2
		and duel.last_exchange[0].defense_recovery == ProfessorDuel.DEFENSE_RECOVERY,
		"Defense recovers exactly once even if initiative immediately returns the player another turn")
	_check(duel.choose(ProfessorDuel.Action.BLOCK) and not duel.guard_returned_without_attack()
		and duel.last_exchange.any(func(event: Dictionary) -> bool: return event["kind"] == "ram"),
		"The second guard precedes the ram and must not show the consecutive-turn hint")


func _crowd() -> void:
	var crowd := _fixture(17)
	var last := ShieldSkeletonDuel.MAX_OPPONENTS - 1
	crowd.begin_initiative(&"player")
	_check(crowd.opponents.size() == 15 and crowd.select_target(last), "Fifteen targets initialize with stable identity")
	_check(crowd.choose(ProfessorDuel.Action.CAST), "A cast can target the last slot")
	_check(not crowd.select_target(0), "Pending cast keeps its latched target")
	crowd.answer(str(crowd._answer_value), 100)
	var events := crowd.last_exchange
	_check(not events.is_empty() and events[0]["enemy_slot"] == last and events[0]["turn_actor_slot"] == -1,
		"Single-target cast animates the right target and the correct initiative actor")
	_check(crowd.hp_at(last) == 36 - int(events[0]["damage"]) and crowd.hp_at(last) < 36 and crowd.hp_at(0) == 36 and crowd.current_turn_slot() == -1,
		"Enemy health stays separate across a full fifteen-actor wave")
	_check(crowd.select_target(last) and crowd.choose(ProfessorDuel.Action.CAST), "Target remains selectable after the wave")
	crowd.professor_hp = 1
	crowd.answer(str(crowd._answer_value), 100)
	_check(crowd.hp_at(last) == 0 and not crowd.upcoming_turns(30).has(last) and not crowd.select_target(last),
		"Dead slots are neither selectable nor scheduled")
	_check(crowd.last_exchange.all(func(event: Dictionary) -> bool:
		return event["actor"] == "player" or event["enemy_slot"] != last), "Killing the foe suppresses its scheduled action")


func _friendly_combat() -> void:
	var mentor := BattleAlly.new("Жульбэн", Vector2i.LEFT, 38, 38, 150)
	var ally_slot := BattleInitiative.friendly_slot(0)
	var duel := _fixture(3, false, [mentor])
	duel.begin_initiative(&"player")
	_check(duel.has_friendlies() and duel.friendly_actors == [mentor] and duel.opening_friendly_hp == [38],
		"One local ally is a distinct actor with an initial HP snapshot")
	_check(duel.upcoming_turns().has(ally_slot) and not duel.select_target(ally_slot),
		"Allies appear in initiative but cannot be targeted by the player")
	duel.select_target(2)
	duel.choose(ProfessorDuel.Action.CAST)
	duel.answer(str(duel._answer_value), 100)
	var records := duel.last_exchange
	_check(records[0]["source_slot"] == BattleInitiative.PLAYER and records[0]["target_slot"] == 2,
		"The player's action keeps its explicit target even with a friendly actor")
	_check(records.any(func(item: Dictionary) -> bool:
		return (item["actor"] == "ally" and item["source_slot"] == ally_slot and item["target_slot"] >= 0
			and item["turn_actor_slot"] == ally_slot and item["damage"] > 0)),
		"Mentor takes a real autonomous turn, chooses a hostile target and damages it")
	_check(records.any(func(item: Dictionary) -> bool:
		return (item["actor"] == "professor" and item["target_slot"] == ally_slot
			and item["wound_added"] == 0 and item["friendly_hp"][0] < mentor.max_hp)),
		"A hostile chooses and damages the mentor, not just the hero")
	_check(records.any(func(item: Dictionary) -> bool:
		return item["actor"] == "professor" and item["target_slot"] == BattleInitiative.PLAYER),
		"At least one other enemy can attack the hero in the same round")

	var second := BattleAlly.new("Другой союзник", Vector2i.UP, 38, 38, 200)
	var paired := _fixture(3, false, [mentor, second])
	paired.begin_initiative(&"player")
	paired.choose(ProfessorDuel.Action.BLOCK)
	var second_slot := BattleInitiative.friendly_slot(1)
	_check(paired.last_exchange.any(func(item: Dictionary) -> bool:
		return item["source_slot"] == second_slot and item["target_slot"] >= 0),
		"The second allied slot has its own real turn")
	_check(paired.last_exchange.all(func(item: Dictionary) -> bool:
		return not (item["source_slot"] <= ally_slot and item["target_slot"] < 0)),
		"Allied actors never choose a hero or another ally to hit")

	var finisher := BattleAlly.new("Жульбэн", Vector2i.LEFT, 38, 38, 200)
	finisher.damage = 36
	var clean_victory := _fixture(1, false, [finisher])
	clean_victory.begin_initiative(&"player")
	for turn in range(6):
		if clean_victory.phase == ProfessorDuel.Phase.VICTORY:
			break
		clean_victory.choose(ProfessorDuel.Action.BLOCK)
	_check(clean_victory.phase == ProfessorDuel.Phase.VICTORY and clean_victory.hp_at(0) == 0
		and clean_victory.last_exchange[-1]["source_slot"] == ally_slot
		and clean_victory.upcoming_turns().is_empty(), "An allied finisher ends the battle normally")

	var fragile := BattleAlly.new("Жульбэн", Vector2i.LEFT, 1, 38, 200)
	var forced := _fixture(3, false, [fragile])
	forced.begin_initiative(&"failed_flee")
	_check(forced.last_exchange.size() == 3 and forced.last_exchange.all(func(item: Dictionary) -> bool:
		return item["source_slot"] >= 0), "Failed flee forces only foes before the player, never a fast ally")
	var defeat: Dictionary = forced.last_exchange[1]
	_check(defeat["target_slot"] == ally_slot and defeat["damage"] == 1 and defeat["ally_withdrawn"]
		and defeat["friendly_hp"] == [0] and not defeat["target_alive"]
		and defeat["player_hp"] == forced.last_exchange[0]["player_hp"],
		"Withdrawn ally has zero HP; its hit neither harms nor wounds the hero")
	_check(forced.last_exchange[2]["target_slot"] == BattleInitiative.PLAYER and not forced.upcoming_turns(30).has(ally_slot),
		"Later attackers retarget a living actor and the withdrawn ally loses all turns")
	for turn in range(3):
		forced.choose(ProfessorDuel.Action.BLOCK)
		_check(forced.last_exchange.all(func(item: Dictionary) -> bool:
			return item["source_slot"] != ally_slot and item["target_slot"] != ally_slot),
			"Removed allies are never attacked or activated again")
