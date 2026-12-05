extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const ARITHMETIC = preload("res://data/arithmetic.tres")

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(18, 12))
	world.map.biome = RoomCatalog.Biome.STARTER
	for x in range(2, 15):
		for y in range(2, 10):
			world.map.carve(Vector2i(x, y))
	world.player.cell = Vector2i(5, 6)
	var target := Vector2i(9, 6)
	var foe := EnemyState.new(REGULAR, target, 1, false, RULES)
	world.enemies.append(foe)
	world.player.hp = 5
	world.player.wound_hp = 10
	world.reveal_from_player()
	var exploration_count := world.explored_cells().size()
	_require(world.visible_cells().has(target), "ordinary vision before rest")
	var turns := TurnSystem.new(world, ARITHMETIC, true, true)
	_require(turns.begin_rest() == TurnSystem.Rest.CONTINUES, "rest may start with a foe outside the two-cell danger zone")
	_require(not world.visible_cells().has(target) and world.explored_cells().size() == exploration_count, "rest clips visible cells without unlearning map")
	var result := TurnSystem.Rest.CONTINUES
	for i in range(12):
		result = turns.rest_turn(i * 500 + 200)
		if result != TurnSystem.Rest.CONTINUES:
			break
	_require(result == TurnSystem.Rest.DANGER and not turns.resting, "actual animated patrol should stop rest")
	_require(foe.cell != target and (foe.cell - world.player.cell).length_squared() <= 4, "patrol actually closes the distance toward player")
	_require(world.visible_cells().has(target), "normal sight restored by an actual patrolling enemy")
	_require(world.player.wound_hp == 10 and world.player.hp < world.player.recoverable_hp(), "interrupted rest cannot fix wounds or fill HP")
	if not _failed:
		print("PATROL_REST_INTEGRATION_OK")
	quit(int(_failed))

func _require(condition: bool, why: String) -> void:
	if not condition:
		push_error(why)
		_failed = true
