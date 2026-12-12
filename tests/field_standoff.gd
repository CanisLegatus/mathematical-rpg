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


func _fixture(specs: Array[Vector2i], start := Vector2i(8, 8), mentor := WorldState.NO_EXIT) -> void:
	_game._seed_input.text = "42"
	_game._start()
	_turns = _game._turns
	_world = _turns.world
	var room := DungeonMap.new(Vector2i(20, 17))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = start
	room.mentor_cell = mentor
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


func _test_friendly_admission() -> void:
	var foes: Array[Vector2i] = [Vector2i(9, 8)]
	_game._professor_arena.hide()
	_fixture([Vector2i(9, 8), Vector2i(11, 6), Vector2i(11, 10)])
	var stand := Vector2i(5, 8)
	_world.map.mentor_cell = stand
	_game._wait_turn()
	var encounter := _turns.field_encounter
	_check(encounter != null and encounter.friendlies.size() == 1
		and encounter.friendly_origins == [stand] and encounter.friendly_routes[0] == [Vector2i(6, 8), Vector2i(7, 8)],
		"Mentor independently sees the ambush and gets a real, legal route to the hero")
	_check(_world.map.mentor_cell == stand and _world.map.mentor_battle_hp == -1,
		"Planning does not mutate the real mentor")
	if encounter == null or encounter.friendlies.is_empty():
		return
	var panel: FieldEncounterPanel = _game._field_panel
	_check(await _until(func() -> bool: return not panel._accept.disabled), "The friendly arrival allows accepting combat")
	panel._accept.pressed.emit()
	var duel := _turns.skeleton_duel
	_check(duel != null and duel.friendly_actors.size() == 1 and duel.friendly_actors[0] == encounter.friendlies[0]
		and duel.opponents.size() == 3, "The real accept button transfers the mentor and three hostile slots")
	var arena: ProfessorArena = _game._professor_arena
	_check(arena.visible and arena._friendly_rigs.size() == 1 and arena._friendly_rigs[0].visible,
		"The battle presents a visible allied rig on the hero's side")
	_check(await _until(func() -> bool: return not arena._playing), "The friendly team's opening turn animates")
	var rail := arena._turn_rail
	var slot: int = rail._slots.find(ShieldSkeletonDuel.friendly_slot(0))
	_check(slot >= 0 and rail._portraits[slot].texture == rail._mentor_icon
		and rail._cards[slot].visible, "The live turn queue displays the mentor's actual portrait")
	if duel != null and not duel.friendly_actors.is_empty():
		duel.friendly_actors[0].hp = 12
		var expected_xp := 0
		for enemy_slot in range(duel.opponents.size()):
			expected_xp += duel.opponents[enemy_slot].experience
			duel._load_slot(enemy_slot)
			duel.professor_hp = 0
		var events: Array[String] = []
		duel._check_finished(events)
		_check(_turns.finish_skeleton_duel(110) == expected_xp
			and _world.map.mentor_cell == stand and _world.map.mentor_battle_hp == 12,
			"Actual victory commits the mentor's health at his post and awards enemy XP only")
	arena.hide()
	var saved := ExpeditionSave.encode_local(_world.map, _world.enemies)
	var restored := ExpeditionSave.decode_local(saved, _game.SKELETON, _game.ELITE, _game.BALANCE)
	_check(not restored.is_empty() and restored["map"].mentor_battle_hp == 12, "Mentor combat health survives a sector snapshot")
	saved.erase("mentor_battle_hp")
	restored = ExpeditionSave.decode_local(saved, _game.SKELETON, _game.ELITE, _game.BALANCE)
	_check(not restored.is_empty() and restored["map"].mentor_battle_hp == -1, "A legacy sector grants normal initial mentor health")

	_fixture(foes)
	_world.map.mentor_cell = stand
	_turns.move(Vector2i.RIGHT, 120)
	_check(_turns.field_encounter != null and _turns.field_encounter.friendlies.size() == 1,
		"An available mentor will answer a call against an existing enemy even if the hero strikes first")

	_fixture(foes)
	_world.map.mentor_cell = Vector2i(15, 8)
	_turns.wait_turn(130)
	_check(_turns.field_encounter != null and _turns.field_encounter.friendlies.is_empty(),
		"The mentor cannot see through a locked door")

	_fixture(foes)
	var sector := _world.map
	sector.mentor_cell = Vector2i(9, 9)
	sector.tiles.fill(0)
	for cell: Vector2i in [_world.player.cell, foes[0], sector.mentor_cell]:
		sector.carve(cell)
	_check(_world._visible_from(sector.mentor_cell, _world.player.cell)
		and _world._visible_from(sector.mentor_cell, foes[0]),
		"The pinch fixture itself permits a diagonal line of sight")
	_turns.wait_turn(140)
	_check(_turns.field_encounter != null and _turns.field_encounter.friendlies.is_empty(),
		"Vision does not let the mentor clip through an occupied flank or wall")

	_fixture(foes)
	_world.map.mentor_cell = stand
	_world.map.mentor_battle_hp = 9
	_turns.wait_turn(150)
	encounter = _turns.field_encounter
	_check(encounter != null and encounter.friendlies.size() == 1
		and encounter.friendlies[0].hp == 9, "Real previous damage carries into the next fight")
	if encounter != null and _turns.begin_field_flee(151):
		_check(_turns.resolve_field_flee(str(encounter.trial.problem.answer), 152) == 1
			and _world.map.mentor_cell == stand and _world.map.mentor_battle_hp == 9,
			"A successful flee neither damages nor moves the mentor on the authoritative map")
	else:
		_check(false, "Friendly ambush allows a normal escape")

	_fixture(foes, Vector2i(8, 8), Vector2i(7, 8))
	var old_cell := _world.map.mentor_cell
	var resident := _game._dungeon_view._residents.get_node("ProfessorZhulben") as Sprite2D
	_check(resident.visible and _game._professor_button.visible, "A living nearby mentor is drawn and offers dialogue")
	_turns.wait_turn(160)
	_check(_turns.accept_field_combat() and _turns.skeleton_duel != null, "A nearby living mentor joins this real ambush")
	duel = _turns.skeleton_duel
	if duel == null or duel.friendly_actors.is_empty():
		_check(false, "The combat has a mentor casualty to commit")
		return
	duel.friendly_actors[0].hp = 0
	duel._load_slot(0)
	duel.professor_hp = 0
	duel._check_finished([])
	_turns.finish_skeleton_duel(170)
	_game._refresh()
	_check(_world.map.mentor_battle_hp == 0 and not resident.visible and not _game._professor_button.visible,
		"The finished arena hides the defeated mentor and removes his dialogue")
	_check(not _world.traversal_occupancy().has(old_cell) and _turns.move(Vector2i.LEFT, 180)
		and _world.player.cell == old_cell, "The hero can walk straight through the former mentor tile")


