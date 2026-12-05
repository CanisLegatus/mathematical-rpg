extends SceneTree

const SETTINGS: DungeonSettings = preload("res://data/dungeon.tres")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const ARITHMETIC: MathSettings = preload("res://data/arithmetic.tres")
const REGULAR: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_dungeons()
	_test_math()
	_test_turns_and_quick_combat()
	_test_full_combat()
	_test_progression_and_defeat()
	_test_floor_transition()
	_test_run()
	print("%d checks, %d failures" % [_checks, _failures])
	quit(int(_failures != 0))


func _check(ok: bool, caption: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + caption)


func _test_dungeons() -> void:
	var signatures := {}
	for seed_value in range(-600, 600):
		var map: DungeonMap = WorldGenerator.generate(SETTINGS, seed_value)
		var replay: DungeonMap = WorldGenerator.generate(SETTINGS, seed_value)
		var label: String = "seed %d" % seed_value
		_check(map.tiles == replay.tiles and map.rooms == replay.rooms and map.start == replay.start
			and map.exit == replay.exit and map.enemy_spawns == replay.enemy_spawns, "reproduce " + label)
		signatures[hash(map.tiles)] = true
		_check_map(map, SETTINGS, label)
	_check(signatures.size() >= 1190, "map diversity")
	for room_count in [4, 5, 10, 25, 36]:
		for density in [0.1, 1.0]:
			for connectivity in [0.0, 1.0]:
				var settings := DungeonSettings.new()
				settings.size = Vector2i(1, 29)
				settings.room_count = room_count
				settings.density = density
				settings.connectivity = connectivity
				settings.enemy_count = 12
				_check_map(WorldGenerator.generate(settings, room_count), settings, "settings at boundary")
	print("Dungeons: 1,200 seeds, deterministic replay, 20 settings combinations")


func _check_map(map: DungeonMap, settings: DungeonSettings, label: String) -> void:
	var steps: PackedInt32Array = map.distances(map.start)
	_check(map.start != map.exit and map.is_floor(map.exit) and steps[map.index(map.exit)] > 0, "exit " + label)
	_check(map.rooms.size() == settings.room_count, "room count " + label)
	for center in map.rooms:
		_check(map.is_floor(center) and steps[map.index(center)] >= 0, "room accessible " + label)
	var disconnected: int = 0
	var leaves: int = 0
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			if not map.is_floor(cell):
				continue
			disconnected += int(steps[map.index(cell)] < 0)
			var neighbors: int = 0
			for direction in DungeonMap.DIRECTIONS:
				neighbors += int(map.is_floor(cell + direction))
			leaves += int(neighbors == 1)
	_check(disconnected == 0 and leaves > 0, "every floor reachable and a dead end exists " + label)
	var used := {map.start: true, map.exit: true}
	_check(map.enemy_spawns.size() == settings.enemy_count, "enemy count " + label)
	for spawn in map.enemy_spawns:
		_check(not used.has(spawn) and map.is_floor(spawn) and steps[map.index(spawn)] >= 5, "valid enemy spawn " + label)
		used[spawn] = true


@warning_ignore("integer_division")
func _test_math() -> void:
	var engine := MathEngine.new(42, ARITHMETIC)
	var replay := MathEngine.new(42, ARITHMETIC)
	var seen := {}
	for i in range(3600):
		var rank: int = i % 9 + 1
		var trial: MathEngine.Trial = engine.begin(rank, 10.0, 1000)
		var problem: MathEngine.Problem = trial.problem
		var repeated: MathEngine.Problem = replay.generate(rank)
		_check(problem.expression() == repeated.expression(), "math replay")
		seen[problem.operation] = true
		var truth: int
		match problem.operation:
			MathEngine.Operation.ADD:
				truth = problem.left + problem.right
			MathEngine.Operation.SUBTRACT:
				truth = problem.left - problem.right
			MathEngine.Operation.MULTIPLY:
				truth = problem.left * problem.right
			MathEngine.Operation.DIVIDE:
				_check(problem.right > 0 and problem.left % problem.right == 0, "exact division")
				truth = problem.left / problem.right
		_check(truth >= 0 and truth == problem.answer, "correct mathematical identity")
		var result: MathEngine.Result = engine.evaluate(trial, str(truth), 3500)
		_check(result.outcome == MathEngine.Outcome.CORRECT and result.elapsed_ms == 2500
			and is_equal_approx(result.elapsed_fraction, 0.25), "accept integer and measure time")
		_check(engine.evaluate(trial, str(truth + 1), 10999).outcome == MathEngine.Outcome.WRONG, "reject wrong answer")
		_check(engine.evaluate(trial, str(truth), 11000).outcome == MathEngine.Outcome.TIMEOUT, "exact deadline")
	_check(seen.size() == 4, "all four operations")
	var custom := MathSettings.new()
	custom.minimum_operand = 15
	custom.addition_start = 15
	var limited: MathEngine.Trial = MathEngine.new(7, custom).begin(1, 2.5, 0)
	_check(limited.problem.left == 15 and limited.problem.right == 15, "configured operand range")
	for input in ["-1", "+1", "", "0.0", "2e0", "7x", "999999999999999999"]:
		_check(engine.evaluate(limited, input, 1).outcome == MathEngine.Outcome.WRONG, "reject malformed integer " + input)
	print("Math: 3,600 trials, four operations, range, validation and timing")


