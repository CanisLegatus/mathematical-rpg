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
var resident_duel: HostileResidentDuel
var _resident_swap_turn := -1
var _cinematic_encounters := false
var _field_encounters := false
var field_encounter: FieldEncounter
var escape_arrival: Array[Vector2i] = []
var _math: MathEngine
var _enemy_cursor: int = 0
var _patrol_round: SkeletonPatrols
var _attacked_by_player: EnemyState
var field_impacts: Array[Dictionary] = []
var _using_stairs: bool = false
var resting := false
var _npc_processed_turn := -1
var _stamina_recovered_turn := -1


func _init(state: WorldState, arithmetic: MathSettings, cinematic_encounters := false, field_encounters := false) -> void:
	world = state
	_cinematic_encounters = cinematic_encounters
	_field_encounters = field_encounters
	_math = MathEngine.new(world.seed_value ^ 0x34d2f619, arithmetic)


func _count_world_turn() -> void:
	turn_count += 1
	world.player.knowledge.advance_concentration()


func take_field_impacts() -> Array[Dictionary]:
	var result := field_impacts
	field_impacts = []
	return result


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
	var target_foe := world.enemy_at(target)
	if target_foe != null and target_foe.neutral:
		return false  # Never turn an autorun collision into an act of aggression.
	if target_foe != null and world.map.npc_battle != null and world.map.npc_battle.locks(target_foe):
		return false
	stop_rest()
	_count_world_turn()
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = target_foe
	if _attacked_by_player != null:
		_begin_combat(_attacked_by_player, now_ms)
	else:
		_recover_on_field()
		world.player.cell = target
		world.reveal_from_player()
		if world.transition_via(target):
			_catch_up_npc_battle()
			return true
		_using_stairs = world.global_map == null and target == world.map.exit
		_advance_enemies(now_ms)
	return true


## Use the same context gate for the mentor and every generated resident.
func resident_context(cell: Vector2i) -> Dictionary:
	if phase != Phase.PLAYER:
		return {}
	var sector := world.map
	if cell == sector.mentor_cell and world.near_mentor() \
			and not (sector.npc_battle != null and sector.npc_battle.locks_mentor(cell)):
		return {"title": "Профессор Жульбэн", "hostile": sector.mentor_hostile,
			"can_swap": not sector.mentor_hostile and _resident_swap_is_clear(cell)}
	var actor := _outpost_resident_at(cell)
	if actor == null or not DungeonMap.MOVE_DIRECTIONS.has(cell - world.player.cell) \
			or not world._visible_from(world.player.cell, cell):
		return {}
	var occupied := world.traversal_occupancy()
	if not sector.can_step(world.player.cell, cell, occupied, true):
		return {}
	return {"title": actor.profile.title, "hostile": not actor.neutral,
		"can_swap": actor.neutral and OutpostPopulation.can_swap(world, actor),
		"role": actor.outpost_role, "variant": actor.crowd_variant}


func _outpost_resident_at(cell: Vector2i) -> EnemyState:
	var actor := world.enemy_at(cell)
	if actor == null or actor.outpost_role.is_empty():
		return null
	if world.map.npc_battle != null and world.map.npc_battle.locks(actor):
		return null
	return actor


func _resident_swap_is_clear(cell: Vector2i) -> bool:
	var start := world.player.cell
	var sector := world.map
	if sector.portals.has(start) or sector.portals.has(cell) or start == sector.exit or cell == sector.exit:
		return false
	var occupied := world.enemy_occupancy()
	return sector.can_step(start, cell, occupied) and sector.can_step(cell, start, occupied)


func swap_resident(cell: Vector2i, now_ms: int) -> bool:
	if not resident_context(cell).get("can_swap", false):
		return false
	stop_rest()
	var previous := world.player.cell
	# Both occupants change in one action before occupancy or the next NPC
	# turn can observe the two actors on the same tile.
	var actor := _outpost_resident_at(cell)
	world.player.cell = cell
	if actor != null:
		actor.cell = previous
		actor.field_step_origin = cell
		actor.field_step_path = [previous]
		actor.outpost_pause = true
	else:
		world.map.mentor_cell = previous
		_resident_swap_turn = turn_count + 1
	world.reveal_from_player()
	_spend_action_turn(now_ms)
	return true