func _test_npc_battle_join() -> void:
	_game._professor_arena.hide()
	_fixture([Vector2i(9, 8)], Vector2i(5, 8), Vector2i(8, 8))
	var enemy := _world.enemies[0]
	var hero_hp := _world.player.hp
	_game._wait_button.pressed.emit()
	var battle: NpcBattle = _world.map.npc_battle
	_check(battle != null and battle.is_active() and battle.elapsed_turns == 1
		and _turns.phase == TurnSystem.Phase.PLAYER,
		"A hostile patrol and nearby mentor fight during Wait without attacking the hero")
	if battle == null:
		return
	_check(not _game._npc_join_button.visible and _world.player.hp == hero_hp,
		"At a distance the player observes without losing health or getting a manual join action")
	_check(_game._npc_help_panel.is_visible_in_tree() and battle.help_request_seen,
		"A visible ally within a real route calls the nearby player exactly once")
	_game._npc_help_no.pressed.emit()
	_game._wait_button.pressed.emit()
	_check(not _game._npc_help_panel.visible and battle.elapsed_turns == 2,
		"Declining doesn't move the player, stop the battle or cause a second prompt")
	_game._move(Vector2i.RIGHT)
	_game._move(Vector2i.RIGHT)
	_check(_turns.phase == TurnSystem.Phase.PLAYER and _game._npc_join_button.is_visible_in_tree()
		and not _game._professor_button.visible and battle.elapsed_turns == 4,
		"At the melee edge the real HUD offers participation, not talking to a fighting mentor")
	if not battle.is_active():
		return
	var before_join := enemy.hp
	var mentor_hp: int = battle.allies[0].hp
	_check(before_join < enemy.max_hp and mentor_hp < battle.allies[0].max_hp,
		"Both parties already have wounds before the late player joins")
	if "--capture-npc-battle" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/KRPG-NPC-Стычка.png")
	_game._npc_join_button.pressed.emit()
	var duel := _turns.skeleton_duel
	_check(duel != null and not _game._npc_side_menu.visible and _game._professor_arena.visible,
		"Only one eligible side: actual join button enters without a picker")
	if duel != null:
		_check(duel.hp_at(0) == before_join and duel.friendly_actors[0].hp == mentor_hp,
			"The battle arena inherits the exact damaged HP of both existing participants")


