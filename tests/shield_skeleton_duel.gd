extends SceneTree

const DUEL = preload("res://game/combat/shield_skeleton_duel.gd")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const A = ProfessorDuel.Action
const P = ProfessorDuel.Phase

class ScriptedDuel extends DUEL:
	var blockade_next := false
	var bash := false
	var player_dodges := false

	func _wants_blockade() -> bool:
		return blockade_next

	func _normal_attack_kind() -> String:
		return "shield_bash" if bash else "sword"

	func _physical_evaded(target_is_player: bool) -> bool:
		return target_is_player and player_dodges


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_basics()
	_ram()
	_magic()
	_live_pressure()
	if _failures == 0:
		print("SHIELD_SKELETON_DUEL_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _fixture(enemy_hp := 38, player_hp := 39) -> ScriptedDuel:
	var player := PlayerState.new(BALANCE)
	player.hp = player_hp
	var profile := EnemyProfile.new()
	profile.health = enemy_hp
	var enemy := EnemyState.new(profile, Vector2i.RIGHT, 1, false, BALANCE)
	return ScriptedDuel.new(player, enemy, 42)


func _active_blockade(duel: ScriptedDuel) -> void:
	duel.blockade_next = true
	_check(duel.choose(A.REST) and duel.last_exchange[-1]["kind"] == "blockade",
		"Blockade spends the enemy turn telegraphing a charge")
	duel.blockade_next = false


func _basics() -> void:
	var sword := _fixture()
	var shield := _fixture()
	shield.bash = true
	_check(sword.player_hp == 39 and sword.professor_hp == 38 and sword.professor_calc == 0,
		"Actual expedition HP is used and the opponent has no magical energy")
	sword.choose(A.REST)
	shield.choose(A.REST)
	var s: Dictionary = sword.last_exchange[-1]
	var b: Dictionary = shield.last_exchange[-1]
	_check(s.kind == "sword" and b.kind == "shield_bash" and s.damage == b.damage and s.damage > 0,
		"Sword and shield attacks differ in choreography, not ordinary damage")
	_check(shield.choose(A.BLOCK) and shield.last_exchange[-1]["outcome"] == "block"
		and shield.last_exchange[-1]["damage"] == 0, "One block stops an ordinary shield attack")
	sword.player_dodges = true
	_check(sword.choose(A.REST) and sword.last_exchange[-1]["outcome"] == "dodge",
		"Normal sword attacks support passive dodge")


func _ram() -> void:
	var duel := _fixture()
	var hp := duel.player_hp
	_active_blockade(duel)
	_check(duel.professor_guarding and duel.professor_charged and duel.phase == P.CHOOSE and duel.player_hp == hp,
		"Blockade actually raises guard, grants a response and deals no immediate damage")
	_check(duel.choose(A.STRIKE) and duel.last_exchange[0]["outcome"] == "block"
		and duel.last_exchange[0]["damage"] == 0, "Physical strike does not interrupt the shield")
	var ram: Dictionary = duel.last_exchange[-1]
	_check(ram.kind == "ram" and ram.damage >= 18 and ram.charged and not duel.professor_charged,
		"Next opponent turn performs large ram damage and clears the charge")
	var guarded := _fixture()
	_active_blockade(guarded)
	_check(guarded.choose(A.BLOCK) and guarded.last_exchange[-1]["outcome"] == "block"
		and guarded.last_exchange[-1]["damage"] > 0 and guarded.last_exchange[-1]["damage"] < ram.damage,
		"Player block mitigates but does not stop the ram")
	var waiting := _fixture()
	_active_blockade(waiting)
	_check(waiting.expire_choice() and waiting.last_exchange[0]["kind"] == "pass"
		and waiting.last_exchange[-1]["kind"] == "ram", "Choice timeout gives the skeleton its promised ram")
	var doomed := _fixture(38, 4)
	_active_blockade(doomed)
	_check(doomed.choose(A.REST) and doomed.phase == P.DEFEAT and doomed.player_hp == 0,
		"A real encounter can defeat a weakened player")


func _magic() -> void:
	var duel := _fixture()
	var hp := duel.player_hp
	_active_blockade(duel)
	_check(duel.choose(A.CAST) and duel.phase == P.QUESTION, "Casting uses the inherited timed math prompt")
	var solution := str(duel._answer_value)
	_check(duel.answer(solution) and duel.last_exchange.size() == 2 and duel.phase == P.CHOOSE,
		"Correct magical interruption returns to player's next turn")
	var hit: Dictionary = duel.last_exchange[0]
	_check(hit.kind == "spell" and hit.outcome == "hit" and hit.interrupted and hit.target_alive
		and hit.damage > 0 and not hit.professor_charged and hit.professor_hp < 38,
		"The spell snapshots HP, interruption and bone reassembly condition")
	_check(duel.last_exchange[1]["kind"] == "reassemble" and duel.player_hp == hp and not duel.professor_guarding,
		"A surviving skeleton consumes that response reassembling, never ramming")
	var lethal := _fixture(8)
	_active_blockade(lethal)
	lethal.choose(A.CAST)
	_check(lethal.answer(str(lethal._answer_value)) and lethal.phase == P.VICTORY
		and lethal.last_exchange.size() == 1 and not lethal.last_exchange[0]["target_alive"],
		"Lethal magic does not resurrect the skeleton or grant an enemy action")
	var fizzle := _fixture()
	_active_blockade(fizzle)
	fizzle.choose(A.CAST)
	_check(fizzle.answer(str(fizzle._answer_value + 1)) and fizzle.last_exchange[0]["kind"] == "fizzle"
		and fizzle.last_exchange[-1]["kind"] == "ram", "A wrong answer fails to interrupt")
	var slow := _fixture()
	_active_blockade(slow)
	slow.choose(A.CAST)
	_check(slow.expire_question() and slow.last_exchange[0]["timed_out"]
		and slow.last_exchange[-1]["kind"] == "ram", "An expired cast cannot stop the ram")
	var ordinary := _fixture()
	ordinary.choose(A.CAST)
	_check(ordinary.answer(str(ordinary._answer_value)) and not ordinary.last_exchange[0]["interrupted"]
		and ordinary.last_exchange[0]["target_alive"] and ordinary.last_exchange[-1]["kind"] == "sword",
		"Ordinary spell hits scatter the bones but do not grant repeated free stuns")


func _live_pressure() -> void:
	var profile := EnemyProfile.new()
	profile.health = 100
	var types := {}
	for seed in range(10):
		var player := PlayerState.new(BALANCE)
		var enemy := EnemyState.new(profile, Vector2i.RIGHT, 1, false, BALANCE)
		var duel := DUEL.new(player, enemy, seed)
		for _round in range(8):
			_check(duel.choose(A.BLOCK), "Actual skeleton logic keeps progressing")
			var kind := str(duel.last_exchange[-1]["kind"])
			types[kind] = true
			_check(not (kind in ["spell", "fizzle"]), "The skeleton never casts")
	_check(types.has_all(["blockade", "ram", "sword", "shield_bash"]),
		"Seeded combat exercises both regular attacks and the full charge")