func _fixture() -> WorldState:
	var world := WorldState.new(1, BALANCE, SETTINGS, REGULAR, ELITE)
	world.map = DungeonMap.new(Vector2i(10, 5))
	for x in range(1, 9):
		world.map.carve(Vector2i(x, 2))
	world.map.start = Vector2i(1, 2)
	world.map.exit = Vector2i(8, 2)
	world.player.cell = world.map.start
	world.enemies.clear()
	return world


func _test_turns_and_quick_combat() -> void:
	var world: WorldState = _fixture()
	var first := EnemyState.new(REGULAR, Vector2i(5, 2), 1, false, BALANCE)
	var second := EnemyState.new(REGULAR, Vector2i(7, 2), 1, false, BALANCE)
	world.enemies.assign([first, second])
	var turns := TurnSystem.new(world, ARITHMETIC)
	_check(not turns.move(Vector2i.UP, 100) and turns.turn_count == 0 and first.behavior == EnemyState.Behavior.IDLE,
		"blocked movement consumes no turn")
	_check(turns.move(Vector2i.RIGHT, 100) and world.player.cell == Vector2i(2, 2)
		and first.behavior == EnemyState.Behavior.ALERT and first.cell == Vector2i(5, 2), "player moves, enemy detects")
	_check(turns.move(Vector2i.RIGHT, 200) and first.cell == Vector2i(4, 2) and second.cell == Vector2i(6, 2), "enemies move once")
	_check(turns.move(Vector2i.RIGHT, 300) and turns.combat != null, "contact starts combat")
	var original: CombatSystem = turns.combat
	var hp: int = world.player.hp
	_check(original.quick and not turns.move(Vector2i.LEFT, 350) and turns.turn_count == 3 and second.cell == Vector2i(6, 2), "world freezes in quick combat")
	var wrong: CombatSystem.Round = turns.answer("bad", 400)
	_check((wrong.damage_received > 0 or wrong.enemy_missed) and world.player.hp == hp - wrong.damage_received
		and first.hp == first.max_hp and second.cell == Vector2i(5, 2), "wrong quick answer gives one counterattack and resumes enemy phase")
	_check(turns.move(Vector2i.RIGHT, 500), "retry quick encounter")
	var win: CombatSystem.Round = turns.answer(str(turns.combat.trial.problem.answer), 510)
	_check(win.damage_dealt == REGULAR.health and first.behavior == EnemyState.Behavior.DEAD
		and world.player.experience == REGULAR.experience, "one correct answer defeats weak foe and awards XP")
	_check(turns.combat == null and turns.answer("2", 520) == null and world.player.experience == REGULAR.experience, "no duplicated reward")
	_check(turns.move(Vector2i.RIGHT, 600) and turns.combat != null and turns.combat.enemy == second,
		"adjacent enemy can start combat in enemy phase")
	var deadline: int = turns.combat.trial.started_ms + turns.combat.trial.duration_ms
	var timeout: CombatSystem.Round = turns.answer(str(turns.combat.trial.problem.answer), deadline)
	_check(timeout.answer == MathEngine.Outcome.TIMEOUT and timeout.damage_received > 0, "timeout counterattack")


func _test_full_combat() -> void:
	var world: WorldState = _fixture()
	var elite := EnemyState.new(ELITE, Vector2i(2, 2), 1, true, BALANCE)
	var other := EnemyState.new(REGULAR, Vector2i(4, 2), 1, false, BALANCE)
	world.enemies.assign([elite, other])
	var turns := TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(Vector2i.RIGHT, 100) and not turns.combat.quick and turns.combat.trial == null, "full encounter awaits action")
	var combat: CombatSystem = turns.combat
	_check(combat.choose(CombatSystem.Action.GUARD, 200) and not combat.choose(CombatSystem.Action.POWER, 201),
		"action locked when challenge starts")
	var normal_seconds: int = combat.trial.duration_ms
	var guard: CombatSystem.Round = turns.answer(str(combat.trial.problem.answer), 5200)
	var bounds := PhysicalAttack.bounds(elite.strength, elite.level, PhysicalAttack.Move.STRIKE)
	var max_open := PhysicalAttack.mitigate(bounds.y, world.player.defense)
	var max_guarded := maxi(BALANCE.minimum_damage, floori(max_open * BALANCE.guard_multiplier))
	_check(guard.damage_dealt == 0 and guard.damage_received <= max_guarded and max_guarded < max_open,
		"successful guard caps any successful damage roll at the reduced range")
	_check(other.behavior == EnemyState.Behavior.IDLE and turns.turn_count == 1 and elite.hp == elite.max_hp, "no world turns during full fight")
	_check(combat.choose(CombatSystem.Action.POWER, 5300) and combat.trial.duration_ms > normal_seconds, "power challenge has higher difficulty")
	var power: CombatSystem.Round = turns.answer(str(combat.trial.problem.answer), 5310)
	_check(power.damage_dealt == roundi(world.player.strength * BALANCE.power_multiplier) + BALANCE.fast_bonus
		and power.damage_received <= max_open, "fast successful power attack followed by a bounded counterattack")
	var before_hp: int = elite.hp
	combat.choose(CombatSystem.Action.ATTACK, 5400)
	var miss: CombatSystem.Round = turns.answer("bad", 5410)
	_check(miss.damage_dealt == 0 and (miss.enemy_missed or miss.damage_received in range(1, max_open + 1))
		and elite.hp == before_hp, "wrong full answer gives no damage and allows a counterattack")
	for i in range(10):
		if turns.combat != combat:
			break
		combat.choose(CombatSystem.Action.ATTACK, 6000 + i * 400)
		turns.answer(str(combat.trial.problem.answer), 6010 + i * 400)
	_check(combat.status == CombatSystem.Status.VICTORY and elite.hp == 0 and world.player.hp > 0
		and world.player.experience == elite.experience and other.behavior == EnemyState.Behavior.ALERT, "elite victory resumes queued enemies")
	_check(combat.resolve("0", 20000) == null and world.player.experience == elite.experience, "resolved combat cannot reward again")


