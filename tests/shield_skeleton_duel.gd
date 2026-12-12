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
	_check(duel.choose(A.BLOCK) and duel.last_exchange[-1]["kind"] == "blockade",
		"Blockade spends the enemy turn telegraphing a charge")
	duel.blockade_next = false


func _basics() -> void:
	var sword := _fixture()
	var shield := _fixture()
	shield.bash = true
	_check(sword.player_hp == 39 and sword.professor_hp == 38 and sword.professor_calc == 0,
		"Actual expedition HP is used and the opponent has no magical energy")
	sword.choose(A.STRIKE)
	shield.choose(A.STRIKE)
	var s: Dictionary = sword.last_exchange[-1]
	var b: Dictionary = shield.last_exchange[-1]
	_check(s.kind == "sword" and b.kind == "shield_bash" and s.damage > 0 and b.damage > 0,
		"Sword and shield are both ordinary physical attacks with different choreography")
	_check(shield.choose(A.BLOCK) and shield.last_exchange[-1]["outcome"] == "block"
		and shield.last_exchange[-1]["damage"] == 0, "One block stops an ordinary shield attack")
	sword.player_dodges = true
	_check(sword.choose(A.BLOCK) and sword.last_exchange[-1]["outcome"] == "dodge",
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
	guarded.player_calc = 0
	guarded.weak_cast_used = true
	var stamina := guarded.player_stamina
	_check(guarded.choose(A.BLOCK) and guarded.last_exchange[-1]["outcome"] == "block"
		and guarded.last_exchange[-1]["damage"] > 0 and guarded.last_exchange[-1]["damage"] < ram.damage,
		"Player block mitigates but does not stop the ram")
	_check(guarded.last_exchange[-1]["braced"] and guarded.wound_hp == 0
		and guarded.last_exchange[-1]["player_stamina"] == stamina - ShieldSkeletonDuel.BRACE_COST
		and guarded.player_stamina == stamina and guarded.exposed_at(0),
		"Without mana, pay for bracing first; then defense restores stamina and leaves a counter")
	_check(guarded.choose(A.STRIKE) and guarded.last_exchange[0].get("counter", false)
		and guarded.last_exchange[0]["damage"] > 0 and not guarded.exposed_at(0),
		"Opening converts the next normal strike into a counter and then expires")
	var last_reserve := _fixture()
	_active_blockade(last_reserve)
	last_reserve.player_stamina = ShieldSkeletonDuel.BRACE_COST
	last_reserve.choose(A.BLOCK)
	_check(last_reserve.last_exchange[-1]["player_stamina"] == 0
		and last_reserve.player_stamina == ProfessorDuel.DEFENSE_RECOVERY and last_reserve.choose(A.STRIKE)
		and last_reserve.last_exchange[0].get("counter", false)
		and last_reserve.player_stamina == ProfessorDuel.DEFENSE_RECOVERY - ProfessorDuel.STRIKE_COST,
		"Last stamina is spent on the brace before recovery; the counter then uses recovered stamina")
	var tired := _fixture()
	_active_blockade(tired)
	tired.player_stamina = 0
	_check(tired.choose(A.BLOCK) and not tired.last_exchange[-1]["braced"]
		and tired.last_exchange[-1]["damage"] < ram.damage and tired.wound_hp > 0
		and tired.player_stamina == ProfessorDuel.DEFENSE_RECOVERY,
		"No stamina to brace this ram; stance still reduces damage, then recovers stamina")
	var nimble := _fixture()
	_active_blockade(nimble)
	nimble.player_dodges = true
	stamina = nimble.player_stamina
	_check(nimble.choose(A.BLOCK) and nimble.last_exchange[-1]["outcome"] == "dodge"
		and nimble.player_stamina == stamina and nimble.wound_hp == 0 and nimble.exposed_at(0),
		"A successful stance dodge avoids ram and costs no brace stamina")
	var late := _fixture()
	_active_blockade(late)
	late.choose(A.BLOCK)
	late.choose(A.BLOCK)
	_check(not late.exposed_at(0) and late.choose(A.STRIKE)
		and not late.last_exchange[0].get("counter", false), "Skipping the counter window consumes it")
	var waiting := _fixture()
	_active_blockade(waiting)
	_check(waiting.phase == P.CHOOSE and waiting.professor_charged
		and waiting.choose(A.STRIKE) and waiting.last_exchange[0]["kind"] == "strike"
		and waiting.last_exchange[-1]["kind"] == "ram", "The armed ram waits for a deliberate player action")
	var doomed := _fixture(38, 4)
	_active_blockade(doomed)
	_check(doomed.choose(A.STRIKE) and doomed.phase == P.DEFEAT and doomed.player_hp == 0,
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
	_check(ordinary.answer(str(ordinary._answer_value), 8500) and not ordinary.last_exchange[0]["interrupted"]
		and ordinary.last_exchange[0]["target_alive"] and ordinary.last_exchange[-1]["kind"] in ["sword", "shield_bash"]
		and not ordinary.last_exchange[0]["shatter"],
		"Weak magical damage does not shatter bones or grant free stuns")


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
