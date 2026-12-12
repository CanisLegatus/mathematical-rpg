extends SceneTree

class ScriptedDuel extends ProfessorDuel:
	var turns: Array[ProfessorDuel.EnemyAction] = []
	var defenses: Array[ProfessorDuel.Action] = []
	var auto_dodge := false
	func _enemy_action() -> ProfessorDuel.EnemyAction:
		return turns.pop_front() if not turns.is_empty() else EnemyAction.REST
	func _enemy_spell_defense() -> ProfessorDuel.Action:
		return defenses.pop_front() if not defenses.is_empty() else Action.ACCEPT
	func _enemy_defense_success(_action: ProfessorDuel.Action) -> bool:
		return true
	func _physical_evaded(_target_is_player: bool) -> bool:
		return auto_dodge


var _out := ""
var _errors := 0
var _game: Node
var _arena: ProfessorArena
var _world: WorldState


func _initialize() -> void:
	_run.call_deferred()


func _mode() -> String:
	return "integration"


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(888, 444) if args.has("landscape") else Vector2i(444, 888)
	_game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	_game._save_path = "user://professor-rally-%s-%d.save" % [_mode(), Time.get_ticks_usec()]
	root.add_child(_game)
	await process_frame
	_game._seed_input.text = "42"
	_game._start()
	_world = _game._turns.world
	var cell := _world.map.mentor_cell
	_check(cell != WorldState.NO_EXIT and _world.visible_cells().has(cell), "Zhulben spawned in sight")
	_check(_world.enemy_at(cell) == null and _world.traversal_occupancy().has(cell), "The mentor has a solid neutral tile")
	if cell == WorldState.NO_EXIT:
		quit(1)
		return
	_game._route_to(cell)
	await _until(func() -> bool: return _game._resident_menu.visible and not _game._route_active)
	_check(_world.near_mentor() and _game._resident_menu.visible, "One tap routes next to the mentor and opens his menu")
	await _save_frame("01-vstrecha.png")
	var before_cell := _world.player.cell
	var before_hp := _world.player.hp
	var before_turn: int = _game._turns.turn_count
	_game._resident_action(&"talk")
	_check(_game._professor_dialogue.visible and not _game._game.visible and not _game._dungeon_view._input_enabled,
		"Talk opens the actual dialogue and suspends the dungeon")
	_game._professor_dialogue._choices.get_child(1).pressed.emit()
	_check(_game._professor_dialogue._line.text.contains("заклинания"), "Dialogue choices change the answer")
	_game._professor_dialogue._choices.get_child(2).pressed.emit()
	_arena = _game._professor_arena
	_check(_arena.visible and _arena._duel != null and not _game._professor_dialogue.visible, "Sparring is reachable through dialogue")
	if _arena._duel == null:
		quit(1)
		return
	match _mode():
		"feedback": await _feedback()
		"focus": await _rally()
		_:
			await _physical()
			await _untimed_choice()
			await _rally()
	_arena._exit.pressed.emit()
	_check(not _arena.visible and _game._game.visible and _game._dungeon_view._input_enabled, "Leaving restores field controls")
	_check(_world.player.hp == before_hp and _world.player.cell == before_cell and _game._turns.turn_count == before_turn,
		"Training changes no health, position or turns in the real expedition")
	_check(_world.save_expedition(before_turn, _game._save_path) == OK, "Save after the sparring")
	var saved := WorldState.load_expedition(_game.BALANCE, _game.DUNGEON, _game.SKELETON, _game.ELITE, _game._save_path)
	_check(not saved.is_empty() and saved["world"].map.mentor_cell == cell, "Unique NPC tile survives saving and loading")
	WorldState.clear_saved_expedition(_game._save_path)
	_game.queue_free()
	await process_frame
	if _errors == 0:
		print("PROFESSOR_%s_OK" % ("PLAYER_FOCUS" if _mode() == "focus" else _mode().to_upper()))
	quit(int(_errors > 0))


func _fresh() -> ScriptedDuel:
	var duel := ScriptedDuel.new(_world.player, 42)
	_arena.present(duel)
	return duel


func _done() -> bool:
	return await _until(func() -> bool: return not _arena._playing)


func _press(action: int) -> void:
	(_arena._buttons[action] as Button).pressed.emit()


