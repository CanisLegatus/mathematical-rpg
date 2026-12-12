extends SceneTree
## Exercise real arena playback, not an isolated asset selector. The proof
## capture uses the same scene graph and sounds with Godot Movie Maker.

const BALANCE = preload("res://data/balance.tres")
var _checks := 0
var _fails := 0
var _capture := OS.get_cmdline_user_args().has("--capture")


func _initialize() -> void:
	_run.call_deferred()


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_fails += 1
		push_error(label)


func _foe(role: String, tile: Vector2i) -> EnemyState:
	var foe := EnemyState.new(OutpostCombat.profile_for(role), tile, 1, false, BALANCE)
	foe.max_hp = 180
	foe.hp = 180
	return foe


func _run() -> void:
	root.size = Vector2i(420, 840)
	var ambient := root.get_node_or_null("AmbientMusic")
	if ambient != null:
		ambient.process_mode = Node.PROCESS_MODE_DISABLED
		for child in ambient.get_children():
			if child is AudioStreamPlayer:
				child.stop()
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	var player := PlayerState.new(BALANCE)
	player.max_hp = 200
	player.hp = 200
	var enemies: Array[EnemyState] = [_foe("guard", Vector2i(5, 6)), _foe("guard", Vector2i(6, 6))]
	var allies: Array[BattleAlly] = [OutpostCombat.as_ally(_foe("captain", Vector2i(3, 5))),
		OutpostCombat.as_ally(_foe("guard", Vector2i(3, 6)))]
	var duel := ShieldSkeletonDuel.new(player, _foe("captain", Vector2i(5, 5)), 12, 1, 2, 1, enemies, allies)
	arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	arena._deadline_ms = -1
	if _capture:
		await create_timer(0.52).timeout
	await _observe_sweep(arena, duel, 0)
	if _capture:
		await create_timer(0.50).timeout
	await _observe_sweep(arena, duel, BattleInitiative.friendly_slot(0))
	if _capture:
		await create_timer(0.72).timeout
	duel.last_exchange.clear()
	var fx := arena._knowledge_fx
	var impacts: Array[int] = []
	var played_impact_audio: Array[bool] = []
	var sampled_air := [false]
	fx.meteor_impact.connect(func(index: int, _at: Vector2) -> void:
		impacts.append(index)
		played_impact_audio.append(fx._last_impact_audio >= KnowledgeSpellFX.METEOR_FIRST_CONTACT - 0.0001)
	)
	var notes: Array[String] = []
	if _capture:
		# Trigger cast via its regular action and answer controls for footage.
		duel.select_spell_family("starfall", 1)
		arena._update()
		arena._buttons[ProfessorDuel.Action.CAST].pressed.emit()
		await create_timer(0.28).timeout
		arena._send_answer(str(duel._answer_value))
	else:
		duel._apply_starfall(21, notes)
		arena._present_exchange()
	var frames := 0
	while arena._playing and frames < 4500:
		await process_frame
		frames += 1
		if fx._descent_sound.playing and impacts.is_empty():
			sampled_air[0] = true
	_check(sampled_air[0], "Audible descent queued before the first meteor impact")
	_check(impacts.size() == 3 and played_impact_audio.all(func(played: bool) -> bool: return played),
		"Each of three meteors impacts; the impact mixer starts on the first landing")
	_check(not arena._playing and not fx._descent_sound.playing and fx._impact_sounds.all(func(voice: AudioStreamPlayer) -> bool: return not voice.playing),
		"Combat unlocks and no meteor voice survives the cast")
	if _capture:
		await create_timer(0.75).timeout
	arena.queue_free()
	await process_frame
	print("CAPTAIN_STARFALL_FEEDBACK: %d checks, %d failures" % [_checks, _fails])
	quit(1 if _fails else 0)


func _observe_sweep(arena: ProfessorArena, duel: ShieldSkeletonDuel, source: int) -> void:
	var rig: Control = arena._rigs[source] if source >= 0 else arena._friendly_rigs[BattleInitiative.friendly_index(source)]
	var home := rig.position
	var expects := 3
	var first_hp: int = duel._slot_hp(BattleInitiative.PLAYER if source >= 0 else 0)
	var impact := [0, -1]
	rig.impact.connect(func(state: StringName) -> void:
		if state == &"sweep":
			impact[0] += 1
			impact[1] = OutpostCombatArt.frame_at(rig._state, rig._time, 0.0) if source >= 0 else rig._neutral_frame()
	)
	duel.last_exchange.clear()
	var notes: Array[String] = []
	duel._captain_turn(source, 2, notes)
	_check(duel.last_exchange.size() == expects and duel.last_exchange[0].first and duel.last_exchange.back().last,
		"Single Captain action still emits all three target results")
	arena._present_exchange()
	var poses := {}
	var moved := false
	var frames := 0
	while arena._playing and frames < 2200:
		await process_frame
		frames += 1
		if rig._state == &"sweep":
			var cel: int = OutpostCombatArt.frame_at(rig._state, rig._time, 0.0) if source >= 0 else rig._neutral_frame()
			poses[cel] = true
		if rig.position.distance_to(home) > 5.0 and rig._state == &"sweep":
			moved = true
	_check(impact == [1, 29] and poses.size() >= 5 and moved,
		"Source %d shows the drawn sweep cycle, stepping and one exact full-extension contact" % source)
	_check(rig._state == &"idle" and not arena._playing, "Captain recovers to idle and input returns")
	_check(first_hp >= duel._slot_hp(BattleInitiative.PLAYER if source >= 0 else 0),
		"Damage applied on the proper side")
