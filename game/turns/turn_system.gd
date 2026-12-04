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
	if phase != Phase.PLAYER:
		return false
	if can_cross_broken_gateway():
		var outward: Vector3i = world.map.portals[world.player.cell] - world.coordinates
		if outward.z == 0 and direction == Vector2i(outward.x, outward.y) and cross_broken_gateway():
			return true
	var target: Vector2i = world.player.cell + direction
	if (target == world.map.mentor_cell and world.map.contains(target)) or not world.map.can_step(world.player.cell, target, world.traversal_occupancy(), true):
		return false
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = world.enemy_at(target)
	if _attacked_by_player != null:
		_begin_combat(_attacked_by_player, now_ms)
	else:
		world.player.cell = target
		world.reveal_from_player()
		if world.transition_via(target):
			return true
		_using_stairs = world.global_map == null and target == world.map.exit
		_advance_enemies(now_ms)
	return true


func act_on_door(cell: Vector2i, action: int, now_ms: int) -> bool:
	if phase != Phase.PLAYER or not DungeonMap.DIRECTIONS.has(cell - world.player.cell):
		return false
	var door := world.map.door_at(cell)
	if door == null or not door.allows(action):
		return false
	match action:
		DungeonDoor.Action.OPEN:
			var away := cell - world.player.cell
			if away == door.axis or away == -door.axis:
				door.swing_direction = away
			door.state = DungeonDoor.State.OPEN
		DungeonDoor.Action.CLOSE:
			if world.player.cell == cell or world.enemy_at(cell) != null:
				return false
			door.state = DungeonDoor.State.CLOSED
		DungeonDoor.Action.BREAK:
			if world.enemy_at(cell) != null:
				return false
			door.state = DungeonDoor.State.BROKEN
			# The charge lands in the opening. Unlike a walking step, this
			# action never activates an exterior portal or a staircase.
			world.player.cell = cell
		_:
			return false
	world.reveal_from_player()
	_spend_action_turn(now_ms)
	return true


func can_cross_broken_gateway() -> bool:
	if phase != Phase.PLAYER or world.global_map == null:
		return false
	var cell := world.player.cell
	var door := world.map.door_at(cell)
	return door != null and door.state == DungeonDoor.State.BROKEN and world.map.portals.has(cell)


func cross_broken_gateway() -> bool:
	if not can_cross_broken_gateway() or not world.transition_via(world.player.cell, true):
		return false
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = null
	return true


func wait_turn(now_ms: int) -> bool:
	if phase != Phase.PLAYER:
		return false
	_spend_action_turn(now_ms)
	return true


func _spend_action_turn(now_ms: int) -> void:
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = null
	_advance_enemies(now_ms)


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
	var occupied := world.traversal_occupancy()
	var player_cell := world.player.cell
	# Pursuers can engage a hero at a doorway, but do not occupy a paired
	# arrival cell or travel through sectors while their sector is inactive.
	for gate: Vector2i in world.map.portals:
		if gate != player_cell:
			occupied[gate] = true
	while _enemy_cursor < world.enemies.size():
		var enemy: EnemyState = world.enemies[_enemy_cursor]
		_enemy_cursor += 1
		if enemy.hp == 0 or enemy == _attacked_by_player:
			continue
		var separation: Vector2i = (enemy.cell - player_cell).abs()
		if enemy.behavior == EnemyState.Behavior.IDLE and maxi(separation.x, separation.y) > enemy.profile.detection:
			continue
		if distances.is_empty():
			distances = world.map.movement_distances(player_cell)
		var distance: int = distances[world.map.index(enemy.cell)]
		if distance == 1 and world.map.can_step(enemy.cell, player_cell, occupied):
			_begin_combat(enemy, now_ms)
			return
		if enemy.behavior == EnemyState.Behavior.IDLE:
			if distance >= 0 and distance <= enemy.profile.detection:
				enemy.behavior = EnemyState.Behavior.ALERT
			continue
		if distance < 1:
			continue
		enemy.behavior = EnemyState.Behavior.CHASE
		var destination := _pursuit_step(enemy.cell, player_cell, distances, distance, occupied)
		if destination != enemy.cell:
			occupied.erase(enemy.cell)
			enemy.cell = destination
			occupied[enemy.cell] = true

	_attacked_by_player = null
	if _using_stairs:
		world.descend()
		_using_stairs = false
	phase = Phase.PLAYER


func _pursuit_step(cell: Vector2i, player_cell: Vector2i, distances: PackedInt32Array,
		distance: int, occupied: Dictionary) -> Vector2i:
	# Reuse one terrain distance field for all pursuers. If a mob blocks every
	# shortest step, find a legal detour instead of stopping at a diagonal choke point.
	for direction in DungeonMap.MOVE_DIRECTIONS:
		var target := cell + direction
		if target != player_cell and world.map.can_step(cell, target, occupied) \
				and distances[world.map.index(target)] == distance - 1:
			return target
	occupied.erase(cell)
	var detour := ExplorationMap.path(world.map, cell, player_cell, occupied)
	occupied[cell] = true
	return detour[0] if not detour.is_empty() and detour[0] != player_cell else cell