func _solve(duel: ScriptedDuel) -> void:
	for digit: String in str(duel._answer_value):
		for child: Button in _arena._keypad_grid.get_children():
			if child.text == ("−" if digit == "-" else digit):
				child.pressed.emit()
				break
	_check(_arena._answer.text == str(duel._answer_value), "Phone keypad enters the integer with no OS keyboard")
	_arena._send.pressed.emit()


func _physical() -> void:
	var duel := _fresh()
	duel.turns.assign([ProfessorDuel.EnemyAction.BOOK, ProfessorDuel.EnemyAction.PREPARE, ProfessorDuel.EnemyAction.HEAVY])
	await process_frame
	var hp := duel.player_hp
	_press(ProfessorDuel.Action.BLOCK)
	_check(await _done(), "The blocked book exchange finishes")
	_check(duel.player_hp == hp and _arena._shown_events[-1]["outcome"] == "block"
		and _arena._shown_events[-1]["damage"] == 0, "One paid block fully stops an ordinary strike")
	_press(ProfessorDuel.Action.STRIKE)
	_check(await _done(), "A preparation turn finishes")
	_check(duel.professor_charged and _arena._shown_events[-1]["kind"] == "charge" and duel.player_hp == hp,
		"Charging actually spends Zhulben's turn, with no simultaneous hit")
	_press(ProfessorDuel.Action.BLOCK)
	_check(await _done(), "The charged book exchange finishes")
	_check(duel.player_hp < hp and _arena._shown_events[-1]["charged"] and _arena._shown_events[-1]["outcome"] == "block",
		"A real heavy physical attack leaks reduced damage through block")
	await _save_frame("02-physical.png")


func _untimed_choice() -> void:
	var duel := _fresh()
	duel.turns.assign([ProfessorDuel.EnemyAction.BOOK])
	await process_frame
	var hp := duel.player_hp
	_check(not _arena._clock_row.visible and not _arena._clock_split.visible and _arena._deadline_ms < 0
		and _arena._buttons.size() == 3, "Ready turn shows three actions and no clock")
	await create_timer(7.25).timeout
	_check(not _arena._playing and duel.round_number == 1 and duel.player_hp == hp
		and _arena._deadline_ms < 0, "Waiting does not submit an action")
	# A deliberate strike, rather than a removed timeout, lets the professor answer unguarded.
	_press(ProfessorDuel.Action.STRIKE)
	_check(await _until(func() -> bool: return _arena._playing), "An explicit choice presents the exchange")
	_check(await _until(func() -> bool: return _arena._accents._contacts.any(
		func(hit: ProfessorCombatImpact.Contact) -> bool: return hit.kind == &"blood")),
		"An unblocked book strike emits visible blood at contact")
	for hit: ProfessorCombatImpact.Contact in _arena._accents._contacts:
		if hit.kind != &"blood":
			continue
		_check(hit.motes.size() == 4, "A normal attack still emits only four droplets")
		for mote: ProfessorCombatImpact.Mote in hit.motes:
			# Compare to the blow axis, not screen Y; the outer random fan reaches 0.684 rad.
			_check(mote.motion.dot(hit.forward) > absf(mote.motion.dot(hit.forward.orthogonal())) * 1.15
				and mote.drift < 35.0,
				"Impact sends droplets along the blow rather than dropping straight down")
	_check(await _done(), "The enemy turn plays before reopening the menu")
	_check(duel.player_hp < hp and not duel.player_guarding and duel.round_number == 2
		and _arena._shown_events[0]["kind"] == "strike" and _arena._deadline_ms < 0,
		"After resolving, choice stays untimed")
	await _save_frame("08-next-turn.png")


