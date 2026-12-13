extends SceneTree
## Drives the live field-to-arena route plus the older number-pad arena used outside the Outpost.
## --capture emits two actual game screenshots when running a graphical display.

const RAT = preload("res://data/outpost_rat.tres")
var _checks := 0
var _fails := 0
var _capture := "--capture" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_fails += 1
		push_error(message)


func _wait_playback(arena: ProfessorArena) -> bool:
	for i in range(220):
		if not arena._playing:
			return true
		await create_timer(0.02).timeout
	return false


func _screenshot(path: String) -> void:
	if not _capture:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://combat-medkit-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var turns: TurnSystem = game._turns
	var world := turns.world
	var player := world.player
	var inventory := player.inventory
	inventory.add("medkit")
	inventory.add("medkit")
	player.wound_hp = 12
	player.hp = player.max_hp - 28
	var training := ProfessorDuel.new(player, 42)
	_check(not training.can_open_combat_inventory() and not training.use_combat_medkit()
		and inventory.bag.get("medkit") == 2, "Sparring does not see or consume real field items")
	var target := Vector2i(-1, -1)
	world.enemies.clear()
	# Keep the medkit timing scenario strictly one-on-one; in expeditions
	# the mentor would now reinforce this opening strike on an enemy.
	world.map.remove_defeated_mentor()
	for delta in DungeonMap.DIRECTIONS:
		var candidate: Vector2i = player.cell + delta
		if world.map.can_step(player.cell, candidate, world.traversal_occupancy()) and not world.map.portals.has(candidate) \
				and candidate != world.map.exit:
			target = candidate
			break
	_check(world.map.is_floor(target), "A real generated Outpost tile is available for the test opponent")
	if not world.map.is_floor(target):
		quit(1)
		return
	var foe := EnemyState.new(RAT, target, 1, false, world.balance)
	foe.speed = 100
	world.enemies.append(foe)
	_check(turns.move(target - player.cell, Time.get_ticks_msec()) and turns.accept_field_combat(),
		"Actual field interaction starts a real Outpost fight with player initiative")
	game._refresh()
	var arena: ProfessorArena = game._professor_arena
	var duel: ShieldSkeletonDuel = turns.skeleton_duel
	var panel = game._inventory_panel
	_check(arena.visible and arena._combat_backpack.visible and arena._combat_backpack.icon != null
		and duel != null and duel.wound_hp == 12, "Real arena has a backpack and uses expedition's current injury")
	if duel == null:
		quit(1)
		return
	arena._combat_backpack.pressed.emit()
	_check(panel.is_open() and panel.get_index() > arena.get_index() and panel.z_index > arena._knowledge_fx.z_index
		and not panel._switch.visible
		and arena._combat_inventory_open and arena._deadline_ms < 0, "Combat bag owns input and hides gear changes without a clock")
	panel._close.pressed.emit()
	_check(not panel.is_open() and not arena._combat_inventory_open and panel.z_index == 0 and arena._deadline_ms < 0
		and inventory.bag.get("medkit") == 2, "Closing costs neither an action nor an item and returns to untimed selection")
	arena._combat_backpack.pressed.emit()
	var index := 0
	for i in range(panel._visible_items.size()):
		if panel._visible_items[i].id == "medkit":
			index = i
			break
	(panel._slots[index] as Button).pressed.emit()
	_check(not panel._action.disabled and "Тратит ход" in panel._item_detail.text, "Selected medkit gives the cost and useful healing action")
	await _screenshot("/tmp/KRPG-combat-bag.png")
	var stamina: int = duel.player_stamina
	var health_before := duel.player_hp
	panel._action.pressed.emit()
	panel.item_action_requested.emit("medkit", "use")
	_check(not panel.is_open() and int(inventory.bag.get("medkit", 0)) == 1 and arena._playing
		and duel.player_stamina == stamina, "One medkit consumes exactly one item without spending stamina, closes bag and plays the turn")
	var healing: Dictionary = duel.last_exchange[0] if not duel.last_exchange.is_empty() else {}
	_check(healing.get("kind") == "medkit" and healing.get("amount") == duel.player_hp_max - health_before
		and healing.get("wounds_cured") == 12 and healing.get("player_hp") == duel.player_hp_max,
		"Healing and wound removal are committed before the opponent responds")
	var enemy_actions := duel.last_exchange.filter(func(e: Dictionary) -> bool: return e.get("kind") == "bite")
	_check(enemy_actions.size() == 1 and foe.hp == foe.max_hp, "The 1:1 opponent answers once; medkit is an action, not an attack")
	_check(arena._combat_backpack.disabled, "No inventory during playback or another actor's turn")
	await _screenshot("/tmp/KRPG-combat-medkit.png")
	_check(await _wait_playback(arena), "The heal and the opponent's answer both finish playback")
	_check(duel.wound_hp == 0 and not arena._combat_backpack.disabled, "Player control returns after kit and enemy turn")
	var current_hp := duel.player_hp
	duel.player_hp = duel.player_hp_max
	_check(not duel.use_combat_medkit() and inventory.bag.get("medkit") == 1,
		"Full health and no wounds cannot consume a second kit")
	duel.player_hp = current_hp
	duel.phase = ProfessorDuel.Phase.REACTION
	_check(not duel.can_use_combat_medkit(), "A medkit cannot replace a live magic reaction")
	duel.phase = ProfessorDuel.Phase.QUESTION
	_check(not duel.can_open_combat_inventory(), "A medkit cannot interrupt a timed arithmetic question")
	duel.phase = ProfessorDuel.Phase.CHOOSE
	duel._physical_rng.seed = 9
	var safe_roll := RandomNumberGenerator.new()
	for seed_candidate in range(40):
		safe_roll.seed = seed_candidate
		if safe_roll.randf() > 0.70:
			duel._physical_rng.seed = seed_candidate
			break
	duel.professor_hp = 1
	(arena._buttons[ProfessorDuel.Action.STRIKE] as Button).pressed.emit()
	_check(await _wait_playback(arena) and duel.phase == ProfessorDuel.Phase.VICTORY, "Finishes the same live fight after the spent medkit")
	arena._exit.pressed.emit()
	_check(turns.phase == TurnSystem.Phase.PLAYER and player.hp > player.max_hp - 10 and player.wound_hp == 0,
		"Combat-result commit preserves healed wounds and actual remaining HP")
	game._persist_run()
	var data := WorldState.load_expedition(game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE, game._save_path)
	var restored: WorldState = data.get("world")
	_check(restored != null and restored.player.hp == player.hp and restored.player.wound_hp == 0
		and restored.player.inventory.bag.get("medkit") == 1, "Save and Continue preserve the remaining kit and healed state")

	player.wound_hp = 4
	player.hp = player.max_hp - 9
	var numeric_foe := EnemyState.new(game.SKELETON, target, 1, false, world.balance)
	turns.phase = TurnSystem.Phase.COMBAT
	turns.combat = CombatSystem.new(player, numeric_foe, world.balance, MathEngine.new(42, game.ARITHMETIC), 12, true)
	game._refresh()
	_check(game._battle.visible and game._battle._combat_backpack.visible, "Other biomes' numeric battle presents the same combat backpack")
	game._battle._combat_backpack.pressed.emit()
	_check(panel.is_open() and panel.get_index() > game._battle.get_index(), "Bag has the proper draw/input order over the numeric arena")
	panel.item_action_requested.emit("medkit", "use")
	_check(not panel.is_open() and not inventory.bag.has("medkit") and "Аптечка" in game._battle._hint.text
		and numeric_foe.field_battle_stamina == numeric_foe.field_stamina_max() - 1
		and numeric_foe.hp == numeric_foe.max_hp,
		"Numeric battle uses one kit, receives one enemy answer, and presents the healing feedback")
	game._save_timer.stop()
	game._medkit_sound.stop()
	for sound in arena.find_children("*", "AudioStreamPlayer", true, false):
		(sound as AudioStreamPlayer).stop()
	await create_timer(0.13).timeout
	ExpeditionSave.clear(game._save_path)
	game.queue_free()
	await process_frame
	print("COMBAT_MEDKIT_OK: %d checks" % _checks if _fails == 0 else "COMBAT_MEDKIT_FAILED: %d/%d" % [_fails, _checks])
	quit(_fails)
