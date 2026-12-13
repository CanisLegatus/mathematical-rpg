extends SceneTree

const SETTINGS := preload("res://data/dungeon.tres")
const BALANCE := preload("res://data/balance.tres")
const REGULAR := preload("res://data/skeleton.tres")
const ELITE := preload("res://data/elite.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _fixture() -> WorldState:
	var world := WorldState.new(42, BALANCE, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(44, 28))
	world.map.biome = RoomCatalog.Biome.STARTER
	world.map.start = Vector2i(3, 5)
	world.map.exit = WorldState.NO_EXIT
	world.map.district_type = "district_fixture"
	world.enemies.clear()
	for y in range(1, 21):
		for x in range(1, 40):
			var cell := Vector2i(x, y)
			world.map.carve(cell)
			world.map.district_at[cell] = "homes" if x <= 10 else "road" if x <= 20 else "catacombs" if x <= 31 else "market"
	world.map.district_at[Vector2i(23, 8)] = "waste"
	world.map.district_anchors = {"homes": [Vector2i(7, 9)], "market": [Vector2i(34, 9)]}
	world.player.cell = world.map.start
	world.reveal_from_player()
	return world


func _run() -> void:
	var world := _fixture()
	var map := world.map
	var regular := EnemyState.new(REGULAR, Vector2i(23, 8), 1, false, BALANCE)
	var giant := EnemyState.new(OutpostRoster.typed_profile(EnemyProfile.Kind.DROWNED), Vector2i(30, 8), 1, false, BALANCE)
	world.enemies.assign([regular, giant])
	var round := SkeletonPatrols.new(world)
	_check(not round._safe_spawn(Vector2i(36, 8), {}), "Replenishment cannot spawn skeletons in market")
	_check(round._safe_spawn(Vector2i(27, 8), {}), "Replenishment permits unseen catacomb floor")
	_check(round._spawn_batch(5, 6, true) >= 2, "A seeded reinforcement pack materializes in a legal district")
	for actor in world.enemies:
		_check(DistrictRoutines.footprint_allowed(map, actor.cell, actor.field_footprint(),
			DistrictRoutines.habitat(actor.profile.kind)), "Spawn validates every occupied tile")
	_check(not DistrictRoutines.footprint_allowed(map, Vector2i(31, 8), 2, DistrictRoutines.DROWNED),
		"A giant may not straddle catacombs and a market")
	_check(not round._routine_step(regular, Vector2i(21, 8), Vector2i(20, 8)), "Idle skeletal movement cannot step into road")
	_check(EnemyFieldGeometry.can_step(map, Vector2i(21, 8), Vector2i(20, 8), 1, {}),
		"The same edge still admits pursuit and regular geometry")
	regular.cell = Vector2i(19, 8)
	_check(round._wander(regular) == Vector2i(20, 8) or round._wander(regular) == Vector2i(20, 7) or round._wander(regular) == Vector2i(20, 9),
		"After off-habitat pursuit, skeletons take a valid return step")
	var civilian := OutpostPopulation._make(BALANCE, Vector2i(17, 7), "citizen", 4, 1)
	world.enemies.assign([civilian])
	var distinct := {}
	for i in 45:
		map.patrol_turns += 1
		var next := DistrictRoutines.routine_step(world, civilian, world.traversal_occupancy())
		if next != civilian.cell:
			civilian.move_on_field(next)
		distinct[civilian.cell] = true
		_check(map.district_at[civilian.cell] in DistrictRoutines.CIVIL, "Civilian cannot take a shortcut through hostile terrain")
	_check(distinct.size() > 3, "Civilian traverses legal streets instead of remaining stuck at the market barrier")
	print("DISTRICT_NPC_ROUTINES: ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
