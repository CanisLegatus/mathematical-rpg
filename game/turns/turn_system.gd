class_name TurnSystem
extends RefCounted

enum Phase { PLAYER, ENEMIES, COMBAT, FINISHED, STANDOFF }
enum Rest { CONTINUES, STOPPED, SAFE_LIMIT, DANGER }
const REST_PERCENT_PER_TURN := 0.04

var world: WorldState
var phase: Phase = Phase.PLAYER
var turn_count: int = 0
var combat: CombatSystem
var skeleton_duel: ShieldSkeletonDuel
var _cinematic_encounters := false
var _field_encounters := false
var field_encounter: FieldEncounter
var escape_arrival: Array[Vector2i] = []
var _math: MathEngine
var _enemy_cursor: int = 0
var _patrol_round: SkeletonPatrols
var _attacked_by_player: EnemyState
var _using_stairs: bool = false
var resting := false


func _init(state: WorldState, arithmetic: MathSettings, cinematic_encounters := false, field_encounters := false) -> void:
	world = state
	_cinematic_encounters = cinematic_encounters
	_field_encounters = field_encounters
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
	stop_rest()
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = world.enemy_at(target)
	if _attacked_by_player != null:
		_begin_combat(_attacked_by_player, now_ms)
	else:
		_recover_on_field()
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
	stop_rest()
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
	if not can_cross_broken_gateway():
		return false
	stop_rest()
	if not world.transition_via(world.player.cell, true):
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


func begin_rest() -> int:
	if phase != Phase.PLAYER or resting:
		return Rest.STOPPED
	if world.player.hp >= world.player.recoverable_hp():
		return Rest.SAFE_LIMIT
	if world.rest_threat_visible():
		return Rest.DANGER
	resting = true
	world.set_rest_sight(true)
	return Rest.CONTINUES


func stop_rest() -> void:
	resting = false
	world.set_rest_sight(false)


func rest_turn(now_ms: int) -> int:
	if not resting:
		return Rest.STOPPED
	if phase != Phase.PLAYER or world.rest_threat_visible():
		stop_rest()
		return Rest.DANGER
	# Use the same exact turn as Wait, including all resident movements,
	# patrol spawns, stamina recovery and normal ambush logic.
	if not wait_turn(now_ms) or phase != Phase.PLAYER or world.rest_threat_visible():
		stop_rest()
		return Rest.DANGER
	world.player.heal(maxi(1, ceili(float(world.player.max_hp) * REST_PERCENT_PER_TURN)))
	if world.player.hp >= world.player.recoverable_hp():
		stop_rest()
		return Rest.SAFE_LIMIT
	return Rest.CONTINUES


func use_medkit(cell: Vector2i, now_ms: int) -> bool:
	if phase != Phase.PLAYER or not world.map.medkits.has(cell):
		return false
	if cell != world.player.cell and not DungeonMap.DIRECTIONS.has(cell - world.player.cell):
		return false
	if world.player.hp == world.player.max_hp and world.player.wound_hp == 0:
		return false
	stop_rest()
	world.map.medkits.erase(cell)
	world.player.use_medkit()
	_spend_action_turn(now_ms)
	return true


func collect_medkit(cell: Vector2i, now_ms: int) -> bool:
	if phase != Phase.PLAYER or not world.map.medkits.has(cell):
		return false
	if cell != world.player.cell and not DungeonMap.DIRECTIONS.has(cell - world.player.cell):
		return false
	if not world.player.inventory.add("medkit"):
		return false
	stop_rest()
	world.map.medkits.erase(cell)
	_spend_action_turn(now_ms)
	return true


func use_carried_medkit(now_ms: int) -> bool:
	if phase != Phase.PLAYER or (world.player.hp == world.player.max_hp and world.player.wound_hp == 0):
		return false
	if not world.player.inventory.consume("medkit"):
		return false
	stop_rest()
	world.player.use_medkit()
	_spend_action_turn(now_ms)
	return true


