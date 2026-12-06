extends SceneTree
const BALANCE := preload("res://data/balance.tres")
const MAIN := preload("res://game/ui/main.tscn")
var checks := 0
var failures := 0

class CleanDuel extends HostileResidentDuel:
	func _enemy_action() -> ProfessorDuel.EnemyAction:
		return EnemyAction.REST
	func _enemy_spell_defense() -> ProfessorDuel.Action:
		return Action.ACCEPT

func _initialize() -> void:
	run.call_deferred()

func verify(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", what)

func run() -> void:
	verify(not Knowledge.powerful(13, 40) and Knowledge.powerful(14, 40) and not Knowledge.powerful(0, 1),
		"35% inclusive, based on target maximum")
	verify(is_equal_approx(Knowledge.timer_weight(.7), 1.0) and is_equal_approx(Knowledge.timer_weight(.3), .3)
		and is_equal_approx(Knowledge.timer_weight(0), 0.0), "timer anchors follow remaining time")
	verify(Knowledge.spell_damage(Vector2(5, 15), 1, .7, .5) == 15
		and Knowledge.spell_damage(Vector2(5, 15), 1, .3, .5) == 8,
		"actual spell damage follows the timing band")
	verify(Knowledge.reaction_ms(6, 1, 0) < Knowledge.reaction_ms(1, 6, 1),
		"roles switch after reflection, and a stronger caster shortens the window")
	verify(Knowledge.test_rank(6, 1, 2) > Knowledge.test_rank(2, 1, 2),
		"advanced spell offers harder questions to a novice")
	var legacy_book := Knowledge.new()
	legacy_book.decode({"mana": {"math": 4}}, 1)
	verify(legacy_book.total_capacity("math", 1) == 18 and legacy_book.energy("math", 1) == 12,
		"0.10.7 mana expands from 10 to 18 while preserving six spent mana")
	var lock_book := Knowledge.new()
	for i in range(20):
		lock_book.lock_mana("math", 1)
	verify(lock_book.capacity("math", 1) == 9 and lock_book.energy("math", 1) == 9,
		"magic exhaustion stacks, clamps the current amount and cannot lock more than half")
	verify(lock_book.unlock_study("math", 3, 1) == 1 and lock_book.capacity("math", 1) == 10
		and lock_book.energy("math", 1) == 9, "study unlocks capacity without creating mana")
	var k := Knowledge.new()
	k.set_energy("math", 2, 2)
	verify(k.recover("math", 2, 2) == 12 and k.energy("math", 2) == 14, "2/3 restores twelve of eighteen missing mana")
	k.set_energy("physics", 3, 2)
	verify(not k.spend({"math": 2, "physics": 4}, 2) and k.energy("math", 2) == 14, "failed multi-school payment is atomic")
	verify(k.spend({"math": 2, "physics": 3}, 2), "multi-school costs can be paid together")
	k.award_cast({"math": 2, "physics": 3}, 2)
	verify(k.points.get("physics") == 3 and k.points.get("math") == 2, "successful practice is proportional to cost")
	var exact := StudyProblem.new()
	exact.numerator = 1; exact.denominator = 2
	verify(exact.accepts("0,5") and exact.accepts("2/4") and not exact.accepts("5/0"), "exact and equivalent fraction answers")
	var hero := PlayerState.new(BALANCE)
	var duel := CleanDuel.new(hero, 42, BattleAlly.new(), true)
	var initial := duel.player_calc
	verify(duel.choose(ProfessorDuel.Action.CAST) and hero.knowledge.energy("math", hero.intellect) == initial - 2,
		"commit immediately pays persistent mana")
	verify(duel.expire_question() and duel.last_exchange[0]["kind"] == "fizzle" and duel.round_number == 2
		and hero.knowledge.points.is_empty(), "failed cast takes the paid mana and the turn, but gives no experience")
	var second := CleanDuel.new(hero, 42, BattleAlly.new(), true)
	verify(second.player_calc == initial - 2, "next real fight opens with depleted reserves")
	second.choose(ProfessorDuel.Action.CAST)
	second.answer(str(second._answer_value), 3000)
	verify(hero.knowledge.points.get("math") == 2 and int(second.last_exchange[0]["damage"]) >= 14,
		"quick successful cast damages and earns mathematical mastery")
	second.last_exchange.clear()
	second.professor_hp = 2
	second.professor_hp_max = 40
	var landed := second._damage(false, 14)
	second._event("player", "strike", {"damage": landed})
	verify(landed == 2 and second.last_exchange[0]["powerful"], "finishing blow uses resolved damage before overkill cap")
	var game := MAIN.instantiate()
	game._save_path = "user://knowledge-cycle-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "0"
	game._start()
	var world: WorldState = game._turns.world
	for prop: FieldObject in world.map.objects:
		if prop.kind == FieldObject.CAMPFIRE:
			verify(false, "new maps must not require or generate a meditation camp")
			break
	world.enemies.clear()
	verify(not world.meditation_blocked(), "a safe location works without a campfire")
	var adjacent_cell := world.player.cell
	for direction: Vector2i in DungeonMap.DIRECTIONS:
		var candidate := world.player.cell + direction
		if world.map.is_floor(candidate) and world._visible_from(world.player.cell, candidate):
			adjacent_cell = candidate
			break
	verify(adjacent_cell != world.player.cell, "fixture has a visible neighbouring cell")
	world.enemies.append(EnemyState.new(game.SKELETON, adjacent_cell, world.floor_number, false, BALANCE))
	game._refresh()
	game._meditate_button.pressed.emit()
	var panel: KnowledgePractice = game._practice_view
	verify(world.meditation_blocked() and not panel.visible, "nearby enemy prevents meditation")
	world.enemies.clear()
	world.player.knowledge.set_energy("math", 0, world.player.intellect)
	game._refresh()
	verify(game._meditate_button.is_visible_in_tree(), "map shows direct Meditation button away from a camp")
	game._meditate_button.pressed.emit()
	verify(panel.visible and not game._game.visible and game._object_view.object == null, "Meditation opens directly from the map")
	if panel.visible:
		panel._advance()
		verify(panel._questions.size() == 3, "meditation offers exactly three tasks")
		var prompts := {}
		for task in panel._questions:
			prompts[task.prompt] = true
		verify(prompts.size() == 3, "three different tasks in this session")
		var book := world.player.knowledge
		var intellect := world.player.intellect
		verify(book.concentration == 1 and panel._question_ms == 18000 and panel._deadline_ms > 0,
			"committing a session spends concentration and starts the default real timer")
		for i in range(3):
			if i == 2:
				panel._deadline_ms = maxi(1, Time.get_ticks_msec() - 1)
			panel.submit(panel._questions[i].answer())
			panel._advance()
		verify(panel._correct == 2 and book.energy("math", intellect) == 11 and book.locked("math", intellect) == 1,
			"a late correct answer counts as a timeout, locks mana and leaves two thirds of the accessible deficit restored")
		var copy := WorldState.load_expedition(game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE, game._save_path)
		verify(not copy.is_empty() and copy["world"].player.knowledge.energy("math", intellect) == 11
			and copy["world"].player.knowledge.locked("math", intellect) == 1 and copy["world"].player.knowledge.concentration == 1,
			"actual save/load keeps mana, exhaustion and concentration")
		panel.close()
		verify(game._game.visible and WorldState.has_saved_expedition(game._save_path), "close returns to the saved expedition")
		game._meditate_button.pressed.emit()
		panel._advance()
		panel.submit("99999")
		panel._advance()
		panel._deadline_ms = maxi(1, Time.get_ticks_msec() - 1)
		panel._process(0)
		verify(panel._revealed and "Время вышло" in panel._feedback.text, "timer expires without a tap")
		panel.close()
		verify(book.energy("math", intellect) == 11 and book.concentration == 0 and book.locked("math", intellect) == 3,
			"abandoning a session grants no mana and doesn't erase the already applied mistake")
		game._meditate_button.pressed.emit()
		panel._advance()
		verify(panel._action.disabled and panel._questions.is_empty(), "cannot start with no concentration")
		panel.close()
		for i in range(Knowledge.CONCENTRATION_TURNS - 1):
			game._turns.wait_turn(10000 * (i + 1))
			world.enemies.clear()
		verify(book.concentration == 0 and book.concentration_wait() == 1, "concentration is still spent one world turn early")
		var track_copy := Knowledge.new()
		track_copy.decode(book.encode(), intellect)
		verify(track_copy.concentration == 0 and track_copy.concentration_wait() == 1, "recharge progress survives save and load")
		game._turns.wait_turn(10000 * Knowledge.CONCENTRATION_TURNS)
		world.enemies.clear()
		verify(book.concentration == 1, "twelfth world turn returns one concentration")
		game._refresh()
		game._meditate_button.pressed.emit()
		panel._advance()
		for i in range(3):
			panel.submit(panel._questions[i].answer())
			panel._advance()
		verify(book.energy("math", intellect) == book.capacity("math", intellect) and book.locked("math", intellect) == 3,
			"3/3 replenishes only the accessible reserve, and doesn't clear locks")
		panel.close()

		var old_save := ExpeditionSave.encode_player(world.player)
		old_save.erase("knowledge")
		var legacy := PlayerState.new(BALANCE)
		verify(ExpeditionSave.decode_player(legacy, old_save, world.map) and legacy.knowledge.energy("math", legacy.intellect) == 18,
			"0.10.6-shaped player record migrates without wiping the expedition")
		var before := world.player.knowledge.energy("math", world.player.intellect)
		var before_rank := world.player.knowledge.rank("math")
		panel.present(world.player, true, world.seed_value)
		panel._advance()
		verify(panel._questions.size() == 15 and panel._deadline_ms == 0, "book study stays untimed")
		for i in range(15):
			panel.submit(panel._questions[i].answer())
			panel._advance()
		verify(world.player.knowledge.rank("math") > before_rank and world.player.knowledge.energy("math", world.player.intellect) == before
			and book.locked("math", intellect) == 0 and book.concentration == 0,
			"books unlock mana and improve mastery without refilling mana or concentration")
		panel.close()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	for i in range(5): await process_frame
	print("KNOWLEDGE_CYCLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