func _test_progression_and_defeat() -> void:
	var world: WorldState = _fixture()
	var player: PlayerState = world.player
	var levels: int = ProgressionSystem.award(player, BALANCE.initial_experience_target * 2 + BALANCE.experience_target_growth + 2, BALANCE)
	_check(levels == 2 and player.level == 3 and player.experience == 2, "multiple level-ups with carry")
	_check(player.max_hp == BALANCE.initial_health + 2 * BALANCE.health_growth and player.hp == player.max_hp
		and player.strength == BALANCE.initial_strength + 2 * BALANCE.strength_growth
		and player.defense == BALANCE.initial_defense + 2 * BALANCE.defense_growth
		and player.intellect == BALANCE.initial_intellect + 2 * BALANCE.intellect_growth
		and player.agility == BALANCE.initial_agility + 2 * BALANCE.agility_growth, "automatic stat gains")
	player.hp = 1
	world.enemies.append(EnemyState.new(ELITE, Vector2i(2, 2), 1, true, BALANCE))
	var turns := TurnSystem.new(world, ARITHMETIC)
	turns.move(Vector2i.RIGHT, 1)
	turns.combat.choose(CombatSystem.Action.GUARD, 1)
	turns.answer("bad", 2)
	_check(turns.phase == TurnSystem.Phase.FINISHED and player.hp == 0 and not turns.move(Vector2i.RIGHT, 3)
		and turns.answer("0", 4) == null and player.experience == 2, "defeat prevents moves and awards no experience")
	var restart := TurnSystem.new(_fixture(), ARITHMETIC)
	_check(restart.phase == TurnSystem.Phase.PLAYER and restart.world.player.hp == BALANCE.initial_health, "new run resets state")


func _test_floor_transition() -> void:
	var world: WorldState = _fixture()
	var old_map: DungeonMap = world.map
	world.player.cell = Vector2i(7, 2)
	world.player.hp = 4
	world.player.experience = 8
	var turns := TurnSystem.new(world, ARITHMETIC)
	turns.move(Vector2i.RIGHT, 10)
	_check(world.map != old_map and world.floor_number == 2 and world.player.cell == world.map.start, "stairs generate a new map")
	_check(world.player.hp == 4 + BALANCE.recovery_per_floor and world.player.experience == 8
		and turns.turn_count == 1 and world.enemies.size() == SETTINGS.enemy_count, "floor preserves progress, recovers health and replaces population")
	var replay: WorldState = _fixture()
	replay.descend()
	_check(world.map.tiles == replay.map.tiles and world.map.exit == replay.map.exit, "floor seed deterministic")


func _test_run() -> void:
	var world := WorldState.new(42, BALANCE, SETTINGS, REGULAR, ELITE)
	var turns := TurnSystem.new(world, ARITHMETIC)
	var now_ms: int = 100
	for move_index in range(350):
		if world.floor_number >= 4 or turns.phase == TurnSystem.Phase.FINISHED:
			break
		var distances: PackedInt32Array = world.map.distances(world.map.exit)
		var current: int = distances[world.map.index(world.player.cell)]
		for direction in DungeonMap.DIRECTIONS:
			var target: Vector2i = world.player.cell + direction
			if world.map.is_floor(target) and distances[world.map.index(target)] == current - 1:
				now_ms += 100
				turns.move(direction, now_ms)
				break
		while turns.phase == TurnSystem.Phase.COMBAT:
			if turns.combat.trial == null:
				# Use the timed power attack in a full fight instead of assuming
				# every ordinary strike lands for the same amount.
				turns.combat.choose(CombatSystem.Action.POWER, now_ms)
			now_ms += 1000
			turns.answer(str(turns.combat.trial.problem.answer), now_ms)
	_check(world.floor_number >= 4 and world.player.level >= 2 and world.player.hp > 0, "complete scripted run through three floors with correct answers")
	print("Turns, both battle modes, damage, rewards, defeat, restart and multi-floor run")
