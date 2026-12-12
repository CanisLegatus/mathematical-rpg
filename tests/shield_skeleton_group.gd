extends SceneTree

var _checks := 0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var demo := OS.get_cmdline_user_args().has("demo")
	root.size = Vector2i(444, 888) if not OS.get_cmdline_user_args().has("wide") else Vector2i(888, 444)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://shield-group-test-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._enable_field_encounters = false
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	var room := DungeonMap.new(Vector2i(17, 11))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = Vector2i(5, 5)
	room.exit = WorldState.NO_EXIT
	for y in range(2, 9):
		for x in range(2, 15):
			room.carve(Vector2i(x, y))
	# Fourth enemy lives nearby, but outside line of sight behind a solid wall.
	for x in range(2, 12):
		room.carve(Vector2i(x, 0))
	world.map = room
	world.player.cell = room.start
	world.enemies.clear()
	for cell in [Vector2i(6, 5), Vector2i(7, 4), Vector2i(8, 6), Vector2i(6, 0)]:
		world.enemies.append(EnemyState.new(game.SKELETON, cell, 1, false, game.BALANCE))
	world._residents[world.coordinates] = {"map": room, "enemies": world.enemies}
	world.reveal_from_player()
	game._refresh()
	if demo:
		await create_timer(0.55).timeout
	game._move(Vector2i.RIGHT)
	var duel: ShieldSkeletonDuel = game._turns.skeleton_duel
	var arena: ProfessorArena = game._professor_arena
	_check(duel != null and duel.is_group() and arena.visible, "Real expedition opens a group arena")
	if duel == null:
		quit(1)
		return
	_check(duel.opponents.size() == 3 and not duel.opponents.has(world.enemies[3]), "Only nearby visible enemies join")
	await process_frame
	await process_frame
	_check(arena._rigs.all(func(rig: Control) -> bool: return rig.visible) and arena._target_row.visible, "Three separately staged rigs and target controls")
	_check(arena._rigs[0].position.x < arena._rigs[1].position.x and arena._rigs[1].position.x < arena._rigs[2].position.x, "All three silhouettes have distinct anchors")
	if demo:
		await create_timer(0.62).timeout
	arena._target_buttons[1].pressed.emit()
	_check(duel.selected_slot == 1 and arena._skeleton == arena._rigs[1], "Select middle target through actual button")
	if demo:
		await create_timer(0.32).timeout
	# All enemies are ready for a telegraphed charge on this round.
	for slot in range(3):
		duel.select_target(slot)
		duel._ordinary_since_charge = 3
	arena._target_buttons[1].pressed.emit()
	var hp := duel.player_hp
	arena._buttons[ProfessorDuel.Action.BLOCK].pressed.emit()
	_check(await _wait(arena), "The guard and three enemy acts finish")
	var blockades := duel.last_exchange.filter(func(event: Dictionary) -> bool: return event["kind"] == "blockade")
	_check(blockades.size() == 3 and blockades[0]["enemy_slot"] == 0 and blockades[1]["enemy_slot"] == 1
		and blockades[2]["enemy_slot"] == 2, "All living enemies act in stable order after the player")
	_check(duel.player_hp == hp and arena._slot_charge == [true, true, true], "Three independent warnings and no damage during wind-up")
	if demo:
		await create_timer(0.48).timeout
	arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
	_check(not duel.select_target(2), "The target is locked after casting")
	if demo:
		await create_timer(0.78).timeout
	arena._answer.text = str(duel._answer_value)
	arena._send_answer(arena._answer.text)
	_check(await _wait(arena), "Magic, reconstruction, and two surviving rams all resolve visually")
	var events := duel.last_exchange
	_check(events.size() == 4 and events[0]["kind"] == "spell" and events[0]["enemy_slot"] == 1, "Spell hits only the tapped target first")
	_check(events[1]["kind"] == "ram" and events[1]["enemy_slot"] == 0 and events[2]["kind"] == "reassemble"
		and events[2]["enemy_slot"] == 1 and events[3]["kind"] == "ram" and events[3]["enemy_slot"] == 2,
		"Only targeted blockade is broken; the other two still ram")
	_check(duel.hp_at(0) == 30 and duel.hp_at(1) == 15 and duel.hp_at(2) == 30, "HP is independent and visual roster matches")
	_check(arena._slot_hp == [30, 15, 30], "Roster commits hit to the middle target")
	if demo:
		await create_timer(0.55).timeout
	else:
		_check(_block_and_death_rules(world, duel.opponents), "Block covers all three strikes and a fatal hit removes that enemy's turn")
		# Commit this one expedition result through the real continuation button.
		for slot in range(3):
			duel._load_slot(slot)
			duel.professor_hp = 0
		var notes: Array[String] = []
		duel._check_finished(notes)
		arena._update()
		var final_hp := duel.player_hp
		var max_hp_before := world.player.max_hp
		var level_before := world.player.level
		arena._exit.pressed.emit()
		_check(world.enemies[0].hp == 0 and world.enemies[1].hp == 0 and world.enemies[2].hp == 0
			and world.enemies[3].hp > 0
			and world.player.hp == final_hp + world.player.max_hp - max_hp_before
			and (world.player.experience > 0 or world.player.level > level_before),
			"Return persists all real deaths, leaves the out-of-sight enemy alone and awards XP")
	if not demo:
		await _test_ally_arena(arena, world, duel.opponents)
		await _test_ally_spell_animation(arena, world, duel.opponents[0])
		await _test_npc_rally_animation(arena, world)
		await _test_skeleton_scale(arena, world, duel.opponents)
	WorldState.clear_saved_expedition(game._save_path)
	if demo:
		root.get_node("AmbientMusic").stop()
		await create_timer(0.20).timeout
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("SHIELD_SKELETON_GROUP_OK: %d checks" % _checks)
	quit(int(_errors > 0))


