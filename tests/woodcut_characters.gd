extends SceneTree

var _ok := true
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_ok = false
		push_error(message)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://woodcut-character-test-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var view: DungeonView = game._dungeon_view
	var world: WorldState = game._turns.world
	_check(view._hero.texture.resource_path.contains("/woodcut/hero/"), "The live expedition uses the chosen ash-cloak sprite")
	_check(view._hero_frames.size() == 4 and view._hero_frames[0] != view._hero_frames[1]
		and view._hero_frames[1] != view._hero_frames[2], "Frontal field gait is made of four actual textures")
	var mentor := view._residents.get_node_or_null("ProfessorZhulben") as Sprite2D
	_check(mentor != null and mentor.texture.resource_path.contains("/woodcut/professor/"),
		"The NPC on the real map uses frontal woodcut artwork")
	_check(not view._shield_frames.is_empty() and view._shield_frames[0].resource_path.contains("/woodcut/skeleton/"),
		"The classic map has the selected shield sprite")
	game._route_to(world.map.mentor_cell)
	for step in range(90):
		if game._resident_menu.visible and not game._route_active:
			break
		await create_timer(0.03).timeout
	game._resident_action(&"talk")
	var portrait := game._professor_dialogue.get_child(0) as TextureRect
	_check(game._professor_dialogue.visible and portrait.texture.resource_path.contains("/woodcut/professor/"),
		"Existing dialogue opens the engraved portrait")
	game._professor_dialogue._choices.get_child(2).pressed.emit()
	var arena: ProfessorArena = game._professor_arena
	_check(arena.visible and arena._hero is WoodcutHeroAnimator and arena._hero.texture != null,
		"The actual arena uses the animated selected hero")
	var texture_before := arena._hero.texture
	arena._hero.play_pose(&"strike", 0.46)
	await create_timer(0.18).timeout
	_check(arena._hero.texture != texture_before, "The palm strike shows a different painted frame")
	arena._exit.pressed.emit()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _ok:
		print("WOODCUT_CHARACTERS_OK: %d checks" % _checks)
	quit(0 if _ok else 1)
