extends SceneTree

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://professor-feedback-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	game._route_to(world.map.mentor_cell)
	await _until(func() -> bool: return world.near_mentor() and not game._route_active)
	game._professor_button.pressed.emit()
	game._professor_dialogue._choices.get_child(2).pressed.emit()
	var arena: ProfessorArena = game._professor_arena
	_check(arena.visible, "In-game dialogue can open the sparring HUD.")
	await create_timer(0.35).timeout
	var duel := arena._duel
	_check(arena._professor.book_advance > 20.0, "Fighters have room for a book lunge on a phone-sized screen.")
	_check(arena._professor.position.x + arena._professor.pose_origin().x - arena._hero_contact().x > arena._stage.size.x * 0.50,
		"Most of the arena is available between fighters before either attack.")
	_check(arena._left["stamina"]["bar"].value == duel.player_stamina_max and arena._left["calc"]["bar"].value == duel.player_calc_max,
		"Both player resources appear as independent, full meters.")
	var measured: Array[float] = []
	arena._professor.impact.connect(func(_state: StringName) -> void: measured.append(arena._professor.book_displacement()))
	arena._buttons[ProfessorDuel.Action.BLOCK].pressed.emit()
	await _until(func() -> bool: return not measured.is_empty())
	if measured.is_empty():
		quit(1)
		return
	_check(is_equal_approx(measured[0], arena._professor.book_advance), "The book is in reach at the contact frame.")
	_check(arena._right["stamina"]["bar"].value == duel.professor_stamina, "Book stamina is spent when the strike lands.")
	_check(arena._feedback.get_child_count() == 1, "Blocking creates a floating combat label.")
	var indicator := arena._feedback.get_child(0) as Label
	var start_y := indicator.position.y
	_check(indicator.text.begins_with("Блок · −"), "A block still shows the damage that gets through.")
	await create_timer(0.60).timeout
	_check(is_instance_valid(indicator) and indicator.position.y < start_y and indicator.modulate.a > 0.5,
		"Feedback is still readable after 0.6 seconds and rises rather than blinking out.")
	_check(is_zero_approx(arena._professor.book_displacement()), "The professor returns to his stance after the book strike.")
	arena._buttons[ProfessorDuel.Action.COUNTER].pressed.emit()
	await _until(func() -> bool: return arena._deadline_ms >= 0)
	arena._send_answer(str(duel._answer_value))
	await _until(func() -> bool: return measured.size() == 2)
	_check(measured.size() == 2 and is_zero_approx(measured[1]), "The force spell arrives without a melee lunge.")
	_check(arena._feedback.get_child_count() == 2, "A new label does not overwrite the previous label.")
	_check(arena._right["calc"]["bar"].value == duel.professor_calc, "The spell subtracts from the math meter independently.")
	await create_timer(ProfessorArena.FEEDBACK_LIFETIME + 0.12).timeout
	_check(arena._feedback.get_child_count() == 0, "Combat labels are removed after the fade completes.")
	arena._exit.pressed.emit()
	_check(not arena.visible and game._game.visible, "Exit returns to the expedition.")
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("PROFESSOR_FEEDBACK_OK")
	quit(int(_errors > 0))


func _until(condition: Callable) -> void:
	var elapsed := 0.0
	while not condition.call() and elapsed < 4.0:
		await create_timer(0.025).timeout
		elapsed += 0.025