func _rally() -> void:
	var duel := _fresh()
	var opening_calc := duel.player_calc
	duel.defenses.assign([ProfessorDuel.Action.REFLECT, ProfessorDuel.Action.REFLECT])
	duel.turns.assign([ProfessorDuel.EnemyAction.REST])
	await process_frame
	_press(ProfessorDuel.Action.CAST)
	await create_timer(0.39).timeout
	_check(_arena._projectile._charging and _arena._scene.scale.x >= 1.25, "Hero closes up and gathers a charge while math is live")
	await _save_frame("03-player-cast.png")
	_solve(duel)
	_check(await _done(), "First redirected flight reaches the reaction window")
	_check(duel.phase == ProfessorDuel.Phase.REACTION and duel.rally_hops == 1
		and _arena._projectile._active and _arena._deadline_ms > Time.get_ticks_msec(),
		"Enemy reflection returns the same spell and opens a real-time reaction")
	var hp := duel.player_hp
	await _save_frame("04-return.png")
	_check(duel.question_prompt.ends_with(" = ?") and _arena._answer.editable and _arena._clock_split.visible
		and _arena._status.text == "ОТРАЖЕНИЕ" and not _arena._buttons.has(ProfessorDuel.Action.REFLECT),
		"The same single question opens without a defense-choice button; midpoint is marked")
	_solve(duel)
	_check(await _done(), "The second outward and third return flights finish")
	_check(duel.phase == ProfessorDuel.Phase.REACTION and duel.rally_hops == 3 and duel.player_hp == hp,
		"Both fighters can return the exact same spell more than once without premature damage")
	_check(_arena._shown_events.filter(func(e: Dictionary) -> bool: return e.get("outcome") == "reflect").size() == 3,
		"Presentation observed all three mirror contacts")
	await _save_frame("05-rally.png")
	# Shift only the real-time deadline to exercise the other half without slowing CI.
	_arena._deadline_ms = Time.get_ticks_msec() + floori(duel.question_duration_ms * 0.4)
	await process_frame
	_check(await _until(func() -> bool: return _arena._status.text == "ПОГЛОЩЕНИЕ"), "The midpoint visibly changes the response")
	_solve(duel)
	_check(await _until(func() -> bool: return _arena._status.text == "ПОГЛОЩЕНО"), "A second-half answer absorbs the spell")
	await create_timer(0.10).timeout
	var absorb_displacement := absf(_arena._hero.position.x - _arena._hero_home.x)
	_check(_arena._focus_strength > 0.88 and absorb_displacement > 5.0 and absorb_displacement < 22.0
		and not _arena._vision.visible, "Absorption holds the closeup and slides the body without damage vision")
	await _save_frame("06-dispel.png")
	_check(await _done(), "The final enemy rest and return to player turn finish")
	_check(duel.phase == ProfessorDuel.Phase.CHOOSE and duel.round_number == 2 and duel.player_hp == hp and duel.player_calc == opening_calc - 1,
		"Reflection is free; absorption restores a share of the initial cast")


func _feedback() -> void:
	var duel := _fresh()
	duel._professor_spell_damage = 24
	duel.turns.assign([ProfessorDuel.EnemyAction.CAST])
	await process_frame
	var hp := duel.player_hp
	_press(ProfessorDuel.Action.BLOCK)
	_check(await _done(), "Late defence enters the incoming reaction")
	_check(duel.phase == ProfessorDuel.Phase.REACTION and duel.player_guarding, "Doing a block does not remove a magic reaction")
	_arena._deadline_ms = Time.get_ticks_msec() + 210
	_check(await _until(func() -> bool: return _arena._vision.visible), "A timed-out solve hits and causes vision blur")
	_check(duel.player_hp < hp and _arena._kick_power > 0.80 and duel.last_message.contains("Время"), "Timeout damages through a physical block")
	_check(await _until(func() -> bool:
		var offset := _arena._hero_home - _arena._hero.position
		# The portrait staging puts the Traveler almost against a wall.
		# The hit reads in the lifted silhouette even if horizontal room is limited.
		return offset.length() > 24.0 and offset.x > 2.0 and offset.y > 10.0 \
			and is_zero_approx(_arena._hero.rotation) and _arena._hero._impact_pose == 0),
		"A spell throws the Traveler into the wall lane with a redrawn airborne pose and no spin")
	await _save_frame("07-vision.png")
	_check(await _done(), "Timed-out exchange concludes")
	_check(await _until(func() -> bool: return not _arena._vision.visible), "Sight returns without changing Engine.time_scale")


func _until(condition: Callable) -> bool:
	for i in range(240):
		if condition.call():
			return true
		await create_timer(0.025).timeout
	return false


func _save_frame(filename: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	if rendered != null:
		rendered.save_png(_out.path_join(filename))