func attack_resident(cell: Vector2i) -> bool:
	if resident_context(cell).is_empty():
		return false
	stop_rest()
	_count_world_turn()
	_enemy_cursor = 0
	_using_stairs = false
	var actor := _outpost_resident_at(cell)
	_attacked_by_player = actor
	if actor != null:
		OutpostPopulation.provoke(world, actor)
		_begin_combat(actor, Time.get_ticks_msec())
	else:
		_begin_resident_duel(true)
	return true


func _begin_resident_duel(player_initiated: bool) -> void:
	stop_rest()
	var sector := world.map
	sector.mentor_hostile = true
	sector.mentor_focus = 0
	var resident := FieldEncounter.mentor_snapshot(sector)
	var seed := world.seed_value ^ (turn_count * 0x31a72) ^ sector.index(resident.cell) ^ 0x4ab6081
	resident_duel = HostileResidentDuel.new(world.player, seed, resident, player_initiated)
	phase = Phase.COMBAT


func finish_resident_duel(now_ms: int) -> bool:
	if phase != Phase.COMBAT or resident_duel == null \
			or resident_duel.phase not in [ProfessorDuel.Phase.VICTORY, ProfessorDuel.Phase.DEFEAT]:
		return false
	var duel := resident_duel
	resident_duel = null
	world.player.wound_hp = duel.wound_hp
	world.player.hp = clampi(duel.player_hp, 0, world.player.recoverable_hp())
	world.player.stamina_spent = maxi(0, duel.player_stamina_max - duel.player_stamina)
	world.map.mentor_battle_hp = duel.professor_hp
	world.map.mentor_battle_stamina = duel.professor_stamina
	if world.map.mentor_battle_hp <= 0:
		world.map.remove_defeated_mentor()
	if duel.phase == ProfessorDuel.Phase.DEFEAT:
		phase = Phase.FINISHED
		return true
	if _patrol_round != null:
		_patrol_round.refresh_after_combat()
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
	_count_world_turn()
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = null
	_catch_up_npc_battle()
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
	_count_world_turn()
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


func use_numeric_combat_medkit() -> CombatSystem.Round:
	if phase != Phase.COMBAT or combat == null:
		return null
	var result := combat.use_combat_medkit()
	if result != null and combat.status == CombatSystem.Status.DEFEAT:
		phase = Phase.FINISHED
	return result


