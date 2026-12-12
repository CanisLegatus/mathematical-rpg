extends SceneTree
## Rules unit checks plus a real arena entry-point check. Seeded inputs make
## distributions reproducible while exercising the same random path as the game.

const BALANCE: GameBalance = preload("res://data/balance.tres")

class PracticeDuel extends ProfessorDuel:
	func _enemy_action() -> EnemyAction:
		return EnemyAction.BOOK

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_hit_odds()
	_damage_windows()
	_practice_exchange()
	_shield_encounter()
	_simple_arena()
	await _simple_arena_ui()
	if _failures == 0:
		print("PHYSICAL_ATTACKS_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _hit_odds() -> void:
	var fresh := PhysicalAttack.hit_chance(2.0, 2.0, 1.0, 1.0)
	_check(PhysicalAttack.hit_chance(4.0, 2.0, 1.0, 1.0) > fresh, "Agile attacker lands more")
	_check(PhysicalAttack.hit_chance(2.0, 4.0, 1.0, 1.0) < fresh, "Agile defender dodges more")
	_check(PhysicalAttack.hit_chance(2.0, 2.0, 0.0, 1.0) < fresh, "Exhaustion reduces hit odds")
	_check(PhysicalAttack.hit_chance(2.0, 2.0, 1.0, 0.0) > fresh, "Exhausted target dodges less")
	_check(PhysicalAttack.hit_chance(2.0, 2.0, 1.0, 1.0, true) < fresh, "Defensive stance improves avoidance")


func _damage_windows() -> void:
	var window := PhysicalAttack.bounds(9.0, 1, PhysicalAttack.Move.STRIKE)
	var strong := PhysicalAttack.bounds(15.0, 1, PhysicalAttack.Move.STRIKE)
	var leveled := PhysicalAttack.bounds(9.0, 7, PhysicalAttack.Move.STRIKE)
	var sword := PhysicalAttack.bounds(9.0, 1, PhysicalAttack.Move.SWORD)
	var bash := PhysicalAttack.bounds(9.0, 1, PhysicalAttack.Move.SHIELD)
	var ram := PhysicalAttack.bounds(9.0, 1, PhysicalAttack.Move.RAM)
	_check(strong.x > window.x and strong.y > window.y, "Strength shifts both damage bounds")
	_check(leveled.x > window.x and leveled.y > window.y, "Level shifts both damage bounds")
	_check(sword != bash and ram.x > sword.y and ram.x > bash.y,
		"Sword differs from shield and even a weak ram exceeds an ordinary hit")
	var rng := RandomNumberGenerator.new()
	rng.seed = 789
	var tired := 0
	var fresh := 0
	var valid := true
	var tired_samples := {}
	var fresh_samples := {}
	for i in range(1000):
		var unit := rng.randf()
		var exhausted := PhysicalAttack.damage_roll(window, 0.0, unit)
		var energetic := PhysicalAttack.damage_roll(window, 1.0, unit)
		valid = valid and exhausted in range(window.x, window.y + 1) and energetic in range(window.x, window.y + 1)
		tired += exhausted
		fresh += energetic
		tired_samples[exhausted] = true
		fresh_samples[energetic] = true
	_check(valid and fresh > tired + 1800, "Fatigue shifts expected damage within one bounded window")
	_check(tired_samples.size() > 5 and fresh_samples.size() > 5,
		"Both energy extremes still generate genuine variation")
	_check(PhysicalAttack.mitigate(20, 3) == 17 and PhysicalAttack.mitigate(20, 0, true) == 0
		and PhysicalAttack.mitigate(20, 3, true, true) == 5,
		"Armor and defensive mitigation are evaluated after rolled damage")


func _practice_exchange() -> void:
	var felt := {}
	var player_misses := 0
	var book_misses := 0
	var fresh_player_damage := 0
	var tired_player_damage := 0
	for seed in range(256):
		var player := PlayerState.new(BALANCE)
		var fresh := PracticeDuel.new(player, seed)
		var tired := PracticeDuel.new(player, seed)
		tired.player_stamina = ProfessorDuel.STRIKE_COST
		fresh.choose(ProfessorDuel.Action.STRIKE)
		tired.choose(ProfessorDuel.Action.STRIKE)
		var attack: Dictionary = fresh.last_exchange[0]
		var response: Dictionary = fresh.last_exchange[1]
		player_misses += int(attack.outcome == "dodge")
		book_misses += int(response.outcome == "dodge")
		fresh_player_damage += int(attack.damage)
		tired_player_damage += int(tired.last_exchange[0].damage)
		if attack.damage > 0:
			felt[attack.damage] = true
	_check(felt.size() > 5 and player_misses > 0 and book_misses > 0,
		"Both cinematic physical attackers can miss and damage changes between rolls")
	_check(fresh_player_damage > tired_player_damage + 400,
		"Stamina affects damage and accuracy through the ordinary action in a real exchange")


func _shield_encounter() -> void:
	var player := PlayerState.new(BALANCE)
	var profile := EnemyProfile.new()
	profile.health = 90
	var skeleton := EnemyState.new(profile, Vector2i.RIGHT, 1, false, BALANCE)
	var duel := ShieldSkeletonDuel.new(player, skeleton, 13)
	duel.choose(ProfessorDuel.Action.BLOCK)
	_check(skeleton.field_battle_stamina == skeleton.field_stamina_max() - 1,
		"A real skeleton attack spends stamina even when it started full")


func _simple_arena() -> void:
	var player := PlayerState.new(BALANCE)
	var profile := EnemyProfile.new()
	profile.health = 90
	var enemy := EnemyState.new(profile, Vector2i.RIGHT, 1, false, BALANCE)
	var battle := CombatSystem.new(player, enemy, BALANCE, MathEngine.new(54, MathSettings.new()), 81, true)
	var action := CombatSystem.Action.ATTACK
	_check(battle.choose(action, 100) and battle.trial == null and battle.immediate_action_pending()
		and not battle.choose(CombatSystem.Action.POWER, 100), "Simple arena physical attacks execute without an arithmetic prompt")
	var strike := battle.resolve("", 100)
	_check(strike != null and strike.answer == MathEngine.Outcome.CORRECT and player.stamina_spent == 1
		and (strike.attack_missed or strike.damage_dealt > 0) and not battle.immediate_action_pending(),
		"Immediate physical attack resolves exactly once with the same accuracy and stamina rules")
	action = CombatSystem.Action.GUARD
	_check(battle.choose(action, 200) and battle.trial == null and battle.immediate_action_pending(),
		"Simple arena guard is also a turn without an arithmetic prompt")
	var guard := battle.resolve("", 200)
	_check(guard != null and guard.damage_received == 0 and guard.stamina_restored == 1 and player.stamina_spent == 0, "Immediate guard blocks a hit and restores stamina")
	_check(battle.choose(CombatSystem.Action.POWER, 300) and battle.trial != null and not battle.immediate_action_pending(),
		"The timed magic input remains separate from physical attacks")



func _simple_arena_ui() -> void:
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://physical-attacks-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start(false)
	var world: WorldState = game._turns.world
	var room := DungeonMap.new(Vector2i(17, 11))
	room.biome = RoomCatalog.Biome.SALT
	room.start = Vector2i(5, 5)
	room.exit = WorldState.NO_EXIT
	for y in range(2, 9):
		for x in range(2, 15):
			room.carve(Vector2i(x, y))
	var enemy := EnemyState.new(game.SKELETON, room.start + Vector2i.RIGHT, 1, false, BALANCE)
	enemy.hp = 100
	enemy.max_hp = 100
	world.map = room
	world.player.cell = room.start
	world.enemies.assign([enemy])
	world.reveal_from_player()
	game._refresh()
	game._move(Vector2i.RIGHT)
	var combat: CombatSystem = game._turns.combat
	var view: BattleView = game._battle
	_check(combat != null and view.visible and not view._keypad.visible, "A non-starter encounter opens the normal controls, not a keypad")
	if combat != null:
		(view._actions.get_child(0) as Button).pressed.emit()
		_check(combat.trial == null and enemy.field_battle_stamina >= 0 and not view._keypad.visible,
			"Tapping the normal attack resolves the round immediately in the game")
		var before := world.player.hp
		(view._actions.get_child(2) as Button).pressed.emit()
		_check(combat.trial == null and world.player.hp == before and not view._keypad.visible,
			"Tapping the ordinary guard spends a round without typing")
		(view._actions.get_child(1) as Button).pressed.emit()
		_check(combat.trial != null and view._keypad.visible and view._timer.visible,
			"Tapping a spell is what opens the timed answer controls")
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
