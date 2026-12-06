extends SceneTree

var _checks := 0
var _failed := 0
const BALANCE := preload("res://data/balance.tres")


class ScriptedRally extends ShieldSkeletonDuel:
	func _npc_defense_succeeds(_source: int, _target: int, _defense: ProfessorDuel.Action, hops: int) -> bool:
		return hops < 4


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error(why)


func _fixture(reserve: int = 2, mage_speed: int = 75) -> EnemyState:
	var profile := EnemyProfile.new()
	profile.title = "Маг"
	profile.health = 60
	profile.speed = mage_speed
	profile.spell_reserve = reserve
	profile.spell_damage = 12
	profile.can_reflect_spells = true
	return EnemyState.new(profile, Vector2i.RIGHT, 1, false, BALANCE)


func _run() -> void:
	var mentor := BattleAlly.new("Союзный маг", Vector2i.LEFT, 38, 38, 125)
	mentor.can_dispel_spells = false
	mentor.calc = 5
	mentor.turns_taken = 2
	var duel := ScriptedRally.new(PlayerState.new(BALANCE), _fixture(), 81, 1, 2, 1, [], [mentor])
	var friendly_slot := BattleInitiative.friendly_slot(0)
	duel.begin_initiative(&"player")
	_check(duel.choose(ProfessorDuel.Action.BLOCK), "Arena starts a live initiative turn")
	var spells: Array = duel.last_exchange.filter(func(event): return event["kind"] == "spell")
	_check(spells.size() == 5, "Both NPCs play four return legs then a terminal hit")
	if spells.size() == 5:
		for i in range(spells.size()):
			var own := friendly_slot if i % 2 == 0 else 0
			var opposing := 0 if i % 2 == 0 else friendly_slot
			_check(spells[i]["source_slot"] == own and spells[i]["target_slot"] == opposing
				and spells[i]["enemy_slot"] == 0 and spells[i]["hops"] == i and spells[i]["npc_rally"],
				"Leg %d preserves faction routing and visual actor identifiers" % i)
			_check(spells[i]["turn_index"] == spells[0]["turn_index"] and spells[i]["spell_id"] == spells[0]["spell_id"],
				"Leg %d spends no extra initiative turn" % i)
		_check(spells[-1]["outcome"] == "hit" and int(spells[-1]["damage"]) > 0
			and not spells[-1]["shatter"] and duel.hp_at(0) == 60 - int(spells[-1]["damage"]) and duel.professor_calc == 2 and mentor.calc == 3,
			"A failed reaction ends the volley, without charging mana or shattering the mage")
	_check(duel.phase == ProfessorDuel.Phase.CHOOSE and duel.current_turn_slot() == -1,
		"Autonomous spell rally never prompts the player or steals their next turn")

	var guard := _fixture(4)
	guard.profile.can_reflect_spells = false
	guard.profile.can_dispel_spells = true
	var counter := BattleAlly.new()
	var defense := ScriptedRally.new(PlayerState.new(BALANCE), guard, 82, 1, 2, 1, [], [counter])
	var notes: Array[String] = []
	defense._friendly_cast(counter, friendly_slot, 0, notes)
	_check(defense.last_exchange.size() == 1 and defense.last_exchange[0]["outcome"] == "dispel"
		and defense.hp_at(0) == 60 and defense.professor_calc == defense.professor_calc_max,
		"Only learned defenses can be used, and a dispel ends the spell without damage")

	var mage := _fixture(7, 125)
	var player_duel := ShieldSkeletonDuel.new(PlayerState.new(BALANCE), mage, 83)
	player_duel.begin_initiative(&"enemy")
	_check(player_duel.phase == ProfessorDuel.Phase.REACTION and player_duel.last_exchange.size() == 1,
		"An optional mage aiming at the player still opens the regular question")
	var player_hp := player_duel.player_hp
	player_duel.expire_question()
	_check(player_duel.phase == ProfessorDuel.Phase.CHOOSE and player_duel.last_exchange[0]["outcome"] == "hit" and player_duel.player_hp < player_hp,
		"Player reaction returns to the same initiative calendar after single incoming hit")

	var ally_target := BattleAlly.new()
	ally_target.can_reflect_spells = false
	ally_target.can_dispel_spells = false
	var opposing := ShieldSkeletonDuel.new(PlayerState.new(BALANCE), _fixture(4, 125), 84, 1, 2, 1, [], [ally_target])
	opposing._weapon_turns = 1
	opposing.begin_initiative(&"enemy")
	_check(opposing.phase == ProfessorDuel.Phase.CHOOSE and ally_target.hp < ally_target.max_hp and opposing.player_hp == opposing.opening_player_hp
		and opposing.last_exchange[0]["target_slot"] == friendly_slot, "First real opposing cast can hit an ally without harming or prompting the player")
	if _failed == 0:
		print("NPC_SPELL_RALLY_OK: %d checks" % _checks)
	quit(1 if _failed else 0)
