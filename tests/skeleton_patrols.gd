extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")
var _checks := 0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(message)


func _fixture(biome := RoomCatalog.Biome.STARTER) -> WorldState:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(30, 20))
	world.map.biome = biome
	world.map.start = Vector2i(2, 2)
	world.map.exit = WorldState.NO_EXIT
	for y in range(1, 19):
		for x in range(1, 29):
			world.map.carve(Vector2i(x, y))
	world.player.cell = world.map.start
	world.reveal_from_player()
	return world


func _foe(world: WorldState, tile: Vector2i, pack := 0, leader := false, speed := 75) -> EnemyState:
	var profile := REGULAR.duplicate() as EnemyProfile
	profile.speed = speed
	var actor := EnemyState.new(profile, tile, 1, false, RULES)
	actor.patrol_id = pack
	actor.patrol_leader = leader
	world.enemies.append(actor)
	return actor


func _test_roaming() -> void:
	var world := _fixture()
	var leader := _foe(world, Vector2i(18, 8), 3, true)
	var tail := _foe(world, Vector2i(17, 7), 3)
	var back := _foe(world, Vector2i(16, 8), 3, false, 100)
	var loner := _foe(world, Vector2i(20, 15))
	var original := [leader.cell, tail.cell, back.cell, loner.cell]
	var turns := TurnSystem.new(world, MATH, true, true)
	for i in range(10):
		turns.wait_turn(i)
	_check(leader.cell != original[0] and tail.cell != original[1] and back.cell != original[2] and loner.cell != original[3],
		"Leaders, followers, and single skeletons all wander as real field turns pass")
	_check(world.enemy_occupancy().size() == world.enemies.size(), "Patrols do not occupy the same cell")
	_check((tail.cell - leader.cell).length_squared() <= 13 and (back.cell - leader.cell).length_squared() <= 18,
		"Followers stay in the local area around their moving leader")
	leader.hp = 0
	turns.wait_turn(11)
	_check(tail.patrol_leader and tail.patrol_id == back.patrol_id, "A surviving follower takes command")
	var other := _fixture(RoomCatalog.Biome.BEAVER)
	var neutral_foe := _foe(other, Vector2i(20, 12))
	TurnSystem.new(other, MATH, true, true).wait_turn(1)
	_check(neutral_foe.cell == Vector2i(20, 12) and other.map.patrol_turns == 0,
		"Skeleton-specific roaming is not applied to another faction")


func _test_dead_end() -> void:
	var world := _fixture()
	world.map.tiles.fill(0)
	world.map.carve(world.player.cell)
	for x in range(12, 19):
		world.map.carve(Vector2i(x, 8))
	var head := _foe(world, Vector2i(18, 8), 3, true, 100)
	var middle := _foe(world, Vector2i(17, 8), 3, false, 100)
	var back := _foe(world, Vector2i(16, 8), 3, false, 100)
	var turns := TurnSystem.new(world, MATH, true, true)
	turns.wait_turn(1)
	_check(head.cell == Vector2i(17, 8) and middle.cell == Vector2i(16, 8)
		and back.cell == Vector2i(15, 8), "A corridor pack gives way and turns around instead of sticking at a dead end")


