extends SceneTree

const SCENE = preload("res://game/ui/main.tscn")
const SETTINGS = preload("res://data/dungeon.tres")
const BALANCE = preload("res://data/balance.tres")
const SKELETON = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")
const SAVE := "user://test_resident_actions_08b1.save"

var _checks := 0
var _errors := 0


func _initialize() -> void:
	call_deferred("_exercise")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(label)


func _fixture(world: WorldState, width := 1) -> Vector2i:
	var sector := DungeonMap.new(Vector2i(16, 16))
	sector.biome = RoomCatalog.Biome.STARTER
	sector.start = Vector2i(6, 8)
	sector.exit = WorldState.NO_EXIT
	for y in range(8, 8 + width):
		for x in range(3, 13):
			sector.carve(Vector2i(x, y))
	world.map = sector
	world.enemies.clear()
	world.player.cell = sector.start
	sector.mentor_cell = Vector2i(7, 8)
	world._residents[WorldAtlas.ORIGIN] = {"map": sector, "enemies": world.enemies}
	world.reveal_from_player()
	return sector.mentor_cell


func _exercise() -> void:
	WorldState.clear_saved_expedition(SAVE)
	var game = SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game._save_path = SAVE
	game._seed_input.text = "42"
	game._start()
	var turns: TurnSystem = game._turns
	var world := turns.world
	var old_professor := _fixture(world)
	var old_hero := world.player.cell
	game._refresh()
	await process_frame

	game._dungeon_view.tile_tapped.emit(old_professor)
	var menu: ResidentActionMenu = game._resident_menu
	_check(menu.visible and menu._talk.visible and menu._swap.visible and menu._attack.visible,
		"Tapping an adjacent ally opens the three real context buttons")
	if not OS.get_environment("KRPG_CAPTURE_MENU").is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		_check(frame.save_png(OS.get_environment("KRPG_CAPTURE_MENU")) == OK, "Map context screenshot renders in Godot")
	menu._talk.pressed.emit()
	_check(not menu.visible and game._professor_dialogue.visible, "Talk opens the authored dialogue")
	game._professor_dialogue.dismiss()

	game._dungeon_view.tile_tapped.emit(old_professor)
	var before := turns.turn_count
	menu._swap.pressed.emit()
	_check(turns.turn_count == before + 1 and world.player.cell == old_professor and world.map.mentor_cell == old_hero,
		"One turn atomically swaps positions in a one-cell corridor")
	_check(not menu.visible and world.traversal_occupancy().has(old_hero) 		and not world.traversal_occupancy().has(old_professor),
		"Routing tracks the resident only at the swapped destination")
	_check(not turns.swap_resident(old_professor, 1), "A stale menu cell cannot swap anyone")
	world.map.portals[world.player.cell] = Vector3i(0, 0, 1)
	_check(not turns.swap_resident(old_hero, 2) and world.map.mentor_cell == old_hero,
		"Swap cannot force the resident into a sector portal")
	world.map.portals.clear()

	# Deselecting the confirmation does not alter disposition or consume a turn.
	game._dungeon_view.tile_tapped.emit(old_hero)
	menu._attack.pressed.emit()
	_check(menu._confirm.visible and not world.map.mentor_hostile and turns.turn_count == before + 1,
		"Attack requires a second, explicit choice before anyone turns hostile")
	menu._back.pressed.emit()
	_check(menu._talk.visible and not world.map.mentor_hostile, "Cancel returns to harmless options")

	world.player.wound_hp = 5
	world.player.hp -= 7
	world.player.inventory.add("medkit")
	world.player.stamina_spent = 3
	world.map.mentor_battle_hp = 3
	world.map.mentor_battle_stamina = 4
	menu._attack.pressed.emit()
	menu._confirm.pressed.emit()
	var duel := turns.resident_duel
	_check(duel != null and game._professor_arena.visible and world.map.mentor_hostile,
		"Confirmed attack opens real combat and marks the resident hostile")
	if duel != null:
		_check(duel.player_hp == world.player.hp and duel.player_stamina == world.player.field_stamina() 			and duel.professor_hp == 3 and duel.professor_stamina == 4,
			"The hostile duel starts with actual expedition reserves, not practice reserves")
		_check(not game._professor_arena._exit.visible, "Lethal combat has no practice exit")
		_check(duel.wound_hp == 5 and game._professor_arena._combat_backpack.visible
			and duel.can_open_combat_inventory(), "A real resident duel uses the injured expedition state and allows its medkit")
		game._professor_arena._leave()
		_check(game._professor_arena.visible and turns.phase == TurnSystem.Phase.COMBAT,
			"Back cannot bail out of a live encounter")
		var reload := WorldState.load_expedition(BALANCE, SETTINGS, SKELETON, ELITE, SAVE)
		_check(not reload.is_empty() and reload["world"].map.mentor_hostile,
			"Confirmed hostility persists even if reloading before the duel result")

		duel.player_hp -= 2
		duel.professor_hp = 0
		duel._check_finished([])
		game._professor_arena._leave()
		_check(turns.phase == TurnSystem.Phase.PLAYER and world.player.hp == duel.player_hp 			and world.map.mentor_cell == WorldState.NO_EXIT,
			"Victory commits wounds and removes the defeated resident from the map")

	old_professor = _fixture(world)
	turns = TurnSystem.new(world, MATH, true, true)
	world.map.mentor_hostile = true
	world.player.cell = Vector2i(4, 8)
	world.reveal_from_player()
	var distance_before := world.player.cell.distance_squared_to(old_professor)
	var now := 200
	while turns.phase == TurnSystem.Phase.PLAYER and now < 220:
		turns.wait_turn(now)
		if now == 200:
			_check(world.player.cell.distance_squared_to(world.map.mentor_cell) < distance_before,
				"The betrayed resident actively pursues the visible hero")
		now += 1
	_check(turns.resident_duel != null and turns.phase == TurnSystem.Phase.COMBAT,
		"Hostile field contact starts a real fight without a second player attack")
	if turns.resident_duel != null:
		_check(not turns.resident_duel.last_exchange.is_empty(), "An ambushing resident gets the opening action")
		turns.resident_duel.player_hp = 0
		turns.resident_duel._check_finished([])
		_check(turns.finish_resident_duel(220) and turns.phase == TurnSystem.Phase.FINISHED,
			"Defeat is the end of the expedition, not a harmless sparring result")

	game.queue_free()
	await process_frame
	WorldState.clear_saved_expedition(SAVE)
	print("RESIDENT_ACTIONS: %d checks, %d failures" % [_checks, _errors])
	quit(int(_errors > 0))
