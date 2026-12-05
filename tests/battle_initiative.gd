extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_calendar()
	_battle_openings()
	_crowd()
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


func _fixture(enemy_count: int, fast := false) -> ShieldSkeletonDuel:
	var balance := GameBalance.new()
	balance.initial_health = 500
	var player := PlayerState.new(balance)
	var archetype := EnemyProfile.new()
	archetype.health = 36
	archetype.combat_speed = 125 if fast else 100
	var enemy := EnemyState.new(archetype, Vector2i.RIGHT, 1, false, balance)
	var allies: Array[EnemyState] = []
	for row in range(1, enemy_count):
		var other := EnemyProfile.new()
		other.health = 36
		allies.append(EnemyState.new(other, Vector2i(1, row), 1, false, balance))
	return ShieldSkeletonDuel.new(player, enemy, 42, 1, 2, 1, allies)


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
	_check(crowd.hp_at(last) == 21 and crowd.hp_at(0) == 36 and crowd.current_turn_slot() == -1,
		"Enemy health stays separate across a full fifteen-actor wave")
	_check(crowd.select_target(last) and crowd.choose(ProfessorDuel.Action.CAST), "Target remains selectable after the wave")
	crowd.professor_hp = 1
	crowd.answer(str(crowd._answer_value), 100)
	_check(crowd.hp_at(last) == 0 and not crowd.upcoming_turns(30).has(last) and not crowd.select_target(last),
		"Dead slots are neither selectable nor scheduled")
	_check(crowd.last_exchange.all(func(event: Dictionary) -> bool:
		return event["actor"] == "player" or event["enemy_slot"] != last), "Killing the foe suppresses its scheduled action")
