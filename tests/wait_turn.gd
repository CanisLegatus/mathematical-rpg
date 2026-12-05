extends SceneTree

const SETTINGS: DungeonSettings = preload("res://data/dungeon.tres")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const ARITHMETIC: MathSettings = preload("res://data/arithmetic.tres")
const REGULAR: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var world := WorldState.new(42, BALANCE, SETTINGS, REGULAR, ELITE)
	world.map = DungeonMap.new(Vector2i(9, 9))
	for y in range(1, 8):
		for x in range(1, 8):
			world.map.carve(Vector2i(x, y))
	var origin := Vector2i(3, 3)
	world.player.cell = origin
	world.map.exit = origin
	var pursuer := EnemyState.new(REGULAR, Vector2i(6, 3), 1, false, BALANCE)
	pursuer.behavior = EnemyState.Behavior.ALERT
	pursuer.field_step_remainder = 25
	world.enemies.assign([pursuer])
	var turns := TurnSystem.new(world, ARITHMETIC)
	_check(turns.wait_turn(10) and turns.turn_count == 1, "Wait must spend exactly one turn")
	_check(world.player.cell == origin and world.floor_number == 1, "Wait must not move or use a staircase")
	_check(pursuer.cell != Vector2i(6, 3) and (pursuer.cell - origin).abs().x == 2, "Pursuer must take its normal turn")
	pursuer.cell = origin + Vector2i.RIGHT
	_check(turns.wait_turn(20) and turns.phase == TurnSystem.Phase.COMBAT and turns.turn_count == 2,
		"An adjacent pursuer must be allowed to initiate its normal combat")
	_check(not turns.wait_turn(21) and turns.turn_count == 2 and world.player.cell == origin,
		"No wait is permitted during combat")

	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://test-wait-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	await process_frame
	turns = game._turns
	world = turns.world
	origin = world.player.cell
	game._path.append(origin + Vector2i.RIGHT)
	_check(game._wait_button.is_visible_in_tree() and game._wait_button in game._dungeon_view.pointer_exclusions,
		"The expedition wait button must be visible and intercept map taps")
	var click_position: Vector2 = game._wait_button.get_global_transform_with_canvas() * (game._wait_button.size * 0.5)
	for state in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = click_position
		click.pressed = state
		root.push_input(click, true)
	await process_frame
	_check(turns.turn_count == 1 and world.player.cell == origin and game._path.is_empty(),
		"Clicking Wait must spend one stationary turn and cancel an existing route")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key)
	_check(turns.turn_count == 2 and world.player.cell == origin, "Space must wait exactly one turn")
	key.echo = true
	root.push_input(key)
	_check(turns.turn_count == 2, "Holding Space must not keep passing turns")
	game._open_atlas()
	key.echo = false
	root.push_input(key)
	_check(turns.turn_count == 2, "The atlas cannot pass a turn through to the dungeon")
	game._close_atlas()
	game._return_to_menu()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("WAIT_TURN_OK")
	quit(int(_errors > 0))
