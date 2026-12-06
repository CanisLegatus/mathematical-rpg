extends SceneTree

const ARENA = preload("res://game/ui/professor_arena.gd")

class Scenario extends ShieldSkeletonDuel:
	var turns_finished := 0

	func _enemy_turn(_notes: Array[String]) -> void:
		turns_finished += 1
		phase = Phase.CHOOSE

var _checks := 0
var _failures := 0
var _capture := OS.get_cmdline_user_args().has("--capture")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_rules()
	await _interface()
	print("KNOWLEDGE_SPELLS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)

func _fixture() -> Scenario:
	var balance := GameBalance.new()
	balance.initial_health = 60
	var player := PlayerState.new(balance)
	var kind := EnemyProfile.new()
	kind.kind = EnemyProfile.Kind.SHIELD
	kind.title = "Щитоносец"
	kind.health = 24
	var enemy := EnemyState.new(kind, Vector2i.RIGHT, 1, false, balance)
	var extras: Array[EnemyState] = []
	for i in range(2):
		extras.append(EnemyState.new(kind, Vector2i(1, i + 1), 1, false, balance))
	var allies: Array[BattleAlly] = [BattleAlly.new("Жульбэн")]
	allies[0].hp = 10
	var duel := Scenario.new(player, enemy, 517, 1, 2, 1, extras, allies)
	return duel

func _rules() -> void:
	var duel := _fixture()
	_check(Knowledge.spell_specs().size() == 9 and Knowledge.spell("heal", 4).is_empty(), "three families and three tiers each")
	duel.wound_hp = 7
	duel.player_hp = duel.player_hp_max - 8
	duel._set_enemy_hp(0, 7)
	duel._set_enemy_hp(2, 0)
	_check(duel.select_spell_family("heal", 1) and not duel.select_healing_target(2), "cannot select or revive fallen actor")
	_check(duel.select_healing_target(BattleInitiative.PLAYER), "self is a healing target")
	var start := duel.player_calc
	_check(duel.choose(ProfessorDuel.Action.CAST) and duel.player_calc == start - 3 and not duel.select_healing_target(0), "pays once at confirm; cannot retarget after commit")
	duel.answer(str(duel._answer_value), 100)
	_check(duel.player_hp == duel.player_hp_max - 7 and duel.wound_hp == 7 and duel.last_exchange[0]["amount"] == 1, "self heal stops at wounded cap")
	duel.select_healing_target(BattleInitiative.friendly_slot(0))
	duel.choose(ProfessorDuel.Action.CAST)
	duel.answer(str(duel._answer_value), 100)
	_check(duel.friendly_actors[0].hp > 10 and duel.last_exchange[0]["target_slot"] == BattleInitiative.friendly_slot(0), "can target an ally")
	duel.select_healing_target(0)
	duel.choose(ProfessorDuel.Action.CAST)
	duel.answer(str(duel._answer_value), 100)
	_check(duel.hp_at(0) > 7 and duel.last_exchange[0]["kind"] == "green_whorl", "can deliberately heal an opponent")
	var ally_hp := duel.friendly_actors[0].hp
	var player_hp := duel.player_hp
	duel.professor_charged = true
	duel.professor_guarding = true
	duel.select_spell_family("starfall", 1)
	duel.choose(ProfessorDuel.Action.CAST)
	duel.answer(str(duel._answer_value), 100)
	var impacts: Array = duel.last_exchange[0]["impacts"]
	_check(duel.last_exchange[0]["kind"] == "starfall" and impacts.size() == 2, "one area action reaches every living opponent, no corpse target")
	_check(bool(impacts[0]["interrupted"]) and not duel.professor_charged, "meteor interrupts the shield charge")
	_check(duel.friendly_actors[0].hp == ally_hp and duel.player_hp == player_hp and duel.turns_finished == 4, "no friendly fire and one turn per cast")
	duel.select_spell_family("heal", 3)
	_check(not duel.can_choose(ProfessorDuel.Action.CAST), "high-cost heal cannot cast without enough mana")
	var after := _fixture()
	after.select_spell_family("starfall", 1, true)
	var reserve := after.player_calc
	after.choose(ProfessorDuel.Action.CAST)
	after.expire_question()
	_check(after.last_exchange[0]["kind"] == "fizzle" and after.player_calc == reserve - 5 and after.turns_finished == 1, "timeout spends the turn and mana, no meteor damage")
	var prefs := Knowledge.new()
	prefs.decode(after._learner.knowledge.encode(), 1)
	_check(prefs.quick_spell_id == "starfall" and prefs.quick_spell_tier == 1, "quick slot saves across expeditions")

func _interface() -> void:
	root.size = Vector2i(420, 840)
	var arena := ARENA.new()
	root.add_child(arena)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var duel := _fixture()
	arena.present(duel)
	await process_frame
	var old_deadline: int = arena._deadline_ms
	arena._spell_more.pressed.emit()
	_check(arena._spell_menu.visible and arena._spell_rows.size() == 9 and arena._deadline_ms == old_deadline, "quick pick opens accessible categories without pausing initiative")
	var heal := arena._spell_rows.find_custom(func(spec: Dictionary) -> bool: return spec["id"] == "heal" and spec["tier"] == 1)
	arena._spell_menu.hide()
	arena._select_quick_spell(heal)
	arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
	_check(arena._heal_menu.visible and arena._heal_rows.size() == 5 and arena._deadline_ms == old_deadline, "heal target picker includes player, ally and all enemies")
	var ally := arena._heal_rows.find_custom(func(spec: Dictionary) -> bool: return spec["side"] == "ally")
	arena._heal_menu.hide()
	arena._confirm_healing_target(ally)
	_check(duel.phase == ProfessorDuel.Phase.QUESTION, "confirming recipient begins the timed cast")
	arena._send_answer(str(duel._answer_value))
	if _capture:
		await _frame_at(0.45, "heal")
	await _wait_playback(arena)
	_check(arena._shown_events.any(func(e: Dictionary) -> bool: return e["kind"] == "green_whorl"), "arena plays healing event")
	duel.select_spell_family("starfall", 1)
	arena._update()
	arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
	arena._send_answer(str(duel._answer_value))
	if _capture:
		await _frame_at(0.27, "meteor-flight")
		await _frame_at(0.41, "meteor-impact")
	await _wait_playback(arena)
	_check(arena._shown_events.any(func(e: Dictionary) -> bool: return e["kind"] == "starfall"), "arena plays the multi-hit cast")
	arena.queue_free()
	await process_frame

func _wait_playback(arena: Control) -> void:
	var deadline := Time.get_ticks_msec() + 12000
	while arena.get("_playing") and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not arena.get("_playing"), "playback returns control before the timeout")

func _frame_at(seconds: float, title: String) -> void:
	await create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var filename := "/tmp/krpg-knowledge-%s.png" % title
	_check(root.get_texture().get_image().save_png(filename) == OK, "saved " + filename)

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