func _test_pursuit() -> void:
	var world := _fixture()
	world.map.tiles.fill(0)
	for x in range(2, 19):
		world.map.carve(Vector2i(x, 8))
	world.map.start = Vector2i(2, 8)
	world.player.cell = Vector2i(8, 8)
	var door := DungeonDoor.new(Vector2i(10, 8), Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	world.map.add_door(door)
	world.reveal_from_player(2)
	var enemy := _foe(world, Vector2i(11, 8), 0, false, 100)
	enemy.patrol_heading = Vector2i.LEFT
	var turns := TurnSystem.new(world, MATH, true, true)
	turns.wait_turn(1)
	_check(door.state == DungeonDoor.State.CLOSED and enemy.behavior == EnemyState.Behavior.IDLE,
		"A shut door hides the hero and a wandering skeleton never breaks it")
	door.state = DungeonDoor.State.OPEN
	world.reveal_from_player(2)
	turns.wait_turn(2)
	_check(enemy.patrol_target == world.player.cell and enemy.behavior == EnemyState.Behavior.ALERT,
		"Actual line of sight alerts a skeleton and marks its last real sighting")
	enemy.cell = Vector2i(11, 8)
	door.state = DungeonDoor.State.CLOSED
	world.reveal_from_player(2)
	turns.wait_turn(3)
	_check(door.state == DungeonDoor.State.BROKEN and enemy.cell == Vector2i(11, 8),
		"A pursuing skeleton spends its own turn breaking the obstruction, not passing through it")
	_check(world.sight_radius == 2, "A broken door does not temporarily expand resting sight")
	turns.wait_turn(4)
	_check(enemy.cell == door.cell, "On later turns a pursuer walks through the opening")
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(not restored.is_empty() and restored["map"].door_at(door.cell).state == DungeonDoor.State.BROKEN
		and restored["enemies"][0].patrol_target == world.player.cell
		and restored["map"].patrol_turns == world.map.patrol_turns, "Door damage and pursuit state survive a sector snapshot")


func _test_spawning() -> void:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true)
	world.reveal_from_player(2)
	var previous := world.enemies.size()
	var initial := SkeletonPatrols.new(world)
	_check(initial.world.map.patrols_initialized and world.enemies.size() > previous
		and world.enemies.size() <= SkeletonPatrols.MAX_LIVING, "The classic dungeon starts with additional living patrols")
	_check(world.enemies.slice(previous).any(func(actor: EnemyState) -> bool: return actor.patrol_leader),
		"The initial population includes at least one group leader on an ordinary sector")
	var hidden := world.enemies.slice(previous).all(func(actor: EnemyState) -> bool:
		return not world.visible_cells().has(actor.cell) and (actor.cell - world.player.cell).length_squared() >= 64)
	_check(hidden, "Every new enemy starts outside resting AND standard sight clearance")
	var view := DungeonView.new()
	root.add_child(view)
	view.draw_state(world, world.map.biome)
	var old_sprite_count := view._enemy_sprites.size()
	world.map.patrol_turns = SkeletonPatrols.SPAWN_PERIOD - 1
	var tick := SkeletonPatrols.new(world)
	view.draw_state(world, world.map.biome)
	_check(tick.world.enemies.size() > old_sprite_count and view._enemy_sprites.size() == world.enemies.size(),
		"An already displayed sector accepts a periodic spawn without rebuilding its terrain")
	_check(not view._enemy_sprites[-1].visible, "A newly added sprite does not flash on screen")
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(not restored.is_empty() and restored["map"].patrols_initialized
		and restored["enemies"][-1].patrol_id == world.enemies[-1].patrol_id, "Spawned pack membership round-trips")
	saved.erase("patrol_turns")
	saved.erase("patrols_initialized")
	for row: Dictionary in saved["enemies"]:
		row.erase("patrol")
	restored = ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(not restored.is_empty() and not restored["map"].patrols_initialized and restored["enemies"][-1].patrol_id == 0,
		"Older saves with no patrol-specific keys can still load")
	view.queue_free()


func _test_spawn_distribution() -> void:
	var world := _fixture()
	var frame := SkeletonPatrols.new(world)
	var sizes: Dictionary[int, int] = {}
	var rat_waves := 0
	var giant_waves := 0
	var jester_waves := 0
	var priest_waves := 0
	for stream in range(1, 481):
		world.enemies.clear()
		var size := frame._spawn_batch(SkeletonPatrols.MAX_GROUP, stream)
		if size == 0:
			continue
		match world.enemies[0].profile.kind:
			EnemyProfile.Kind.RAT:
				if size >= 5:
					rat_waves += 1
			EnemyProfile.Kind.DROWNED:
				giant_waves += 1
			_:
				sizes[size] = sizes.get(size, 0) + 1
				if world.enemies[-1].profile.kind == EnemyProfile.Kind.JESTER:
					jester_waves += 1
				if world.enemies[-1].profile.kind == EnemyProfile.Kind.PRIEST:
					priest_waves += 1
	_check(sizes.has(1) and sizes.has(2) and sizes.has(3) and sizes.has(15),
		"The same population generator really rolls single, regular and fifteen-member skeleton patrols")
	var ordinary := int(sizes.get(2, 0)) + int(sizes.get(3, 0))
	var large := 0
	for size in range(10, 16):
		large += sizes.get(size, 0)
	_check(large > 0 and large < ordinary / 6.0, "Large skeleton patrols are uncommon; rat packs use their own distribution")
	print("OUTPOST_SPAWN_SAMPLE rats/giants/jesters/priests: ", [rat_waves, giant_waves, jester_waves, priest_waves])
	_check(rat_waves > 0 and giant_waves > 0 and jester_waves > 0 and priest_waves > 0 and giant_waves < rat_waves
		and priest_waves < jester_waves, "Unforced wave generation produces distinct packs and rarer large and magical enemies")


func _speed_map() -> WorldState:
	var world := _fixture()
	world.map.tiles.fill(0)
	for x in range(2, 19):
		world.map.carve(Vector2i(x, 8))
	world.map.start = Vector2i(2, 8)
	world.player.cell = world.map.start
	world.reveal_from_player()
	return world