func _begin_combat(enemy: EnemyState, now_ms: int) -> void:
	stop_rest()
	phase = Phase.COMBAT
	# Other biomes retain their existing opponents; the first cinematic enemy
	# belongs to the classic dungeon, not every faction sharing base stats.
	if _cinematic_encounters and world.map.biome == RoomCatalog.Biome.STARTER \
			and (not enemy.outpost_role.is_empty() or enemy.profile.kind != EnemyProfile.Kind.SHIELD \
				or enemy.profile in [world.regular_profile, world.elite_profile]):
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
	combat = CombatSystem.new(world.player, enemy, world.balance, _math,
		world.seed_value ^ (turn_count * 0x31a72) ^ world.map.index(enemy.cell), _cinematic_encounters)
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
		# The breakaway itself is observable; later hidden moves are not.
		FieldAggro.observe(enemy, SkeletonPatrols.HERO_ID, world.player.cell)
		enemy.trail_heading = (retreat[-1] - world.player.cell).sign()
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
		if candidate == enemy or candidate.hp <= 0 or candidate.neutral or candidate.profile.field_faction != enemy.profile.field_faction:
			continue
		if world.map.npc_battle != null and world.map.npc_battle.locks(candidate):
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
	enemy.reset_field_charge()
	if not enemy.outpost_role.is_empty() or enemy.profile.kind != EnemyProfile.Kind.SHIELD:
		return
	# Preserve the health fraction of older saves from before the shielded archetype.
	var minimum_hp := 30 + 3 * maxi(enemy.level - 1, 0)
	if not enemy.traits_rolled and enemy.max_hp < minimum_hp:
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
	# Commit casualties only once the arena is over: resurrection and
	# temporary knockdowns within the encounter are resolved first.
	var clash := world.map.npc_battle
	for friendly: BattleAlly in duel.friendly_actors:
		if clash != null and clash.joined and clash.field_allies.has(friendly):
			var source: EnemyState = clash.field_allies[friendly]
			source.hp = friendly.hp
			source.field_battle_stamina = friendly.stamina
			if source.hp <= 0:
				source.behavior = EnemyState.Behavior.DEAD
		if friendly.cell == world.map.mentor_cell:
			world.map.mentor_battle_hp = clampi(friendly.hp, 0, friendly.max_hp)
			if friendly.use_fatigue:
				world.map.mentor_battle_stamina = friendly.stamina
			if world.map.mentor_battle_hp == 0:
				world.map.remove_defeated_mentor()
	skeleton_duel = null
	if _patrol_round != null:
		_patrol_round.refresh_after_combat()
	if duel.phase == ProfessorDuel.Phase.DEFEAT:
		phase = Phase.FINISHED
		return 0
	ProgressionSystem.award(world.player, gained, world.balance)
	_advance_enemies(now_ms)
	return gained


func _recover_npc_stamina() -> void:
	if _stamina_recovered_turn == turn_count:
		return
	_stamina_recovered_turn = turn_count
	var sector := world.map
	var battle := sector.npc_battle
	var active := battle != null and battle.is_active()
	for foe in world.enemies:
		if foe.hp <= 0 or foe == _attacked_by_player or foe.field_battle_stamina < 0:
			continue
		if not active or not battle.locks(foe):
			foe.field_battle_stamina = mini(foe.field_stamina_max(), foe.field_battle_stamina + 1)
	if sector.mentor_battle_hp != 0 and sector.mentor_battle_stamina >= 0 \
			and (not active or not battle.locks_mentor(sector.mentor_cell)):
		sector.mentor_battle_stamina = mini(
			int(sector.mentor_traits.get("stamina_max", BattleAlly.DEFAULT_STAMINA)), sector.mentor_battle_stamina + 1)


