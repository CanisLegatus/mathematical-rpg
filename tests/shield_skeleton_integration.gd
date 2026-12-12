extends SceneTree

var _game: Node
var _arena: ProfessorArena
var _duel: ShieldSkeletonDuel
var _enemy: EnemyState
var _checks := 0
var _errors := 0
var _demo := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(why)


func _run() -> void:
	_demo = OS.get_cmdline_user_args().has("demo")
	root.size = Vector2i(444, 888)
	_game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	_game._save_path = "user://shield-skeleton-integration-%d.save" % Time.get_ticks_usec()
	root.add_child(_game)
	await process_frame
	await _enter()
	if _duel == null:
		quit(1)
		return

	_check(ProfessorArena.skeleton_backdrop(_game._turns.world.map, _enemy.cell) == ProfessorArena.SkeletonBackdrop.CRYPT
		and _arena._artwork.texture.resource_path.ends_with("crypt.webp"),
		"A normal patrol room uses its matching battle art through the gameplay entry point")
	var passage := DungeonMap.new(Vector2i(16, 16))
	for x in range(1, 14):
		passage.carve(Vector2i(x, 5))
	_check(ProfessorArena.skeleton_backdrop(passage, Vector2i(7, 5)) == ProfessorArena.SkeletonBackdrop.CORRIDOR,
		"A narrow passage gets the corridor backdrop")
	for y in range(1, 14):
		for x in range(1, 14):
			passage.carve(Vector2i(x, y))
	_check(ProfessorArena.skeleton_backdrop(passage, Vector2i(7, 7)) == ProfessorArena.SkeletonBackdrop.HALL,
		"A wide open room gets the large hall backdrop")
	if _demo:
		await create_timer(0.55).timeout
		_demo_weapon_seed(0)
		_press(ProfessorDuel.Action.BLOCK)
		await _wait(func() -> bool: return not _arena._playing)
		_check(_has_event("sword"), "Capture includes a standard sword hit")
		await create_timer(0.28).timeout
		_demo_weapon_seed(1)
		_press(ProfessorDuel.Action.BLOCK)
		await _wait(func() -> bool: return not _arena._playing)
		_check(_has_event("shield_bash"), "Capture includes a standard shield hit")
		await create_timer(0.38).timeout

	_duel._ordinary_since_charge = 3
	var initial_hp := _duel.player_hp
	_press(ProfessorDuel.Action.BLOCK)
	_check(await _wait(func() -> bool: return not _arena._playing), "The shield-raising action finishes")
	_check(_duel.professor_charged and _duel.player_hp == initial_hp
		and _arena._result.text.begins_with("Таран"),
		"Blockade telegraphs a ram instead of attacking this turn")
	if _demo:
		await create_timer(0.68).timeout
	_press(ProfessorDuel.Action.CAST)
	if _demo:
		await create_timer(0.78).timeout
	_answer()
	_check(await _wait(func() -> bool: return _arena._skeleton._breaking), "A landed spell physically scatters the rig")
	_check(_arena._skeleton._fragments.size() == 17 and _duel.player_hp == initial_hp,
		"Each bone is independent and the interrupted turn deals no damage")
	var skull_after_impact := _arena._skeleton._fragments[0].pos
	await create_timer(0.16).timeout
	_check(_arena._skeleton._fragments[0].pos.distance_to(skull_after_impact) > 5.0,
		"The skull is a moving body, not baked into a still")
	var rig := _arena._skeleton
	_check(await _wait(func() -> bool: return rig._fragments[0].wall_hits > 0),
		"The independently moving skull actually hits the arena wall")
	_check(rig._fragments[0].vel.x < 0.0, "The skull rebounds back into the arena")
	_check(await _wait(func() -> bool: return rig._fracture_time >= rig.FALL_TIME + 0.51),
		"The survivor has a distinct reconstruction phase")
	_check(rig._join_progress(9) > 0.99 and rig._join_progress(1) > 0.0
		and rig._join_progress(1) < 1.0 and rig._join_progress(0) == 0.0 and _arena._playing,
		"Feet lock first, ribs follow, and the head still waits while the turn stays closed")
	_check(await _wait(func() -> bool: return not _arena._playing), "The bones finish reassembling before giving control back")
	_check(_arena._skeleton._alive and not _duel.professor_charged and _has_event("reassemble") and not _has_event("ram"),
		"Surviving enemy reassembles and loses its response instead of charging")
	if _demo:
		await create_timer(0.68).timeout

	_duel._ordinary_since_charge = 3
	_press(ProfessorDuel.Action.BLOCK)
	_check(await _wait(func() -> bool: return not _arena._playing), "The next blockade finishes")
	if _demo:
		await create_timer(0.75).timeout
	_press(ProfessorDuel.Action.STRIKE)
	_check(await _wait(func() -> bool: return _arena._status.text == "УДАР О СТЕНУ"), "Uninterrupted ram reaches the wall beat")
	_check(_arena._hero.position.x < _arena._hero_home.x - 25.0
		and initial_hp - _duel.player_hp >= 18, "The heavy hit physically displaces the hero and removes real HP")
	_check(await _wait(func() -> bool: return not _arena._playing), "Ram finishes")
	if _demo:
		await create_timer(0.76).timeout

	# The second real cast is lethal at this point. Retreating was never available.
	_check(not _arena._exit.visible and (_game._turns as TurnSystem).phase == TurnSystem.Phase.COMBAT,
		"Expedition battles can't close early as if they were sparring")
	_press(ProfessorDuel.Action.CAST)
	if _demo:
		await create_timer(0.8).timeout
	_answer()
	_check(await _wait(func() -> bool: return not _arena._playing), "Final spell completes")
	_check(_duel.phase == ProfessorDuel.Phase.VICTORY and not _arena._skeleton._alive,
		"A lethal spell leaves the rig down rather than reassembling")
	if _demo:
		await create_timer(0.75).timeout
	var hp_after := _duel.player_hp
	_arena._exit.pressed.emit()
	_check(_enemy.hp == 0 and _enemy.behavior == EnemyState.Behavior.DEAD and _game._turns.world.player.experience > 0,
		"Victory commits death and XP to the real expedition")
	_check(_game._turns.world.player.hp == hp_after and _game._turns.phase == TurnSystem.Phase.PLAYER,
		"Combat damage persists when returning to the field")
	WorldState.clear_saved_expedition(_game._save_path)
	_game.queue_free()
	await process_frame
	if _errors == 0:
		print("SHIELD_SKELETON_INTEGRATION_OK: %d checks" % _checks)
	quit(int(_errors > 0))