func _test_field_speed() -> void:
	var patterns := {50: [0, 1, 0, 1], 75: [0, 1, 1, 1], 100: [1, 1, 1, 1], 125: [1, 1, 1, 2], 200: [2, 2, 2, 2]}
	for patrols in [false, true]:
		for speed: int in patterns:
			var world := _speed_map()
			var actor := _foe(world, Vector2i(15, 8), 0, false, speed)
			actor.behavior = EnemyState.Behavior.CHASE
			actor.patrol_target = world.player.cell
			actor.patrol_memory = SkeletonPatrols.MEMORY_TURNS
			var turns := TurnSystem.new(world, MATH, patrols, patrols)
			var steps: Array[int] = []
			var legal := true
			for turn in range(4):
				var before := actor.cell
				turns.wait_turn(turn)
				steps.append(before.x - actor.cell.x)
				legal = legal and actor.cell.y == before.y and actor.field_step_origin == before and actor.field_step_path.size() == steps[-1]
				for i in range(actor.field_step_path.size()):
					legal = legal and actor.field_step_path[i] == before + Vector2i.LEFT * (i + 1)
			_check(steps == patterns[speed] and legal and actor.field_step_remainder == 0,
				"%d%% speed follows exact legal tile schedule in the %s loop" % [speed, "patrol" if patrols else "classic"])

	var world := _speed_map()
	var actor := _foe(world, Vector2i(15, 8), 0, false, 75)
	var budget := 0
	for i in range(1000):
		budget += actor.take_field_steps()
	_check(budget == 750 and actor.field_step_remainder == 0, "Fixed-point field clock does not drift")
	actor.take_field_steps()
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(restored["enemies"][0].field_step_remainder == 75
		and restored["enemies"][0].take_field_steps() == 1, "Fractional movement survives a real save/load")
	saved["enemies"][0].erase("field_step_remainder")
	var old := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(old["enemies"][0].field_step_remainder == 0
		and old["enemies"][0].take_field_steps() == 0, "A legacy actor loads with a clean movement clock")
	_check(REGULAR.speed == 75 and ELITE.speed == 125, "Production profiles define shared speed")


func _test_discard_blocked_steps() -> void:
	var world := _speed_map()
	world.map.tiles.fill(0)
	world.map.carve(world.player.cell)
	var cell := Vector2i(15, 8)
	world.map.carve(cell)
	var actor := _foe(world, cell, 0, false, 200)
	var turns := TurnSystem.new(world, MATH, true, true)
	for i in range(5):
		turns.wait_turn(i)
	_check(actor.cell == cell and actor.field_step_remainder == 0,
		"Five blocked turns do not accumulate a burst of ten steps")
	for x in range(16, 19):
		world.map.carve(Vector2i(x, 8))
	turns.wait_turn(6)
	_check(actor.cell == cell + Vector2i(2, 0) and actor.field_step_path.size() == 2,
		"Opening a lane gives only the two steps earned this turn")


func _test_speed_with_combat_interrupt() -> void:
	var world := _speed_map()
	var runner := _foe(world, Vector2i(4, 8), 0, false, 200)
	var tail := _foe(world, Vector2i(14, 8), 0, false, 75)
	for actor: EnemyState in [runner, tail]:
		actor.behavior = EnemyState.Behavior.CHASE
		actor.patrol_target = world.player.cell
		actor.patrol_memory = SkeletonPatrols.MEMORY_TURNS
	var round := SkeletonPatrols.new(world)
	_check(round.advance(null) == runner and runner.field_step_path == [Vector2i(3, 8)],
		"A fast enemy checks melee on its next legal opportunity rather than walking into the hero")
	_check(tail.field_step_remainder == 75 and tail.field_step_path.is_empty(),
		"An interrupted round budgets the remaining actors without moving them yet")
	runner.hp = 0
	round.refresh_after_combat()
	_check(round.advance(null) == null and tail.field_step_remainder == 75 and tail.cell == Vector2i(14, 8),
		"Returning from combat does not grant another movement budget")
	_check(SkeletonPatrols.new(world).advance(null) == null and tail.field_step_path == [Vector2i(13, 8)]
		and tail.field_step_remainder == 50, "Only the next world turn accrues more movement")


func _run() -> void:
	_test_roaming()
	_test_dead_end()
	_test_pursuit()
	_test_memory()
	_test_large_memory()
	_test_spawning()
	_test_spawn_distribution()
	_test_field_speed()
	_test_discard_blocked_steps()
	_test_speed_with_combat_interrupt()
	await process_frame
	if _errors == 0:
		print("SKELETON_PATROLS_OK: %d checks" % _checks)
	quit(int(_errors > 0))


