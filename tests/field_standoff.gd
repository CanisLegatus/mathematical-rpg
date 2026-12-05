extends SceneTree

var _game: Node
var _turns: TurnSystem
var _world: WorldState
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


func _fixture(specs: Array[Vector2i], start := Vector2i(8, 8)) -> void:
	_game._seed_input.text = "42"
	_game._start()
	_turns = _game._turns
	_world = _turns.world
	var room := DungeonMap.new(Vector2i(20, 17))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = start
	room.exit = WorldState.NO_EXIT
	for y in range(3, 14):
		for x in range(3, 14):
			room.carve(Vector2i(x, y))
	for x in range(14, 17):
		room.carve(Vector2i(x, 8))
	room.add_door(DungeonDoor.new(Vector2i(14, 8), Vector2i.RIGHT, DungeonDoor.State.LOCKED))
	_world.map = room
	_world.player.cell = start
	_world.enemies.clear()
	for cell in specs:
		_world.enemies.append(EnemyState.new(_game.SKELETON, cell, 1, false, _game.BALANCE))
	_world._residents[_world.coordinates] = {"map": room, "enemies": _world.enemies}
	_world.reveal_from_player()
	_game._refresh()


func _until(check: Callable) -> bool:
	for i in range(220):
		if check.call():
			return true
		await create_timer(0.02).timeout
	return false


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	_demo = OS.get_cmdline_user_args().has("demo")
	root.size = Vector2i(444, 888)
	_game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	_game._save_path = "user://standoff-test-%d.save" % Time.get_ticks_usec()
	root.add_child(_game)
	await process_frame
	var trio: Array[Vector2i] = [Vector2i(9, 8), Vector2i(11, 6), Vector2i(11, 10), Vector2i(15, 8)]
	_fixture(trio)
	if _demo:
		await _wait(0.60)
	var starting_hp := _world.player.hp
	_game._wait_turn()
	var encounter := _turns.field_encounter
	var panel: FieldEncounterPanel = _game._field_panel
	_check(encounter != null and panel.visible and _turns.phase == TurnSystem.Phase.STANDOFF,
		"A hostile approach pauses on the real exploration view")
	if encounter == null:
		quit(1)
		return
	_check(encounter.roster.size() == 3 and not encounter.roster.has(_world.enemies[-1]),
		"Two reachable enemies reinforce; a locked door excludes the fourth")
	_check(_game._dungeon_view._combat_routes.ribbons.size() == 2, "Two true approach paths produce ribbons")
	_check(await _until(func() -> bool: return not panel._flee.disabled), "The two choices unlock after the camera and arrivals")
	if _demo:
		await _wait(0.44)
	panel._flee.pressed.emit()
	_check(encounter.trial != null and _world.player.stamina_spent == 3 and _world.player.hp == starting_hp,
		"Starting a timed flee costs stamina immediately and no health")
	if _demo:
		await _wait(0.64)
	panel._entry.text = str(encounter.trial.problem.answer)
	panel._submit.pressed.emit()
	_check(await _until(func() -> bool: return not _game._escape_animating and not panel.visible), "The retreat finishes before normal input returns")
	_check(_turns.phase == TurnSystem.Phase.PLAYER and _world.player.hp == starting_hp
		and _world.player.cell != encounter.hero_cell and (Vector2(_world.player.cell - encounter.hero_cell).length() <= 2.85),
		"Correct answer retreats on the map with health intact")
	var serialized := ExpeditionSave.encode_player(_world.player)
	var restored := PlayerState.new(_game.BALANCE)
	_check(ExpeditionSave.decode_player(restored, serialized, _world.map) and restored.stamina_spent == 3,
		"Spent stamina survives reload")
	serialized.erase("stamina_spent")
	_check(ExpeditionSave.decode_player(restored, serialized, _world.map) and restored.stamina_spent == 0,
		"Older saves without stamina still load")
	if _demo:
		await _wait(0.65)
	_fixture(trio)
	_world.player.stamina_spent = 5
	_game._wait_turn()
	_check(await _until(func() -> bool: return not panel._flee.disabled), "A second ambush can be fled")
	panel._flee.pressed.emit()
	encounter = _turns.field_encounter
	_check(encounter.trial != null and encounter.flee_difficulty > 2, "Low stamina raises the problem difficulty")
	if _demo:
		await _wait(0.62)
	panel._entry.text = str(encounter.trial.problem.answer + 1)
	panel._submit.pressed.emit()
	var duel := _turns.skeleton_duel
	_check(duel != null and duel.initiative_enabled and duel.opening_player_stamina == duel.player_stamina_max - 7,
		"Failed retreat starts the fight with the same spent stamina")
	# Opening attacks may be evaded but always belong to every enemy.
	_check(duel != null and duel.last_exchange.filter(func(e: Dictionary) -> bool: return e["actor"] == "professor").size() == 3,
		"Failed escape gives the entire enemy group its opening volley")
	_check(await _until(func() -> bool: return not _game._professor_arena._playing), "The real arena can replay the opening volley")
	if _demo:
		await _wait(0.42)
	_game._professor_arena.hide()
	_fixture(trio)
	_game._move(Vector2i.RIGHT)
	_check(_turns.field_encounter != null and _turns.field_encounter.player_initiated and panel._choice.visible == false,
		"Attackers never see a flee button on their own opening")
	_check(await _until(func() -> bool: return _turns.skeleton_duel != null), "Self attack enters after the field approach")
	_check(_turns.skeleton_duel.current_turn_slot() == -1 and _turns.skeleton_duel.last_exchange.is_empty(), "Self-initiated fight guarantees the first action")
	if not _demo:
		_game._professor_arena.hide()
		_fixture(trio)
		_game._wait_turn()
		_check(await _until(func() -> bool: return not panel._accept.disabled), "Ambush offers a deliberate accept action")
		panel._accept.pressed.emit()
		_check(_turns.skeleton_duel != null and _turns.skeleton_duel.initiative_enabled and _world.player.stamina_spent == 0,
			"Accept starts speed-based combat without spending flee stamina")
		await _until(func() -> bool: return not _game._professor_arena._playing)
		_game._professor_arena.hide()
		_fixture(trio)
		_game._wait_turn()
		_check(await _until(func() -> bool: return not panel._flee.disabled), "Timed escape can start")
		panel._flee.pressed.emit()
		_turns.field_encounter.trial.started_ms = Time.get_ticks_msec() - 7000
		_check(await _until(func() -> bool: return _turns.skeleton_duel != null), "The displayed timer actually expires into combat")
		_check(_world.player.stamina_spent == 3 and _turns.skeleton_duel.last_exchange.size() == 3,
			"Timeout is a failed flee with spent stamina and the opening enemy volley")
		await _until(func() -> bool: return not _game._professor_arena._playing)
	if not _demo:
		_game._professor_arena.hide()
		var crowded: Array[Vector2i] = [Vector2i(9,8),Vector2i(11,5),Vector2i(12,6),Vector2i(12,8),Vector2i(12,10),
			Vector2i(11,11),Vector2i(8,12),Vector2i(6,11),Vector2i(5,9),Vector2i(7,4),Vector2i(12,12),
			Vector2i(4,7),Vector2i(7,11),Vector2i(10,4),Vector2i(6,6),Vector2i(12,5)]
		_fixture(crowded)
		_game._wait_turn()
		_check(_turns.field_encounter != null and _turns.field_encounter.roster.size() == 15,
			"The real field can recruit fifteen, but never silently add a sixteenth")
		var destinations := {}
		for i in range(_turns.field_encounter.roster.size()):
			var r: Array[Vector2i] = _turns.field_encounter.routes[i]
			var endpoint := _turns.field_encounter.roster[i].cell if r.is_empty() else r[-1]
			destinations[endpoint] = true
		_check(destinations.size() == 15, "Reinforcements never land on the same field tile")
		await _until(func() -> bool: return not panel._accept.disabled)
		panel._accept.pressed.emit()
		_check(_turns.skeleton_duel != null and _turns.skeleton_duel.opponents.size() == 15,
			"Every admitted field participant has a separate arena slot")
		await _until(func() -> bool: return not _game._professor_arena._playing)
	if _demo:
		await _wait(0.72)
		root.get_node("AmbientMusic").stop()
		await _wait(0.20)
	WorldState.clear_saved_expedition(_game._save_path)
	_game.queue_free()
	await process_frame
	if _errors == 0:
		print("FIELD_STANDOFF_OK: %d checks" % _checks)
	quit(int(_errors > 0))