func _test_npc_help_rush() -> void:
	_game._professor_arena.hide()
	_fixture([Vector2i(9, 8)], Vector2i(5, 8), Vector2i(8, 8))
	_game._wait_button.pressed.emit()
	var battle := _world.map.npc_battle
	_check(battle != null and _game._npc_help_panel.is_visible_in_tree(),
		"An allied participant offers help before the player is adjacent")
	if battle == null:
		return
	var before_cell := _world.player.cell
	var before_turn := _turns.turn_count
	var before_exchange := battle.elapsed_turns
	var offer := _turns.npc_help_offer()
	if offer.is_empty():
		return
	var route: Array[Vector2i] = offer["path"]
	_check(not route.is_empty() and route[-1].distance_squared_to(_world.map.mentor_cell) <= 2,
		"The help offer includes a legal rush route to a free flank")
	var foe_hp := battle.opponents[0].hp
	_game._npc_help_yes.pressed.emit()
	_check(_world.player.cell == before_cell and _turns.turn_count == before_turn and _game._npc_help_rushing,
		"The rush animation does not spend field moves before joining")
	_check(await _until(func() -> bool: return _turns.skeleton_duel != null), "The help button reaches the real arena")
	_check(_world.player.cell == route[-1] and _turns.turn_count == before_turn + 1
		and battle.elapsed_turns == before_exchange and _turns.skeleton_duel.hp_at(0) == foe_hp,
		"Joining spends only the entry turn and preserves the exact ongoing battle state")

	_game._professor_arena.hide()
	_fixture([Vector2i(9, 8)], Vector2i(5, 8), Vector2i(8, 8))
	for y in range(3, 14):
		_world.map.block(Vector2i(7, y))
	_world.reveal_from_player()
	_game._wait_button.pressed.emit()
	_check(_world.map.npc_battle != null and not _game._npc_help_panel.is_visible_in_tree()
		and _turns.npc_help_offer().is_empty(), "A wall blocks the call and prevents the rush")


func _test_elite_flee_clock() -> void:
	_game._professor_arena.hide()
	_fixture([])
	var start := _world.player.cell
	var elite := EnemyState.new(_game.ELITE, start + Vector2i.RIGHT, 1, true, _game.BALANCE)
	_world.enemies.append(elite)
	_turns.wait_turn(200)
	var encounter := _turns.field_encounter
	if encounter == null or not _turns.begin_field_flee(201):
		_check(false, "Solitary elite starts an escapable normal ambush")
		return
	var before_cell := elite.cell
	var before_credit := elite.field_step_remainder
	var before_turn := _turns.turn_count
	var result := _turns.resolve_field_flee(str(encounter.trial.problem.answer), 202)
	_check(result == 1 and _world.player.cell != start and _turns.phase == TurnSystem.Phase.PLAYER,
		"Correct retreat from an elite succeeds")
	_check(elite.cell == before_cell and elite.field_step_remainder == before_credit and _turns.turn_count == before_turn,
		"A successful retreat doesn't give a solitary elite a free move or speed credit")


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
	if not _demo:
		await _test_friendly_admission()
		await _test_npc_battle_join()
		await _test_npc_help_rush()
		_test_elite_flee_clock()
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