func _advance_enemies(now_ms: int) -> void:
	phase = Phase.ENEMIES
	_recover_npc_stamina()
	if _field_encounters and SkeletonPatrols.enabled(world):
		_tick_npc_battle()
		if _patrol_round == null:
			_patrol_round = SkeletonPatrols.new(world)
			_patrol_round.resident_already_acted = _resident_swap_turn == turn_count
		var ambusher := _patrol_round.advance(_attacked_by_player)
		if not _patrol_round.field_impacts.is_empty():
			field_impacts.append_array(_patrol_round.field_impacts)
			stop_rest()
			_patrol_round = null
			_attacked_by_player = null
			phase = Phase.PLAYER
			return
		if not _patrol_round.npc_contacts.is_empty():
			_start_npc_battle(_patrol_round.npc_contacts)
			_patrol_round.npc_contacts.clear()
			_patrol_round.refresh_after_combat()
			_catch_up_npc_battle()
		if ambusher != null:
			_begin_combat(ambusher, now_ms)
			return
		if _patrol_round.resident_ambush:
			_patrol_round.resident_ambush = false
			_begin_resident_duel(false)
			return
		# Give real player and mentor contacts priority over optional patrol clashes.
		# A cooldown prevents a second fight from starting at the same spot.
		var clash := world.map.npc_battle
		if world.map.npc_battle_cooldown == 0 and posmod(turn_count, 4) == 0 \
				and (clash == null or not clash.is_active()):
			_try_outpost_clash()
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
		if enemy.hp == 0 or enemy == _attacked_by_player or enemy.neutral or enemy.is_shopkeeper():
			continue
		var movement_steps := enemy.take_field_steps()
		# Even a fractional-speed enemy can spot or engage the player
		# without earning a tile this round. Age the trail only once.
		for substep in range(maxi(1, movement_steps)):
			var sees := _sees_player(enemy, player_cell)
			if sees:
				if distances.is_empty():
					distances = world.map.movement_distances(player_cell)
				if world.map.can_step(enemy.cell, player_cell, occupied):
					FieldAggro.observe(enemy, SkeletonPatrols.HERO_ID, player_cell)
					_begin_combat(enemy, now_ms)
					return
				if enemy.behavior == EnemyState.Behavior.IDLE:
					var initial := distances[world.map.index(enemy.cell)]
					if initial >= 0 and initial <= enemy.detection:
						FieldAggro.observe(enemy, SkeletonPatrols.HERO_ID, player_cell)
						enemy.behavior = EnemyState.Behavior.ALERT
					break
				FieldAggro.observe(enemy, SkeletonPatrols.HERO_ID, player_cell)
			elif substep == 0 and not FieldAggro.age_trail(enemy):
				enemy.behavior = EnemyState.Behavior.IDLE
				break
			enemy.behavior = EnemyState.Behavior.CHASE
			if movement_steps == 0:
				break
			var destination := enemy.cell
			if sees:
				var distance := distances[world.map.index(enemy.cell)]
				if distance > 0:
					destination = _pursuit_step(enemy.cell, player_cell, distances, distance, occupied)
			else:
				# Classic maps do not allow bashing doors. Never route an unseen
				# quarry via the distance field centred on its actual position.
				if enemy.trail_searching or enemy.cell == enemy.patrol_target:
					occupied[player_cell] = true
					destination = FieldAggro.search_step(world.map, enemy, occupied)
					occupied.erase(player_cell)
				else:
					var path := ExplorationMap.path(world.map, enemy.cell, enemy.patrol_target, occupied, true)
					if not path.is_empty() and path[0] != player_cell and not occupied.has(path[0]):
						destination = path[0]
			if destination == enemy.cell:
				break
			occupied.erase(enemy.cell)
			enemy.patrol_heading = destination - enemy.cell
			enemy.move_on_field(destination)
			occupied[destination] = true

	_attacked_by_player = null
	if _using_stairs:
		world.descend()
		_using_stairs = false
	phase = Phase.PLAYER


const NPC_HELP_RANGE := 7


## An offer selects a living, visible allied participant and an explored legal
## route. Returning an empty dictionary means no offer; an empty path in a
## valid offer means the player is already at the joining tile.
func npc_help_offer() -> Dictionary:
	if phase != Phase.PLAYER or not _field_encounters:
		return {}
	var map := world.map
	var battle := map.npc_battle
	if battle == null or not battle.is_active() or not battle.joinable_sides().has(0):
		return {}
	if battle.side_relations[0] != NpcBattle.Relation.ALLIED:
		return {}
	var hero := world.player.cell
	var visible := world.visible_cells()
	var occupied := world.traversal_occupancy()
	for ally in battle.living_friends():
		occupied[ally.cell] = true
	var result := {}
	var best := NPC_HELP_RANGE + 1
	for ally in battle.living_friends():
		var reach := (ally.cell - hero).abs()
		if maxi(reach.x, reach.y) > NPC_HELP_RANGE or not visible.has(ally.cell):
			continue
		if map.can_step(hero, ally.cell, occupied, true):
			var no_steps: Array[Vector2i] = []
			return {"caller": ally.title, "path": no_steps}
		for direction: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			var destination := ally.cell + direction
			if occupied.has(destination) or map.portals.has(destination) or destination == map.exit:
				continue
			if not map.can_step(destination, ally.cell, occupied, true):
				continue
			var path := ExplorationMap.path(map, hero, destination, occupied, false, map.portals, world.explored_cells())
			if not path.is_empty() and path.size() < best:
				best = path.size()
				result = {"caller": ally.title, "path": path}
	return result