func _block_and_death_rules(world: WorldState, roster: Array[EnemyState]) -> bool:
	var allies: Array[EnemyState] = [roster[1], roster[2]]
	var duel := ShieldSkeletonDuel.new(world.player, roster[0], 38, 1, 2, 1, allies)
	var hp := duel.player_hp
	duel.choose(ProfessorDuel.Action.BLOCK)
	var survived := duel.player_hp == hp and duel.last_exchange.size() == 4 and duel.round_number == 2
	for e: Dictionary in duel.last_exchange.slice(1):
		survived = survived and e["outcome"] in ["block", "dodge"]
	duel.select_target(1)
	duel.professor_hp = 1
	duel.choose(ProfessorDuel.Action.CAST)
	duel.answer(str(duel._answer_value), 300)
	return survived and duel.hp_at(1) == 0 and duel.selected_slot != 1 and duel.last_exchange.size() == 3 and duel.last_exchange.slice(1).all(
		func(e: Dictionary) -> bool: return e["enemy_slot"] != 1)


func _test_ally_arena(arena: ProfessorArena, world: WorldState, roster: Array[EnemyState]) -> void:
	var mentor := BattleAlly.new()
	var foes: Array[EnemyState] = []
	for original: EnemyState in roster:
		foes.append(EnemyState.new(original.profile, original.cell, 1, false, world.balance))
	var friendlies: Array[BattleAlly] = [mentor]
	var duel := ShieldSkeletonDuel.new(world.player, foes[0], 38, 1, 2, 1,
		[foes[1], foes[2]], friendlies)
	duel.wound_hp = 0
	duel.player_hp = duel.player_hp_max
	duel.begin_initiative(&"enemy")
	arena.present(duel)
	await process_frame
	var friendly_slot := BattleInitiative.friendly_slot(0)
	var rail := arena._turn_rail
	_check(arena._friendly_rigs[0].visible and arena._friendly_rigs[0].position.x < arena._rig_homes[0].x
		and arena._friendly_rigs[0].scale.x < 0.0 and arena._friendly_badges[0].visible,
		"Mentor enters as a separate mirrored fighter on the hero side")
	arena._engraved._list.pressed.emit()
	var roster_reads_mentor := false
	for i in arena._roster.item_count:
		roster_reads_mentor = roster_reads_mentor or ("Союзник" in arena._roster.get_item_text(i) and
			str(mentor.hp) in arena._roster.get_item_text(i))
	_check(arena._roster.visible and roster_reads_mentor and not arena._stage.is_ancestor_of(arena._roster),
		"The live roster gives ally HP independently from the sprite")
	arena._roster.hide()
	_check(rail._slots.has(friendly_slot) and rail._portraits[rail._slots.find(friendly_slot)].texture == rail._mentor_icon,
		"The live turn queue shows a mentor portrait rather than an enemy number")
	if "--capture-allies" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/KRPG-Allies-Arena.png")
	arena._action(ProfessorDuel.Action.BLOCK)
	_check(await _wait(arena), "Ally book and enemy targets return control after the visual timeline")
	var book_played := false
	var enemy_aimed_at_mentor := false
	var enemy_aimed_at_player := false
	for event: Dictionary in arena._shown_events:
		book_played = book_played or (event["kind"] == "book" and event["source_slot"] == friendly_slot
			and event["target_slot"] >= 0)
		if event["actor"] == "professor":
			enemy_aimed_at_mentor = enemy_aimed_at_mentor or event["target_slot"] == friendly_slot
			enemy_aimed_at_player = enemy_aimed_at_player or event["target_slot"] == -1
	_check(book_played and enemy_aimed_at_mentor and enemy_aimed_at_player,
		"Real arena has automatic ally action and enemy actions against both sides' correct actors")
	_check(arena._friendly_hp == duel.friendly_hp_snapshot() and mentor.hp < mentor.max_hp
		and str(mentor.hp) in arena._friendly_badges[0].text
		and int((arena._left["hp"]["bar"] as ProgressBar).value) == duel.player_hp,
		"Separate rendered HP: friendly %s/model %s, badge %s; player %d/model %d" % [
			arena._friendly_hp, duel.friendly_hp_snapshot(), arena._friendly_badges[0].text,
			int((arena._left["hp"]["bar"] as ProgressBar).value), duel.player_hp])


