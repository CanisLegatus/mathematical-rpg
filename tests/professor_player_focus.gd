extends SceneTree

var _errors := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_errors += 1
		push_error(label)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_folder = args[0]
		DirAccess.make_dir_recursive_absolute(_folder)
	root.size = Vector2i(888, 444) if args.has("landscape") else Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://professor-player-focus-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	game._route_to(world.map.mentor_cell)
	await _until(func() -> bool: return world.near_mentor() and not game._route_active)
	if not game._professor_button.is_visible_in_tree():
		quit(1)
		return
	game._professor_button.pressed.emit()
	game._professor_dialogue._choices.get_child(2).pressed.emit()
	var arena: ProfessorArena = game._professor_arena
	var duel := arena._duel
	if duel == null:
		quit(1)
		return
	arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
	await create_timer(0.35).timeout
	_check(arena._beat == ProfessorArena.Beat.CHARGE and arena._projectile._charging,
		"The player's charge animates in hand during their live question")
	_check(arena._scene.scale.x >= 1.34 and arena._focus_point.is_equal_approx(arena._hero_contact()),
		"The camera frames the hero while the deadline advances")
	_check(arena._deadline_ms > Time.get_ticks_msec() and arena._clock_bar.value < 1.0, "Charging leaves the answer clock running")
	await _capture("01-cast-charge.png")
	var before := duel.professor_hp
	arena._send_answer(str(duel._answer_value))
	await _until(func() -> bool: return arena._beat == ProfessorArena.Beat.TRAVEL and arena._beat_progress > 0.26)
	_check(arena._projectile._active and not arena._projectile._charging and arena._focus_point.x > arena._hero_contact().x,
		"The visible, traveling bolt carries the camera across the arena")
	await _capture("02-cast-flight.png")
	await _until(func() -> bool: return arena._beat == ProfessorArena.Beat.HIT)
	await create_timer(0.12).timeout
	_check(duel.professor_hp < before and arena._focus_point.is_equal_approx(arena._professor_contact())
		and arena._focus_strength >= 0.68, "Strong damage focuses the target at the damage label")
	await _capture("03-cast-hit.png")
	await _until(func() -> bool: return not arena._playing)
	var tries := RandomNumberGenerator.new()
	for seed in range(512):
		tries.seed = seed
		if tries.randf() < ProfessorDuel.MAGIC_DODGE_CHANCE:
			duel._rng.seed = seed
			break
	var hp := duel.player_hp
	arena._buttons[ProfessorDuel.Action.DODGE].pressed.emit()
	await _until(func() -> bool: return arena._beat == ProfessorArena.Beat.EVADE)
	await create_timer(0.11).timeout
	_check(arena._beat == ProfessorArena.Beat.EVADE and duel.player_hp == hp,
		"Rare dodge highlights the projectile slipping past without dealing damage")
	_check(arena._hero.position.y > arena._hero_home.y and not arena._vision.visible,
		"Rare dodge uses a visible sidestep without damage blur")
	await _capture("04-rare-evade.png")
	await _until(func() -> bool: return not arena._playing and arena._beat == ProfessorArena.Beat.NONE)
	arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
	await create_timer(0.28).timeout
	before = duel.professor_hp
	arena._send_answer(str(duel._answer_value + 1))
	await _until(func() -> bool: return arena._beat == ProfessorArena.Beat.FIZZLE)
	_check(not arena._projectile._active and duel.professor_hp == before,
		"Wrong cast fizzles in the hero's hand without firing a damaging shot")
	await _capture("05-fizzle.png")
	await _until(func() -> bool: return not arena._playing)
	arena._exit.pressed.emit()
	_check(not arena.visible and arena._beat == ProfessorArena.Beat.NONE and not arena._projectile._active,
		"Exiting leaves no stale charge, projectile or closeup")
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("PROFESSOR_PLAYER_FOCUS_OK")
	quit(int(_errors > 0))


func _until(condition: Callable) -> void:
	for i in range(160):
		if condition.call():
			return
		await create_timer(0.025).timeout


func _capture(name: String) -> void:
	if _folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null:
		image.save_png(_folder.path_join(name))
