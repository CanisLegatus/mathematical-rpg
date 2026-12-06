extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const SKELETON = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")
const GAME = preload("res://game/ui/main.tscn")
const HERO := Vector2i(5, 5)
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(why)


func _fixture() -> WorldState:
	var world := WorldState.new(42, RULES, SETTINGS, SKELETON, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(15, 15))
	world.map.biome = RoomCatalog.Biome.STARTER
	world.map.start = HERO
	world.map.exit = WorldState.NO_EXIT
	for y in range(1, 14):
		for x in range(1, 14):
			world.map.carve(Vector2i(x, y))
	world.player.cell = HERO
	world.reveal_from_player()
	return world


func _run() -> void:
	_test_rest()
	_test_danger()
	_test_damage()
	_test_save()
	await _test_entrypoints()
	if _failures == 0:
		print("REST_WOUNDS_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _test_rest() -> void:
	var world := _fixture()
	var turns := TurnSystem.new(world, MATH, true, true)
	var player := world.player
	player.hp = 50
	player.max_hp = 100
	player.wound_hp = 30
	player.stamina_spent = 5
	var remote := HERO + Vector2i(5, 0)
	_check(world.visible_cells().has(remote), "Normal sight reaches five cells")
	_check(turns.begin_rest() == TurnSystem.Rest.CONTINUES and turns.turn_count == 0, "Sit without spending a turn")
	_check(world.visible_cells().has(HERO + Vector2i(2, 0))
		and not world.visible_cells().has(HERO + Vector2i(2, 1))
		and not world.visible_cells().has(remote)
		and world.explored_cells().has(remote), "Exact circular two-cell rest sight preserves exploration history")
	_check(turns.rest_turn(100) == TurnSystem.Rest.CONTINUES and player.hp == 54
		and turns.turn_count == 1 and player.stamina_spent == 4, "Rest spends one real wait turn, with the usual stamina recovery")
	var result := TurnSystem.Rest.CONTINUES
	for i in range(4):
		result = turns.rest_turn(200 + i)
	_check(result == TurnSystem.Rest.SAFE_LIMIT and player.hp == 70 and not turns.resting,
		"Rest heals ordinary damage, stops at the reduced cap and never runs indefinitely")
	_check(turns.turn_count == 5 and not world.resting_sight and world.visible_cells().has(remote),
		"Finishing restores full sight without an extra turn")
	_check(turns.begin_rest() == TurnSystem.Rest.SAFE_LIMIT and not world.resting_sight,
		"No resting or temporary blindness even though a wound is still present")
	player.hp -= 4
	_check(turns.begin_rest() == TurnSystem.Rest.CONTINUES, "Rest remains reusable")
	_check(turns.move(Vector2i.LEFT, 410) and not turns.resting and not world.resting_sight, "Successful movement cancels rest")
	var kit := player.cell + Vector2i.UP
	world.map.medkits[kit] = true
	_check(not turns.use_medkit(kit + Vector2i.UP, 500) and turns.turn_count == 6, "An inaccessible or absent item cannot heal for free")
	_check(turns.use_medkit(kit, 500) and player.hp == 100 and player.wound_hp == 0
		and not world.map.medkits.has(kit) and turns.turn_count == 7, "Adjacent kit heals all wounds, is consumed and costs a turn")
	_check(not turns.use_medkit(kit, 600), "A spent kit cannot be used twice")
	world.map.medkits[kit] = true
	_check(not turns.use_medkit(kit, 600) and world.map.medkits.has(kit), "No accidental consumption at full health")


func _test_danger() -> void:
	var world := _fixture()
	var turns := TurnSystem.new(world, MATH, true, true)
	world.player.hp -= 15
	var foe := EnemyState.new(SKELETON, HERO + Vector2i(3, 0), 1, false, RULES)
	foe.behavior = EnemyState.Behavior.CHASE
	foe.field_step_remainder = 25
	world.enemies.append(foe)
	_check(turns.begin_rest() == TurnSystem.Rest.CONTINUES, "Threat starts beyond reduced sight")
	var before := world.player.hp
	_check(turns.rest_turn(100) == TurnSystem.Rest.DANGER and foe.cell == HERO + Vector2i(2, 0)
		and not world.resting_sight and not turns.resting and world.player.hp == before,
		"Hostile taking a genuine turn and entering sight interrupts before healing")
	_check(turns.begin_rest() == TurnSystem.Rest.DANGER and turns.turn_count == 1, "Visible enemy rejects sitting down")
	world.map.block(HERO + Vector2i(1, 0))
	world.reveal_from_player()
	_check(turns.begin_rest() == TurnSystem.Rest.CONTINUES, "Threat behind a wall does not reveal itself")
	turns.stop_rest()
	world.map.carve(HERO + Vector2i(1, 0))
	foe.cell = HERO + Vector2i(3, 0)
	_check(turns.begin_rest() == TurnSystem.Rest.CONTINUES, "Begin in a clear tile")
	foe.cell = HERO + Vector2i.RIGHT
	_check(turns.rest_turn(200) == TurnSystem.Rest.DANGER and not world.resting_sight,
		"New adjacency is detected before running another wait turn")


func _test_damage() -> void:
	var wound_rolls := 0
	for roll in range(100):
		wound_rolls += int(PlayerState.serious_wound(10, 52, 0, false, roll) > 0)
	_check(wound_rolls == 1 and PlayerState.serious_wound(0, 52, 0, true, 0) == 0,
		"Exactly one ordinary d100 result wounds; damage-free attacks never do")
	_check(PlayerState.serious_wound(60, 52, 50, true, 99) == 1, "Wounds preserve at least one capacity")
	var world := _fixture()
	world.player.wound_hp = 5
	world.player.hp -= 5
	var foe := EnemyState.new(SKELETON, HERO + Vector2i.RIGHT, 1, false, RULES)
	var duel := ShieldSkeletonDuel.new(world.player, foe, 71)
	var notes: Array[String] = []
	duel.player_guarding = true
	duel._enemy_weapon_attack("sword", notes)
	_check(duel.wound_hp == 5 and int(duel.last_exchange.back()["damage"]) == 0, "A stopped sword never wounds")
	duel.player_guarding = false
	duel._enemy_weapon_attack("ram", notes)
	var event: Dictionary = duel.last_exchange.back()
	_check(int(event["wound_added"]) > 0 and duel.wound_hp == 5 + int(event["wound_added"])
		and int(event["wound_total"]) == duel.wound_hp, "An unguarded charge that deals HP damage causes a serious wound")
	_check(world.player.wound_hp == 5, "Arena casualty is not committed until fight completion")
	var turns := TurnSystem.new(world, MATH, true, true)
	turns.phase = TurnSystem.Phase.COMBAT
	turns.skeleton_duel = duel
	duel.phase = ProfessorDuel.Phase.VICTORY
	turns.finish_skeleton_duel(400)
	_check(world.player.wound_hp == duel.wound_hp and world.player.hp == duel.player_hp, "Expedition combat commits both health and wounds")
	var practice := ProfessorDuel.new(world.player, 99)
	_check(practice.player_hp == world.player.max_hp, "Sparring uses its training health and does not inherit grave wounds")


func _cross(world: WorldState, target: Vector3i) -> bool:
	for cell: Vector2i in world.map.portals:
		if world.map.portals[cell] != target:
			continue
		var gate := world.map.door_at(cell)
		if gate != null:
			gate.state = DungeonDoor.State.OPEN
		world.player.cell = cell
		return world.transition_via(cell, true)
	return false


func _test_save() -> void:
	var world := WorldState.new(42, RULES, SETTINGS, SKELETON, ELITE, true, true)
	var original := world.coordinates
	_check(world.map.medkits_generated and world.map.medkits.size() == 1, "A fresh main expedition spawns one field kit")
	var kit: Vector2i = world.map.medkits.keys()[0]
	_check(world.map.is_floor(kit) and not world.map.portals.has(kit) and world.map.door_at(kit) == null, "Kit is approachable and never blocks traversal")
	world.enemies.clear()
	for direction: Vector2i in DungeonMap.DIRECTIONS:
		if world.map.is_floor(kit + direction):
			world.player.cell = kit + direction
			break
	world.player.hp -= 3
	var turns := TurnSystem.new(world, MATH)
	_check(turns.use_medkit(kit, 100), "Consume actual generated sector loot")
	var neighbor: Vector3i = world.global_map.neighbors(original)[0]
	_check(_cross(world, neighbor) and world.map.medkits_generated, "Next sector has its own independent loot")
	world.player.hp -= 14
	world.player.wound_hp = 7
	var save := "user://wounds-%d.save" % Time.get_ticks_usec()
	_check(world.save_expedition(16, save) == OK, "Save wounded avatar after transition")
	var snapshot := WorldState.load_expedition(RULES, SETTINGS, SKELETON, ELITE, save)
	WorldState.clear_saved_expedition(save)
	_check(snapshot.has("world"), "Read the integrated expedition save")
	if not snapshot.has("world"):
		return
	var restored: WorldState = snapshot["world"]
	_check(restored.player.hp == world.player.hp and restored.player.wound_hp == 7 and not restored.resting_sight,
		"Reload preserves the locked cap but never restores an automatic rest loop")
	_check(_cross(restored, original) and restored.map.medkits.is_empty() and restored.map.medkits_generated,
		"A consumed medkit stays gone after crossing, saving, reloading and returning")
	var legacy := ExpeditionSave.encode_player(restored.player)
	legacy.erase("wound_hp")
	_check(ExpeditionSave.decode_player(restored.player, legacy, restored.map) and restored.player.wound_hp == 0,
		"Pre-wound expedition saves remain readable")


func _test_entrypoints() -> void:
	var world := _fixture()
	world.map.medkits[HERO + Vector2i.RIGHT] = true
	world.player.hp -= 17
	world.player.wound_hp = 8
	var game: Control = GAME.instantiate()
	root.add_child(game)
	await process_frame
	game._save_path = "user://wounds-ui-%d.save" % Time.get_ticks_usec()
	game._begin_world(world, 0)
	_check(game._health._effective == world.player.max_hp - 8 and game._health_label.text.contains("−8"),
		"The live HUD separates usable cap and wound amount")
	_check(game._dungeon_view._medkit_sprites.has(HERO + Vector2i.RIGHT) and game._object_button.text == "Аптечка",
		"The field displays the actual generated kit sprite and offers the right interaction")
	var rest_icon: Texture2D = game._rest_button.icon
	game._rest_button.pressed.emit()
	_check(game._turns.resting and "Прервать" in game._rest_button.tooltip_text and game._rest_button.icon != rest_icon and game._dungeon_view._fog.sees(HERO + Vector2i(2, 0))
		and not game._dungeon_view._fog.sees(HERO + Vector2i(3, 0)), "Touch rest button uses narrowed field fog")
	game._rest_button.pressed.emit()
	_check(not game._turns.resting and game._dungeon_view._fog.sees(HERO + Vector2i(3, 0)), "Stop button restores field fog")
	game._object_button.pressed.emit()
	_check(game._medkit_sound.playing and world.player.wound_hp == 0 and not game._dungeon_view._medkit_sprites.has(HERO + Vector2i.RIGHT),
		"Using the kit through the real button heals, removes art and plays exactly its cue")
	if game._medkit_sound.playing:
		await game._medkit_sound.finished
	game._save_timer.stop()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