func accept_npc_help(now_ms: int, battle: NpcBattle) -> bool:
	if battle == null or world.map.npc_battle != battle:
		return false
	var offer := npc_help_offer()
	if offer.is_empty():
		return false
	var path: Array[Vector2i] = offer["path"]
	var original := world.player.cell
	if not path.is_empty():
		world.player.cell = path[-1]
	if not join_npc_battle(now_ms):
		world.player.cell = original
		return false
	world.reveal_from_player()
	return true


func can_join_npc_battle() -> bool:
	if phase != Phase.PLAYER or not _field_encounters:
		return false
	var battle := world.map.npc_battle
	if battle == null or not battle.joinable_sides().has(0):
		return false
	var occupied := world.traversal_occupancy()
	for foe in battle.living_foes():
		for tile in foe.occupied_cells():
			if world.map.can_step(world.player.cell, tile, occupied, true) and world._visible_from(world.player.cell, tile):
				return true
	for ally in battle.living_friends():
		if world.map.can_step(world.player.cell, ally.cell, occupied, true) and world._visible_from(world.player.cell, ally.cell):
			return true
	return false


func join_npc_battle(_now_ms: int, side: int = 0) -> bool:
	# The authored encounter pairs our mentor archetype with shield skeletons.
	# Side relations are data-driven; there is no hostile professor arena yet.
	if side != 0 or not can_join_npc_battle():
		return false
	var battle := world.map.npc_battle
	var foes := battle.living_foes()
	var friendlies := battle.living_friends()
	stop_rest()
	_count_world_turn()
	_enemy_cursor = 0
	_using_stairs = false
	_attacked_by_player = null
	_npc_processed_turn = turn_count
	battle.joined = true
	battle.release()
	battle.last_exchange = []
	world.map.npc_battle_cooldown = 6
	var leader: EnemyState = foes.pop_front()
	leader.behavior = EnemyState.Behavior.FIGHT
	for foe in foes:
		foe.behavior = EnemyState.Behavior.FIGHT
	for ally in friendlies:
		ally.use_fatigue = true
	var seed := world.seed_value ^ (turn_count * 0x31a72) ^ world.map.index(leader.cell)
	skeleton_duel = ShieldSkeletonDuel.new(world.player, leader, seed, 1, 2, 1, foes, friendlies)
	skeleton_duel.last_message = "Вы вступили в уже идущую стычку."
	skeleton_duel.event_log.assign([skeleton_duel.last_message])
	skeleton_duel.begin_initiative(&"player", world.player.stamina_spent)
	field_encounter = null
	combat = null
	phase = Phase.COMBAT
	return true


func _tick_npc_battle() -> void:
	if _npc_processed_turn == turn_count:
		return
	_npc_processed_turn = turn_count
	var sector := world.map
	if sector.npc_battle != null and sector.npc_battle.is_active():
		_catch_up_npc_battle()
		return
	if sector.npc_battle_cooldown > 0:
		sector.npc_battle_cooldown -= 1
		return


func _try_outpost_clash() -> void:
	var sector := world.map
	var occupancy := world.traversal_occupancy()
	occupancy[world.player.cell] = true
	for guard in world.enemies:
		if not guard.neutral or guard.hp <= 0 or guard.outpost_role not in ["guard", "captain"]:
			continue
		for foe in world.enemies:
			if foe.hp <= 0 or foe.neutral or not foe.outpost_role.is_empty() \
					or foe.profile.field_faction != FieldAggro.MARAUDERS or foe == _attacked_by_player \
					or foe.behavior in [EnemyState.Behavior.CHASE, EnemyState.Behavior.FIGHT]:
				continue
			if EnemyFieldGeometry.contact_direction(sector, foe.cell, foe.field_footprint(), guard.cell, occupancy) == Vector2i.ZERO:
				continue
			var anchor := OutpostCombat.as_ally(guard)
			var allies: Array[BattleAlly] = []
			var source: Dictionary[BattleAlly, EnemyState] = {anchor: guard}
			var squads := {anchor: guard.outpost_squad}
			for member in world.enemies:
				if member == guard or member.hp <= 0 or not member.neutral or member.outpost_squad != guard.outpost_squad:
					continue
				var ally := OutpostCombat.as_ally(member)
				allies.append(ally)
				source[ally] = member
				squads[ally] = guard.outpost_squad
			var battle := NpcBattle.new([anchor], [foe])
			battle.side_relations[0] = NpcBattle.Relation.NEUTRAL
			battle.side_names[0] = "Стража заставы"
			var hostile_pool := world.enemies.filter(func(candidate: EnemyState) -> bool:
				return candidate != _attacked_by_player and candidate.outpost_role.is_empty() \
					and candidate.profile.field_faction == foe.profile.field_faction)
			battle.gather_reinforcements(world, allies, squads, hostile_pool)
			for ally in battle.allies:
				battle.field_allies[ally] = source[ally]
			battle.sync_field_allies()
			for opponent in battle.opponents:
				_prepare_shield_skeleton(opponent)
			sector.npc_battle = battle
			_catch_up_npc_battle()
			return


