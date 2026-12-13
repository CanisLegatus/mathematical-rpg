extends SceneTree

const SETTINGS := preload("res://data/dungeon.tres")
const BALANCE := preload("res://data/balance.tres")
const REGULAR := preload("res://data/skeleton.tres")
const ELITE := preload("res://data/elite.tres")

var errors := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(why)


func _run() -> void:
	var merchants := {}
	var names := {}
	var crowd := {}
	var patrols := 0
	var shops := 0
	for seed in 80:
		var world := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
		var visited := world.traversal_occupancy()
		var actors := world.enemies.filter(func(e: EnemyState) -> bool: return e.neutral)
		var watch := 0
		var initial := _signature(world)
		for actor: EnemyState in actors:
			_check(visited.has(actor.cell) and actor.cell != world.player.cell, "placement")
			visited.erase(actor.cell)
			if actor.is_shopkeeper():
				shops += 1
				if not merchants.has(actor.outpost_role):
					merchants[actor.outpost_role] = seed
					print("SHOP ", seed, " ", actor.outpost_role, " ", actor.cell)
				_check(actor.home_bounds.has_point(actor.cell), "indoor spawn")
				_test_shop(world, actor)
			elif actor.outpost_role in OutpostPopulation.WATCH:
				watch += 1
			elif actor.outpost_role == "citizen":
				crowd[actor.crowd_variant] = true
			else:
				names[actor.outpost_role] = true
		if watch > 0:
			patrols += 1
		_check(watch <= 3 and watch != 1, "patrol size")
		if seed % 10 == 0:
			var replay := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
			_check(initial == _signature(replay), "stable roles")
		if seed < 4 and watch > 0:
			_test_aggro(world)
	print("POPULATION ", patrols, " patrols, ", shops, " shops, ", merchants, names, crowd)
	_check(merchants.size() == 4 and shops < 35 and shops > 6, "rare distinct shops")
	_check(crowd.size() == 4 and names.size() == 4, "crowd and locals")
	_check(patrols >= 70, "regular patrols")
	print("OUTPOST_POPULATION: ", checks, " checks, ", errors, " failures")
	quit(int(errors > 0))


func _signature(world: WorldState) -> Array:
	var result := []
	for actor in world.enemies:
		if actor.outpost_role != "":
			result.append([actor.outpost_role, actor.crowd_variant, actor.outpost_squad, actor.home_bounds,
				actor.cell, actor.neutral, actor.max_hp])
	return result


func _test_shop(world: WorldState, actor: EnemyState) -> void:
	var cells := {}
	var map := world.map
	var centre := actor.home_bounds.get_center()
	for dir in DungeonMap.DIRECTIONS:
		var door := centre + dir * 3
		if map.doors.has(door):
			var before := world.player.cell
			var old_cell := actor.cell
			actor.cell = centre + dir * 2
			world.player.cell = door
			_check(not OutpostPopulation.can_swap(world, actor), "no swapping a merchant out of the shop")
			world.player.cell = centre + dir
			_check(OutpostPopulation.can_swap(world, actor), "indoor swap")
			world.player.cell = before
			actor.cell = old_cell
			break
	for i in 50:
		world.map.patrol_turns += 1
		OutpostPopulation.advance(world)
		_check(actor.home_bounds.has_point(actor.cell) and world.map.is_floor(actor.cell), "shop movement")
		cells[actor.cell] = true
	_check(cells.size() >= 3, "active seller")
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var decoded := ExpeditionSave.decode_local(saved, REGULAR, ELITE, BALANCE)
	_check(not decoded.is_empty() and decoded.enemies[-1].home_bounds == actor.home_bounds, "shop save")
	if not decoded.is_empty():
		var copy: DungeonMap = decoded.map
		for door in copy.doors.values():
			door.state = DungeonDoor.State.OPEN
		_check(copy.distances(copy.start)[copy.index(actor.cell)] >= 0, "reachable after opening doors")
	saved.enemies[-1].outpost.bounds = Rect2i()
	_check(ExpeditionSave.decode_local(saved, REGULAR, ELITE, BALANCE).is_empty(), "invalid merchant bounds rejected")


func _test_aggro(world: WorldState) -> void:
	var captain: EnemyState
	for actor in world.enemies:
		if actor.outpost_role == "captain":
			captain = actor
		elif not actor.neutral:
			actor.hp = 0
	world.map.remove_defeated_mentor()
	world.map.patrols_initialized = true
	for dir in DungeonMap.DIRECTIONS:
		var nearby := captain.cell + dir
		if world.map.is_floor(nearby) and not world.traversal_occupancy().has(nearby):
			world.player.cell = nearby
			break
	_check(not world.meditation_blocked() and not world.rest_threat_visible(), "neutral safe")
	var turn := TurnSystem.new(world, MathSettings.new(), true, true)
	_check(not turn.move(captain.cell - world.player.cell, 0), "no accidental aggro")
	OutpostPopulation.provoke(world, captain)
	for actor in world.enemies:
		if actor.outpost_role != "":
			_check(actor.neutral == (actor.outpost_squad != captain.outpost_squad), "only patrol retaliates")
	var path := "user://outpost_test.save"
	_check(world.save_expedition(7, path) == OK, "save")
	var loaded := WorldState.load_expedition(BALANCE, SETTINGS, REGULAR, ELITE, path)
	WorldState.clear_saved_expedition(path)
	_check(not loaded.is_empty(), "reload")
	if loaded.is_empty():
		return
	var after: WorldState = loaded.world
	_check(_signature(world) == _signature(after), "persistence and no duplicates")
	var foe := after.enemy_at(captain.cell)
	_check(after.rest_threat_visible() and after.meditation_blocked(), "provoked patrol threatening")
	_check(FieldAggro.hostile(after.map.field_hostilities, FieldAggro.EXPLORERS, foe.profile.field_faction), "reciprocal hostility")
	_check(SkeletonPatrols.new(after).advance(null) == foe, "reloaded captain ambush")
