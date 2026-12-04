extends SceneTree

var _out := ""
var _errors := 0
var _strikes: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://professor-integration-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	var cell := world.map.mentor_cell
	_check(cell != WorldState.NO_EXIT and world.visible_cells().has(cell), "Zhulben spawned in sight of a new expedition")
	_check(world.enemy_at(cell) == null and world.traversal_occupancy().has(cell), "The mentor has a solid, unoccupied tile, not a hostile encounter")
	if cell == WorldState.NO_EXIT:
		quit(1)
		return
	game._route_to(cell)
	await _until(func() -> bool: return world.near_mentor() and not game._route_active)
	_check(world.near_mentor() and game._professor_button.is_visible_in_tree(), "A tap routes next to the mentor and shows Talk")
	await _save_frame("01-vstrecha.png")
	var before_cell := world.player.cell
	var before_hp := world.player.hp
	var before_turn: int = game._turns.turn_count
	game._professor_button.pressed.emit()
	_check(game._professor_dialogue.visible and not game._game.visible and not game._dungeon_view._input_enabled,
		"Talk opens the actual dialogue and suspends the dungeon")
	_check(game._professor_dialogue._choices.get_child_count() == 4, "Dialogue branches are present")
	game._professor_dialogue._choices.get_child(1).pressed.emit()
	_check(game._professor_dialogue._line.text.contains("заклинания"), "A dialogue choice changes the professor's answer")
	await _save_frame("02-dialog.png")
	game._professor_dialogue._choices.get_child(2).pressed.emit()
	var arena: ProfessorArena = game._professor_arena
	_check(arena.visible and not game._professor_dialogue.visible and arena._duel != null, "Sparring is reachable through dialogue")
	if arena._duel == null:
		quit(1)
		return
	arena._professor.impact.connect(func(state: StringName) -> void:
		_strikes.append(state)
		_save_frame("impact-%s.png" % state))
	await create_timer(0.43).timeout
	await _save_frame("03-sparring.png")
	var duel := arena._duel
	arena._buttons[ProfessorDuel.Action.BLOCK].pressed.emit()
	await _until(func() -> bool: return not arena._playing)
	_check(duel.round_number == 2 and duel.intent == ProfessorDuel.Intent.FORCE and &"book" in _strikes,
		"The real Block button spends a round without maths and plays the book attack")
	await create_timer(0.55).timeout
	await _save_frame("04-zaklinanie.png")
	arena._buttons[ProfessorDuel.Action.COUNTER].pressed.emit()
	_check(duel.phase == ProfessorDuel.Phase.QUESTION and arena._question_box.is_visible_in_tree(),
		"Mathematical defence opens a separate question, no timer")
	await _save_frame("05-kontrpriem.png")
	var hp_before_counter := duel.player_hp
	arena._send_answer(str(duel._answer_value))
	await _until(func() -> bool: return not arena._playing)
	_check(&"cast" in _strikes and duel.player_hp == hp_before_counter, "A right answer counters the animated mathematical attack")
	arena._exit.pressed.emit()
	_check(not arena.visible and game._game.visible and game._dungeon_view._input_enabled,
		"Leaving sparring restores field controls")
	_check(world.player.hp == before_hp and world.player.cell == before_cell and game._turns.turn_count == before_turn,
		"Training changes no health, position or turns in the real expedition")
	_check(world.save_expedition(before_turn, game._save_path) == OK, "Save after the sparring")
	var saved := WorldState.load_expedition(game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE, game._save_path)
	_check(not saved.is_empty() and saved["world"].map.mentor_cell == cell, "Unique NPC tile survives saving and loading")
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("PROFESSOR_INTEGRATION_OK")
	quit(int(_errors > 0))


func _until(condition: Callable) -> void:
	var elapsed := 0.0
	while not condition.call() and elapsed < 4.0:
		await create_timer(0.04).timeout
		elapsed += 0.04


func _save_frame(filename: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	if rendered != null:
		rendered.save_png(_out.path_join(filename))