func _enter() -> void:
	_game._enable_field_encounters = false
	_game._seed_input.text = "42"
	_game._start()
	var world: WorldState = _game._turns.world
	var room := DungeonMap.new(Vector2i(17, 11))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = Vector2i(5, 5)
	room.exit = WorldState.NO_EXIT
	for y in range(2, 9):
		for x in range(2, 15):
			room.carve(Vector2i(x, y))
	_enemy = EnemyState.new(_game.SKELETON, room.start + Vector2i.RIGHT, 1, false, _game.BALANCE)
	world.map = room
	world.player.cell = room.start
	world.enemies.assign([_enemy])
	world._residents[world.coordinates] = {"map": room, "enemies": world.enemies}
	world._known_cells.clear()
	world._known_doors.clear()
	world.reveal_from_player()
	_game._refresh()
	if _demo:
		await create_timer(0.55).timeout
	_game._move(Vector2i.RIGHT)
	_arena = _game._professor_arena
	_duel = _game._turns.skeleton_duel
	_check(_duel != null and _arena.visible and _arena._skeleton_mode and not _game._battle.visible,
		"Walking into an actual classic-dungeon skeleton opens the cinematic arena")
	_check(_duel != null and _duel.enemy_state == _enemy and _duel.professor_hp >= 30,
		"The same expedition entity has enough HP to demonstrate both modes")


func _demo_weapon_seed(expected: int) -> void:
	# The recording is staged to show both normal animations. Only choose
	# a repeatable RNG seed; still take the real gameplay and UI path.
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1, 150):
		probe.seed = seed_value
		if probe.randi_range(0, 1) == expected and probe.randf() > 0.6:
			_duel._rng.seed = seed_value
			return


func _has_event(kind: String) -> bool:
	return _duel.last_exchange.any(func(entry: Dictionary) -> bool: return entry.get("kind") == kind)


func _press(action: ProfessorDuel.Action) -> void:
	(_arena._buttons[action] as Button).pressed.emit()


func _answer() -> void:
	for digit: String in str(_duel._answer_value):
		for btn: Button in _arena._keypad_grid.get_children():
			if btn.text == ("−" if digit == "-" else digit):
				btn.pressed.emit()
				break
	_arena._send.pressed.emit()


func _wait(condition: Callable) -> bool:
	for i in range(250):
		if condition.call():
			return true
		await create_timer(0.018).timeout
	return false