func change_equipment(id: String, put_on: bool, now_ms: int) -> bool:
	if phase != Phase.PLAYER:
		return false
	var inventory := world.player.inventory
	var changed := inventory.equip(id) if put_on else inventory.unequip(id)
	if not changed:
		return false
	stop_rest()
	_spend_action_turn(now_ms)
	return true


func _spend_action_turn(now_ms: int) -> void:
	_recover_on_field()
	turn_count += 1
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = null
	_advance_enemies(now_ms)


func answer(input: String, now_ms: int) -> CombatSystem.Round:
	if phase != Phase.COMBAT or combat == null:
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
	stop_rest()
	phase = Phase.COMBAT
	# Other biomes retain their existing opponents; the first cinematic enemy
	# belongs to the classic dungeon, not every faction sharing base stats.
	if _cinematic_encounters and world.map.biome == RoomCatalog.Biome.STARTER \
			and enemy.profile in [world.regular_profile, world.elite_profile]:
		combat = null
		if _field_encounters:
			field_encounter = FieldEncounter.new(world, enemy, enemy == _attacked_by_player)
			phase = Phase.STANDOFF
			return
		var allies := _skeleton_allies(enemy)
		_prepare_shield_skeleton(enemy)
		for ally: EnemyState in allies:
			_prepare_shield_skeleton(ally)
		var seed_value := world.seed_value ^ (turn_count * 0x31a72) ^ (enemy.cell.x * 139 + enemy.cell.y * 2197)
		skeleton_duel = ShieldSkeletonDuel.new(world.player, enemy, seed_value, 1, 2, 1, allies)
		return
	skeleton_duel = null
	combat = CombatSystem.new(world.player, enemy, world.balance, _math, world.seed_value ^ (turn_count * 0x31a72) ^ world.map.index(enemy.cell))
	if combat.quick:
		combat.choose(CombatSystem.Action.ATTACK, now_ms)


func _recover_on_field() -> void:
	if _field_encounters:
		world.player.stamina_spent = maxi(0, world.player.stamina_spent - 1)


func begin_field_flee(now_ms: int) -> bool:
	return phase == Phase.STANDOFF and field_encounter != null and field_encounter.begin_flee(_math, now_ms)


func resolve_field_flee(answer_text: String, now_ms: int) -> int:
	if phase != Phase.STANDOFF or field_encounter == null or field_encounter.trial == null:
		return -1
	var encounter := field_encounter
	var result := MathEngine.evaluate(encounter.trial, answer_text, now_ms)
	var retreat := encounter.retreat_path()
	if result.outcome != MathEngine.Outcome.CORRECT or retreat.is_empty():
		_commence_field_duel(&"failed_flee")
		return 0
	encounter.advance_foes()
	_patrol_round = null
	for enemy: EnemyState in encounter.roster:
		enemy.behavior = EnemyState.Behavior.CHASE
	escape_arrival.assign(retreat)
	world.player.cell = retreat[-1]
	_using_stairs = false
	_attacked_by_player = null
	field_encounter = null
	phase = Phase.PLAYER
	world.reveal_from_player()
	return 1


func accept_field_combat() -> bool:
	if phase != Phase.STANDOFF or field_encounter == null or field_encounter.trial != null:
		return false
	_commence_field_duel(&"player" if field_encounter.player_initiated else &"enemy")
	return true


func _commence_field_duel(mode: StringName) -> void:
	var encounter := field_encounter
	var enemy := encounter.leader
	var allies: Array[EnemyState] = []
	allies.assign(encounter.roster.slice(1))
	encounter.advance_foes()
	for participant: EnemyState in encounter.roster:
		_prepare_shield_skeleton(participant)
	var seed_value := world.seed_value ^ (turn_count * 0x31a72) ^ (enemy.cell.x * 139 + enemy.cell.y * 2197)
	skeleton_duel = ShieldSkeletonDuel.new(world.player, enemy, seed_value, 1, 2, 1, allies, encounter.friendlies)
	skeleton_duel.begin_initiative(mode, world.player.stamina_spent)
	phase = Phase.COMBAT
	field_encounter = null