func _start_npc_battle(contacts: Array[EnemyState]) -> void:
	var sector := world.map
	var mentor_cell := sector.mentor_cell
	if sector.mentor_battle_hp == 0 or not sector.is_floor(mentor_cell) \
			or (sector.npc_battle != null and sector.npc_battle.is_active()):
		return
	var occupied := world.traversal_occupancy()
	occupied[world.player.cell] = true
	var foes: Array[EnemyState] = []
	for enemy in contacts:
		if not foes.is_empty() and enemy.profile.field_faction != foes[0].profile.field_faction:
			continue
		if enemy.hp > 0 and EnemyFieldGeometry.contact_direction(sector, enemy.cell, enemy.field_footprint(), mentor_cell, occupied) != Vector2i.ZERO:
			foes.append(enemy)
	if foes.is_empty():
		return
	for foe in foes:
		_prepare_shield_skeleton(foe)
		# A fresh encounter grants default reserves; ongoing damage is never reset on join.
		if foe.field_battle_stamina < 0:
			foe.field_battle_stamina = foe.field_stamina_max()
	var mentor := FieldEncounter.mentor_snapshot(sector)
	var battle := NpcBattle.new([mentor], foes)
	if sector.mentor_hostile:
		battle.side_relations[0] = NpcBattle.Relation.HOSTILE
	var hostile_faction := foes[0].profile.field_faction
	var pool := world.enemies.filter(func(foe: EnemyState) -> bool:
		return foe.profile.field_faction == hostile_faction and foe != _attacked_by_player)
	battle.gather_reinforcements(world, [], {}, pool)
	for foe in battle.opponents:
		_prepare_shield_skeleton(foe)
	sector.npc_battle = battle


func _catch_up_npc_battle() -> void:
	var sector := world.map
	var battle := sector.npc_battle
	if battle == null or not battle.is_active() or turn_count <= battle.last_world_turn:
		return
	var delay := 1 if battle.last_world_turn < 0 else mini(NpcBattle.MAX_TURNS, turn_count - battle.last_world_turn)
	for _step in range(delay):
		if not battle.is_active():
			break
		battle.advance()
	# Don't replay an out-of-sight battle montage after entering the sector.
	if delay > 1:
		battle.last_exchange = []
	battle.last_world_turn = turn_count
	battle.sync_field_allies()
	for ally in battle.allies:
		if ally.cell == sector.mentor_cell:
			sector.mentor_battle_hp = ally.hp
			sector.mentor_battle_stamina = ally.stamina
			if ally.hp <= 0:
				sector.remove_defeated_mentor()
	if not battle.is_active():
		sector.npc_battle_cooldown = 24 if not battle.field_allies.is_empty() else 6


func _sees_player(enemy: EnemyState, player_cell: Vector2i) -> bool:
	var separation := (enemy.cell - player_cell).abs()
	return maxi(separation.x, separation.y) <= enemy.detection and world._visible_from(enemy.cell, player_cell)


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
