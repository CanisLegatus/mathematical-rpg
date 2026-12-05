extends SceneTree

const SETTINGS: DungeonSettings = preload("res://data/dungeon.tres")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const ARITHMETIC: MathSettings = preload("res://data/arithmetic.tres")
const REGULAR: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")
const SOUTH_EAST := Vector2i(1, 1)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_movement_rules()
	_test_pursuit()
	await _test_touch_and_keys()
	if _failures == 0:
		print("DIAGONAL_MOVEMENT_OK")
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _fixture(start: Vector2i) -> WorldState:
	var world := WorldState.new(42, BALANCE, SETTINGS, REGULAR, ELITE)
	world.map = DungeonMap.new(Vector2i(9, 9))
	for y in range(1, 8):
		for x in range(1, 8):
			world.map.carve(Vector2i(x, y))
	world.map.start = start
	world.map.exit = Vector2i(7, 7)
	world.player.cell = start
	world.enemies.clear()
	return world


func _spawn(world: WorldState, cell: Vector2i, alerted := false) -> EnemyState:
	var enemy := EnemyState.new(REGULAR, cell, 1, false, BALANCE)
	if alerted:
		enemy.behavior = EnemyState.Behavior.ALERT
		# Exercise routing on a tick where the 75% pursuer can step.
		enemy.field_step_remainder = 25
	world.enemies.append(enemy)
	return enemy


func _test_movement_rules() -> void:
	var start := Vector2i(2, 2)
	var world := _fixture(start)
	var map := world.map
	var goal := start + 3 * SOUTH_EAST
	var route := ExplorationMap.route(world, goal)
	_check(route.size() == 3 and route[0] == start + SOUTH_EAST,
		"Tap path did not minimize movement turns through the room")
	_check(map.movement_distances(start)[map.index(goal)] == 3 and map.distances(start)[map.index(goal)] == 6,
		"Movement distance or cardinal generation distance is incorrect")
	for direction: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), SOUTH_EAST, Vector2i(-1, 1)]:
		world.player.cell = start
		var turns := TurnSystem.new(world, ARITHMETIC)
		_check(turns.move(direction, 10) and turns.turn_count == 1 and world.player.cell == start + direction,
			"Diagonal move should be one turn in each quadrant")

	world.player.cell = start
	var turns := TurnSystem.new(world, ARITHMETIC)
	var close := start + SOUTH_EAST
	map.block(start + Vector2i.RIGHT)
	_check(not turns.move(SOUTH_EAST, 10) and turns.turn_count == 0,
		"A blocked diagonal should neither move nor spend a turn")
	route = ExplorationMap.route(world, close)
	_check(route == [start + Vector2i.DOWN, close], "Tap path cut through a blocked corner or refused a detour")
	map.carve(start + Vector2i.RIGHT)
	map.add_object(FieldObject.new(0, 0, 0, Rect2i(start + Vector2i.DOWN, Vector2i.ONE)))
	_check(not turns.move(SOUTH_EAST, 10) and ExplorationMap.route(world, close) == [start + Vector2i.RIGHT, close],
		"Solid furniture must block a diagonal flank")
	world = _fixture(start)
	var blocker := _spawn(world, start + Vector2i.RIGHT)
	var target := _spawn(world, close)
	_check(not world.map.can_step(start, close, world.enemy_occupancy(), true),
		"Explicit attack target did not respect another living actor on the flank")
	_check(ExplorationMap.route(world, close) == [start + Vector2i.DOWN, close],
		"Explicit enemy destination should be reachable around another actor")
	blocker.hp = 0
	turns = TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(SOUTH_EAST, 10) and turns.combat != null and turns.combat.enemy == target
		and world.player.cell == start, "Attacking diagonally should enter combat without stepping through the enemy")
	world = _fixture(start)
	world.map.exit = close
	turns = TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(SOUTH_EAST, 10) and world.floor_number == 2 and turns.turn_count == 1,
		"Diagonal step onto stairs must still advance a floor in one turn")


func _test_pursuit() -> void:
	var start := Vector2i(1, 2)
	var world := _fixture(start)
	var hunter := _spawn(world, Vector2i(4, 4), true)
	var turns := TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(Vector2i.RIGHT, 10) and hunter.cell == Vector2i(3, 3) and turns.phase == TurnSystem.Phase.PLAYER,
		"An alerted pursuer did not take a useful diagonal")

	world = _fixture(start)
	hunter = _spawn(world, Vector2i(4, 4), true)
	var blocker := _spawn(world, Vector2i(3, 4))
	turns = TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(Vector2i.RIGHT, 10) and hunter.cell == Vector2i(4, 3) and hunter.cell != blocker.cell,
		"Enemy must find a detour instead of clipping through a living ally")

	world = _fixture(start)
	hunter = _spawn(world, Vector2i(3, 3))
	turns = TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(Vector2i.RIGHT, 10) and turns.combat != null and turns.combat.enemy == hunter,
		"A diagonal melee encounter should start across a free corner")

	world = _fixture(start)
	world.map.block(Vector2i(3, 2))
	hunter = _spawn(world, Vector2i(3, 3), true)
	turns = TurnSystem.new(world, ARITHMETIC)
	_check(turns.move(Vector2i.RIGHT, 10) and turns.combat == null and hunter.cell == Vector2i(2, 3),
		"Enemy started melee through a wall instead of taking the legal way around")


func _test_touch_and_keys() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game._start_preview(RoomCatalog.Biome.STARTER)
	game.set_process(false)
	var world: WorldState = game._turns.world
	var view: DungeonView = game._dungeon_view
	var origin := Vector2i.ZERO
	for cell: Vector2i in world.map.rooms:
		if world.map.is_floor(cell) and world.map.can_step(cell, cell + SOUTH_EAST):
			origin = cell
			break
	if origin == Vector2i.ZERO:
		_check(false, "No diagonal in Starter showcase")
		game.queue_free()
		await process_frame
		return
	world.player.cell = origin
	game._refresh()
	view.focus_on(origin)
	await process_frame
	var goal := origin + SOUTH_EAST
	var pixel := view._viewport.get_canvas_transform() * view._tile_position(goal)
	var local := pixel * view.size / Vector2(view._viewport.size)
	var position := root.get_final_transform() * view.get_global_transform_with_canvas() * local
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = position
		touch.pressed = pressed
		Input.parse_input_event(touch)
	await process_frame
	_check(world.player.cell == goal and game._route_active,
		"Touch did not select the diagonal tile in the game")
	var expected: float = game.ROUTE_CELL_SECONDS * sqrt(2.0) / game._route_speed_area(true, true)
	_check(is_equal_approx(game._segment_duration, expected),
		"Diagonal traversal must keep the same rendered pixels per second")
	game._advance_route(game._segment_duration + 0.001)
	_check(not game._route_active and view.hero_visual_position().distance_to(view._tile_position(goal)) < 0.1,
		"Diagonal traversal did not settle on the destination")
	var key := InputEventKey.new()
	key.keycode = KEY_KP_7
	key.physical_keycode = KEY_KP_7
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	_check(world.player.cell == origin, "Numpad 7 did not walk northwest")
	game.queue_free()
	await process_frame
