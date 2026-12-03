class_name TurnSystem
extends RefCounted

enum Phase { PLAYER, ENEMIES, COMBAT, FINISHED }

var world: WorldState
var phase: Phase = Phase.PLAYER
var turn_count: int = 0
var combat: CombatSystem
var _math: MathEngine
var _enemy_cursor: int = 0
var _attacked_by_player: EnemyState
var _using_stairs: bool = false


func _init(state: WorldState, arithmetic: MathSettings) -> void:
	world = state
	_math = MathEngine.new(world.seed_value ^ 0x34d2f619, arithmetic)


func move(direction: Vector2i, now_ms: int) -> bool:
	if phase != Phase.PLAYER or not DungeonMap.DIRECTIONS.has(direction):
		return false
	var target: Vector2i = world.player.cell + direction
	if not world.map.is_floor(target):
		return false
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = world.enemy_at(target)
	if _attacked_by_player != null:
		_begin_combat(_attacked_by_player, now_ms)
	else:
		world.player.cell = target
		_using_stairs = target == world.map.exit
		_advance_enemies(now_ms)
	return true


func answer(input: String, now_ms: int) -> CombatSystem.Round:
	if phase != Phase.COMBAT:
		return null
	var round_result: CombatSystem.Round = combat.resolve(input, now_ms)
	match combat.status:
		CombatSystem.Status.DEFEAT:
			phase = Phase.FINISHED
		CombatSystem.Status.VICTORY, CombatSystem.Status.REPELLED:
			combat = null
			_advance_enemies(now_ms)
	return round_result


func _begin_combat(enemy: EnemyState, now_ms: int) -> void:
	phase = Phase.COMBAT
	combat = CombatSystem.new(world.player, enemy, world.balance, _math)
	if combat.quick:
		combat.choose(CombatSystem.Action.ATTACK, now_ms)


func _advance_enemies(now_ms: int) -> void:
	phase = Phase.ENEMIES
	var distances := PackedInt32Array()
	while _enemy_cursor < world.enemies.size():
		var enemy: EnemyState = world.enemies[_enemy_cursor]
		_enemy_cursor += 1
		if enemy.hp == 0 or enemy == _attacked_by_player:
			continue
		var separation: Vector2i = (enemy.cell - world.player.cell).abs()
		if enemy.behavior == EnemyState.Behavior.IDLE and separation.x + separation.y > enemy.profile.detection:
			continue
		if distances.is_empty():
			distances = world.map.distances(world.player.cell)
		var distance: int = distances[world.map.index(enemy.cell)]
		if distance == 1:
			_begin_combat(enemy, now_ms)
			return
		if enemy.behavior == EnemyState.Behavior.IDLE:
			if distance >= 0 and distance <= enemy.profile.detection:
				enemy.behavior = EnemyState.Behavior.ALERT
			continue
		if distance < 2:
			continue
		enemy.behavior = EnemyState.Behavior.CHASE
		for direction in DungeonMap.DIRECTIONS:
			var target: Vector2i = enemy.cell + direction
			if world.map.is_floor(target) and distances[world.map.index(target)] == distance - 1 and world.enemy_at(target) == null:
				enemy.cell = target
				break
	_attacked_by_player = null
	if _using_stairs:
		world.descend()
		_using_stairs = false
	phase = Phase.PLAYER
