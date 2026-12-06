extends SceneTree

var _game: Node
var _world: WorldState
var _checks := 0
var _failures := 0
const START := Vector2i(5, 5)
const GOAL := Vector2i(16, 5)


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _fixture(enemy_x: int = -1, chase := false) -> EnemyState:
	_game._seed_input.text = "42"
	_game._start()
	_world = _game._turns.world
	var room := DungeonMap.new(Vector2i(22, 12))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = START
	for x in range(2, 20):
		room.carve(Vector2i(x, 5))
	_world.map = room
	_world.player.cell = START
	_world.enemies.clear()
	var enemy: EnemyState
	if enemy_x > 0:
		enemy = EnemyState.new(_game.SKELETON, Vector2i(enemy_x, 5), 1, false, _game.BALANCE)
		if chase:
			enemy.field_step_remainder = 25
			enemy.behavior = EnemyState.Behavior.CHASE
		_world.enemies.append(enemy)
	_world._residents[_world.coordinates] = {"map": room, "enemies": _world.enemies}
	_world.reveal_from_player()
	for x in range(2, 20):
		_world.explored_cells()[Vector2i(x, 5)] = true
	_game._refresh()
	return enemy


func _click_stop(position: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = position
	click.pressed = down
	root.push_input(click, true)


func _run() -> void:
	root.size = Vector2i(444, 888)
	_game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	_game._save_path = "user://autorun-%d.save" % Time.get_ticks_usec()
	root.add_child(_game)
	await process_frame
	_game.set_process(false)
	var foe := _fixture(12)
	_check(not _world.visible_cells().has(foe.cell), "Enemy is actually outside vision before the tap")
	_game._route_to(GOAL)
	_check(_world.player.cell == START + Vector2i.RIGHT and _world.visible_cells().has(foe.cell),
		"One committed step exposes a real enemy")
	_check(_game._path.is_empty() and _game._segment_brakes and "Враг" in _game._toast_label.text,
		"The remaining path is discarded at the first sighting and the current step brakes")
	_game._advance_route(4.0)
	_check(_world.player.cell == START + Vector2i.RIGHT and not _game._route_active and _game._turns.turn_count == 1,
		"Even a long frame cannot sneak another step or spend another turn")
	_check(_game._turns.phase == TurnSystem.Phase.PLAYER, "Sight alone does not force a fight")
	_game._route_to(START)
	_game._advance_route(3.0)
	_check(_world.player.cell == START, "The player can immediately order a retreat")

	foe = _fixture(13, true)
	_game._route_to(GOAL)
	_game._advance_route(4.0)
	_check(foe.cell.x == 12 and _world.player.cell.x == 6 and _game._turns.turn_count == 1,
		"An already advancing patrol entering sight on its own turn also stops the run")

	foe = _fixture(13)
	foe.field_step_origin = foe.cell
	foe.field_step_path = [Vector2i(12, 5), Vector2i(11, 5), Vector2i(12, 5), Vector2i(13, 5)]
	_check(not _game._route_visible_enemies(_world).has(foe) and _game._route_visible_enemies(_world, true).has(foe),
		"A hostile that crosses the sight boundary is seen even when its final tile is hidden")
	_game._dungeon_view._refresh_visibility(_world)
	var sprite: Sprite2D = _game._dungeon_view._sprite_by_foe[foe]
	var motion: Tween = _game._dungeon_view._motions[sprite]
	motion.custom_step(_game._dungeon_view.STEP_SECONDS * 0.50)
	_check(sprite.visible and sprite.position.is_equal_approx(_game._dungeon_view._tile_position(Vector2i(11, 5))),
		"Fast movement follows the intervening visible waypoint instead of jumping to the final tile")
	motion.custom_step(_game._dungeon_view.STEP_SECONDS)
	_check(not sprite.visible and sprite.position.is_equal_approx(_game._dungeon_view._tile_position(foe.cell)),
		"Fast movement finishes hidden if the final tile is outside sight")

	_fixture()
	_game._route_to(GOAL)
	_game._advance_route(4.0)
	_check(_world.player.cell == GOAL and _game._turns.turn_count == GOAL.x - START.x,
		"A clear route is still continuous to the selected destination")

	_fixture()
	# Let Godot lay out the bottom HUD before exercising real input.
	await process_frame
	await process_frame
	var stop: Button = _game._stop_button
	var idle_stop_rect := stop.get_global_rect()
	var idle_wait_rect: Rect2 = _game._wait_button.get_global_rect()
	_check(stop.is_visible_in_tree() and stop.disabled and stop.icon != null
		and _game._wait_button.is_visible_in_tree() and not _game._wait_button.disabled,
		"Idle explorer keeps Wait enabled and the independent Stop icon dimmed")
	_game._route_to(GOAL)
	_game._advance_route(_game._segment_duration / 2.0)
	var halfway: Vector2 = _game._dungeon_view.hero_visual_position()
	var committed: Vector2 = _game._dungeon_view._tile_position(START + Vector2i.RIGHT)
	_check(stop.is_visible_in_tree() and not stop.disabled and _game._wait_button.is_visible_in_tree()
		and _game._wait_button.disabled and stop.get_global_rect().is_equal_approx(idle_stop_rect)
		and _game._wait_button.get_global_rect().is_equal_approx(idle_wait_rect)
		and stop in _game._dungeon_view.pointer_exclusions and not halfway.is_equal_approx(committed),
		"Stop enables in its fixed slot during movement and captures input from the map")
	_game._pending_manual = Vector2i.LEFT
	var stop_pos: Vector2 = stop.get_global_transform_with_canvas() * (stop.size * 0.5)
	_click_stop(stop_pos, true)
	_check(not _game._route_active and _game._path.is_empty() and _game._pending_manual == Vector2i.ZERO
		and _game._dungeon_view.hero_visual_position().is_equal_approx(committed),
		"The HUD press immediately snaps to the committed tile and clears all pending movement")
	_click_stop(stop_pos, false)
	_game._advance_route(4.0)
	_check(_world.player.cell == START + Vector2i.RIGHT and _game._turns.turn_count == 1
		and _game._turns.phase == TurnSystem.Phase.PLAYER,
		"Releasing over the now disabled Stop icon neither spends a turn nor sends a map tap")
	_game._route_to(START)
	_game._advance_route(4.0)
	_check(_world.player.cell == START and _game._turns.turn_count == 2,
		"A new order immediately works after an explicit Stop")

	_fixture()
	_game._route_to(GOAL)
	stop_pos = root.get_final_transform() * stop.get_global_transform_with_canvas() * (stop.size * 0.5)
	var touch := InputEventScreenTouch.new()
	touch.position = stop_pos
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	_check(not _game._route_active and _game._path.is_empty(),
		"Touch presses the same Stop control before lift-off")
	var release := touch.duplicate() as InputEventScreenTouch
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame
	_game._advance_route(4.0)
	_check(_world.player.cell == START + Vector2i.RIGHT and _game._turns.turn_count == 1,
		"The released touchscreen tap likewise never leaks to the adjacent HUD or map")

	foe = _fixture(6)
	_game._route_to(foe.cell)
	_check(_game._turns.field_encounter != null and _game._turns.field_encounter.player_initiated,
		"Tapping a visible enemy directly remains an intentional attack")

	_fixture()
	_game._rest_button.pressed.emit()
	_check(not _game._turns.resting and not _world.resting_sight and _game._turns.turn_count == 0
		and "Отдых не начался" in _game._toast_label.text,
		"Full health declines rest explicitly, with no turn or visibility change")
	_world.player.hp -= 1
	_game._rest_button.pressed.emit()
	_check(_game._turns.resting and _world.sight_radius == 2 and _game._rest_clock > FieldFog.TRANSITION_SECONDS,
		"An actual rest shows two-cell sight long enough for the fade to complete")
	_game._advance_rest(_game._rest_clock + 0.01)
	_check(not _game._turns.resting and _world.sight_radius == WorldState.FOG_RADIUS
		and _world.player.hp == _world.player.max_hp,
		"On reaching full HP normal sight returns")

	_game._save_timer.stop()
	WorldState.clear_saved_expedition(_game._save_path)
	_game.queue_free()
	await process_frame
	if _failures == 0:
		print("AUTORUN_THREAT_STOP_OK: %d checks" % _checks)
	quit(int(_failures > 0))
