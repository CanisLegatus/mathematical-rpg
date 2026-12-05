extends SceneTree

const BALANCE: GameBalance = preload("res://data/balance.tres")

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	var duel := ProfessorDuel.new(PlayerState.new(BALANCE), 42)
	arena.present(duel)
	arena._deadline_ms = -1
	await process_frame
	await process_frame
	var sound: AudioStream = ProfessorCombatImpact.SOUNDS[&"launch"]
	_check(sound.get_length() > 0.1 and sound.get_length() < 0.30, "Release sound stays short and separate from collision.")
	for actor: String in ["player", "professor"]:
		arena._reset_visuals()
		arena._play_spell({"actor": actor, "outcome": "pending", "hops": 0, "spell_id": 7})
		var contact: ProfessorCombatImpact.Contact
		for i in range(120):
			if not arena._accents._contacts.is_empty() and arena._accents._contacts[0].kind == &"launch":
				contact = arena._accents._contacts[0]
				break
			await create_timer(0.01).timeout
		_check(contact != null, "Launch contact is emitted by " + actor)
		if contact != null:
			_check(arena._projectile._active and contact.point.distance_to(arena._projectile._source) < 0.1,
				"Projectile is born at the same origin and moment as the burst.")
			_check(contact.forward.x > 0.1 if actor == "player" else contact.forward.x < -0.1,
				"Release particles are emitted in the correct direction.")
			_check(arena._hero.frame_index == 11 if actor == "player" else arena._professor._frame == 4,
				"Painted extension is drawn on the launch frame.")
		await create_timer(0.38).timeout
		_check(arena._incoming.get("spell_id") == 7, "Release adds no extra reaction delay.")
		arena._play_spell({"actor": actor, "outcome": "reflect", "hops": 0, "spell_id": 7})
		await create_timer(0.23).timeout
		_check(arena._accents._contacts.all(func(c: ProfessorCombatImpact.Contact) -> bool: return c.kind != &"launch"),
			"An already flying projectile reflecting does not fire the original launch audio again.")
	arena._accents.clear()
	await create_timer(0.20).timeout
	arena.queue_free()
	await process_frame
	if _errors == 0:
		print("FORCE_RELEASE_OK")
	quit(int(_errors > 0))