func _skeleton_allies(enemy: EnemyState) -> Array[EnemyState]:
	var nearby: Array[EnemyState] = []
	for candidate: EnemyState in world.enemies:
		if candidate == enemy or candidate.hp <= 0 or candidate.profile not in [world.regular_profile, world.elite_profile]:
			continue
		if (candidate.cell - enemy.cell).length_squared() > 16 or (candidate.cell - world.player.cell).length_squared() > 25:
			continue
		if world._visible_from(world.player.cell, candidate.cell) and world._visible_from(enemy.cell, candidate.cell):
			nearby.append(candidate)
	nearby.sort_custom(func(a: EnemyState, b: EnemyState) -> bool:
		var da := (a.cell - world.player.cell).length_squared()
		var db := (b.cell - world.player.cell).length_squared()
		return da < db or (da == db and world.map.index(a.cell) < world.map.index(b.cell)))
	nearby.resize(mini(nearby.size(), 2))
	return nearby


func _prepare_shield_skeleton(enemy: EnemyState) -> void:
	enemy.behavior = EnemyState.Behavior.FIGHT
	# Preserve the health fraction of older saves from before the shielded archetype.
	var minimum_hp := 30 + 3 * maxi(enemy.level - 1, 0)
	if enemy.max_hp < minimum_hp:
		enemy.hp = maxi(1, roundi(float(enemy.hp) / maxi(1, enemy.max_hp) * minimum_hp))
		enemy.max_hp = minimum_hp


func finish_skeleton_duel(now_ms: int) -> int:
	if skeleton_duel == null or phase != Phase.COMBAT:
		return -1
	var duel := skeleton_duel
	if duel.phase not in [ProfessorDuel.Phase.VICTORY, ProfessorDuel.Phase.DEFEAT]:
		return -1
	world.player.wound_hp = duel.wound_hp
	world.player.hp = mini(duel.player_hp, world.player.recoverable_hp())
	if _field_encounters:
		world.player.stamina_spent = maxi(0, duel.player_stamina_max - duel.player_stamina)
	var gained := 0
	for slot in range(duel.opponents.size()):
		var enemy := duel.opponents[slot]
		enemy.hp = duel.hp_at(slot)
		if enemy.hp == 0:
			enemy.behavior = EnemyState.Behavior.DEAD
			gained += enemy.experience
	# A withdrawn ally stays alive for dialogue but cannot keep joining at
	# zero HP. The battle model is a copy until the real outcome is committed.
	for friendly: BattleAlly in duel.friendly_actors:
		if friendly.cell == world.map.mentor_cell:
			world.map.mentor_battle_hp = clampi(friendly.hp, 0, FieldEncounter.MENTOR_MAX_HP)
	skeleton_duel = null
	if _patrol_round != null:
		_patrol_round.refresh_after_combat()
	if duel.phase == ProfessorDuel.Phase.DEFEAT:
		phase = Phase.FINISHED
		return 0
	ProgressionSystem.award(world.player, gained, world.balance)
	_advance_enemies(now_ms)
	return gained


func _advance_enemies(now_ms: int) -> void:
	phase = Phase.ENEMIES
	if _field_encounters and SkeletonPatrols.enabled(world):
		if _patrol_round == null:
			_patrol_round = SkeletonPatrols.new(world)
		var ambusher := _patrol_round.advance(_attacked_by_player)
		if ambusher != null:
			_begin_combat(ambusher, now_ms)
			return
		_patrol_round = null
		_attacked_by_player = null
		phase = Phase.PLAYER
		return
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
		var movement_steps := enemy.take_field_steps()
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
		for substep in range(movement_steps):
			if substep > 0:
				distance = distances[world.map.index(enemy.cell)]
				if distance == 1 and world.map.can_step(enemy.cell, player_cell, occupied):
					_begin_combat(enemy, now_ms)
					return
			var destination := _pursuit_step(enemy.cell, player_cell, distances, distance, occupied)
			if destination == enemy.cell:
				break
			occupied.erase(enemy.cell)
			enemy.move_on_field(destination)
			occupied[destination] = true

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