func _test_ally_spell_animation(arena: ProfessorArena, world: WorldState, original: EnemyState) -> void:
	var mentor := BattleAlly.new()
	mentor.spell_damage = 18
	var enemy := EnemyState.new(original.profile, original.cell, 1, false, world.balance)
	enemy.hp = 40
	enemy.max_hp = 40
	var duel := ShieldSkeletonDuel.new(world.player, enemy, 81, 1, 2, 1, [], [mentor])
	duel.wound_hp = 0
	duel.player_hp = duel.player_hp_max
	duel.begin_initiative(&"enemy")
	duel.professor_charged = true
	duel.professor_guarding = true
	arena.present(duel)
	await process_frame
	var animation := [false]
	arena._rigs[0].shatter_finished.connect(func() -> void: animation[0] = true, CONNECT_ONE_SHOT)
	arena._action(ProfessorDuel.Action.BLOCK)
	_check(await _wait(arena), "Ally casting and skeleton shatter return the arena to player control")
	var magic: Array[Dictionary] = duel.last_exchange.filter(func(event: Dictionary) -> bool:
		return event["actor"] == "ally" and event["kind"] == "spell")
	_check(magic.size() == 1 and magic[0]["outcome"] == "hit" and magic[0]["interrupted"]
		and duel.hp_at(0) < 40 and animation[0] and duel.phase == ProfessorDuel.Phase.CHOOSE,
		"Mentor auto-casts at the charged skeleton; no reflection, bones shatter on the real arena")


func _test_npc_rally_animation(arena: ProfessorArena, world: WorldState) -> void:
	var mentor := BattleAlly.new("Союзный маг", Vector2i.LEFT, 38, 38, 125)
	mentor.can_dispel_spells = false
	mentor.calc = 5
	mentor.turns_taken = 2
	var profile := EnemyProfile.new()
	profile.title = "Маг"
	profile.health = 60
	profile.speed = 75
	profile.spell_reserve = 2
	profile.spell_damage = 12
	profile.can_reflect_spells = true
	var enemy := EnemyState.new(profile, Vector2i.RIGHT, 1, false, world.balance)
	var duel := ShieldSkeletonDuel.new(world.player, enemy, 81, 1, 2, 1, [], [mentor])
	duel.wound_hp = 0
	duel.player_hp = duel.player_hp_max
	duel.begin_initiative(&"player")
	arena.present(duel)
	await process_frame
	arena._action(ProfessorDuel.Action.BLOCK)
	_check(await _wait(arena), "Autonomous spell rally renders all its legs and returns control")
	var rallies := arena._shown_events.filter(func(event): return event.get("npc_rally", false))
	_check(rallies.size() >= 2 and rallies[0]["outcome"] == "reflect" and rallies[-1]["outcome"] in ["hit", "dispel"]
		and not rallies[-1].get("shatter", false) and duel.phase == ProfessorDuel.Phase.CHOOSE
		and not arena._question_box.visible,
		"The live arena renders the rally and its terminal outcome without taking the player turn")


func _test_skeleton_scale(arena: ProfessorArena, world: WorldState, roster: Array[EnemyState]) -> void:
	var foes: Array[EnemyState] = []
	for original in roster:
		foes.append(EnemyState.new(original.profile, original.cell, 1, false, world.balance))
	arena.present(ShieldSkeletonDuel.new(world.player, foes[0], 38, 1, 2, 1, [foes[1], foes[2]]))
	await process_frame
	await process_frame
	var group_size := arena._skeleton.size
	var group_hero := arena._hero.size
	arena.present(ShieldSkeletonDuel.new(world.player, foes[0], 38))
	await process_frame
	await process_frame
	_check(arena._skeleton.size.is_equal_approx(group_size) and arena._hero.size.is_equal_approx(group_hero)
		and arena._skeleton.size.y < arena._hero.size.y,
		"The same skeleton silhouette is shorter than the hero and never scales up in a solo fight")
	_check(is_equal_approx(arena._skeleton.position.y + arena._skeleton.pose_origin().y, arena._shadow_home.y),
		"The solo skeleton is planted on the same baseline as the hero")


func _wait(arena: ProfessorArena) -> bool:
	for i in range(500):
		if not arena._playing:
			return true
		await create_timer(0.02).timeout
	return false