func _test_memory() -> void:
	var pack_world := _fixture()
	var leader := _foe(pack_world, Vector2i(3, 5), 1, true, 100)
	pack_world.player.cell = Vector2i(8, 5)
	var paused := SkeletonPatrols.new(pack_world)
	pack_world.player.cell = Vector2i(27, 16)
	paused.refresh_after_combat()
	paused.advance(null)
	_check(leader.patrol_target == Vector2i(8, 5), "Resuming a pack report does not disclose an unseen relocation")
	for patrols in [false, true]:
		var routes: Array = []
		for hiding_spot in [Vector2i(2, 1), Vector2i(2, 18)]:
			var world := _fixture()
			var actor := _foe(world, Vector2i(2, 8), 0, false, 100)
			var turns := TurnSystem.new(world, MATH, patrols, patrols)
			world.player.cell = Vector2i(7, 8)
			turns.wait_turn(1)
			world.player.cell += Vector2i.RIGHT
			turns.wait_turn(2)
			var sighting := world.player.cell
			world.player.cell = hiding_spot
			var route: Array[Vector2i] = []
			for tick in range(17):
				turns.wait_turn(tick + 3)
				route.append(actor.cell)
			routes.append(route)
			_check(route[4] == sighting and route[-1] == sighting + 12 * Vector2i.RIGHT
				and actor.patrol_target == sighting and actor.trail_searching,
				"Search reaches the sighting and continues two sight radii without updating the hidden position")
			var saved := ExpeditionSave.encode_local(world.map, world.enemies)
			var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
			_check(not restored.is_empty() and restored["enemies"][0].trail_searching
				and restored["enemies"][0].trail_heading == Vector2i.RIGHT
				and restored["enemies"][0].patrol_memory == SkeletonPatrols.MEMORY_TURNS - 17,
				"Reloading an active search restores heading and remaining time")
			saved["enemies"][0].erase("trail")
			restored = ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
			_check(not restored.is_empty() and not restored["enemies"][0].trail_searching
				and restored["enemies"][0].patrol_target == sighting, "Legacy save keeps last sighting")
			for tick in range(17, SkeletonPatrols.MEMORY_TURNS):
				turns.wait_turn(tick + 3)
			_check(actor.behavior == EnemyState.Behavior.IDLE and actor.patrol_memory == 0
				and actor.field_focus == 0 and not actor.trail_searching, "Hidden quarry forgotten after bounded pursuit")
		_check(routes[0] == routes[1], "Different unseen player paths cannot steer a pursuer")

	var world := _fixture()
	var hunter := _foe(world, Vector2i(5, 6), 0, false, 200)
	FieldAggro.observe(hunter, SkeletonPatrols.HERO_ID, Vector2i(6, 5))
	FieldAggro.observe(hunter, SkeletonPatrols.HERO_ID, Vector2i(6, 6))
	world.player.cell = Vector2i(28, 17)
	SkeletonPatrols.new(world).advance(null)
	_check(hunter.cell == Vector2i(6, 7) and hunter.patrol_memory == SkeletonPatrols.MEMORY_TURNS - 1,
		"Fast pursuer follows the observed heading, not its approach, and ages once")
	world.map.block(Vector2i(6, 8))
	SkeletonPatrols.new(world).advance(null)
	_check(hunter.cell.y == 7 and abs(hunter.cell.x - 6) == 2, "Search turns along a wall instead of clipping it")
	world.player.cell = hunter.cell + Vector2i.DOWN * 3
	SkeletonPatrols.new(world).advance(null)
	_check(hunter.patrol_target == world.player.cell and not hunter.trail_searching,
		"Fresh sight replaces the guess immediately")


func _test_large_memory() -> void:
	var world := _fixture()
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(3, 5), 1, false, RULES)
	world.enemies.append(giant)
	giant.speed = 100
	world.player.cell = Vector2i(28, 18)
	FieldAggro.observe(giant, SkeletonPatrols.HERO_ID, Vector2i(10, 5))
	world.map.block(Vector2i(6, 6))
	var crossed := false
	var legal := true
	for tick in range(12):
		var before := giant.cell
		SkeletonPatrols.new(world).advance(null)
		legal = legal and EnemyFieldGeometry.can_step(world.map, before, giant.cell, 2, {})
		crossed = crossed or giant.occupied_cells().has(Vector2i(10, 5))
	_check(crossed and legal and giant.trail_searching and giant.charge_speed_bonus == 0,
		"A giant searches on a legal two-by-two route and does not ram a guess")
