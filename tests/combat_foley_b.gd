extends SceneTree
## The normal arena animators drive both sound and contact, including a miss.
## With --capture, record the same paths in Movie Maker using Godot's live mix.

const BALANCE = preload("res://data/balance.tres")
var _fails := 0
var _checks := 0
var _capture := OS.get_cmdline_user_args().has("--capture")


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_fails += 1
		push_error(label)


func _run() -> void:
	root.size = Vector2i(420, 840)
	root.content_scale_size = Vector2i.ZERO
	var music := root.get_node_or_null("AmbientMusic")
	if music != null:
		music.process_mode = Node.PROCESS_MODE_DISABLED
		for child in music.get_children():
			if child is AudioStreamPlayer:
				child.stop()
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	var player := PlayerState.new(BALANCE)
	var guard := EnemyState.new(OutpostCombat.profile_for("guard"), Vector2i(12, 8), 1, false, BALANCE)
	var duel := ShieldSkeletonDuel.new(player, guard, 12, 1, 2, 1)
	arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	arena._deadline_ms = -1
	if _capture:
		await create_timer(0.52).timeout
	arena._status.text = "УДАР КУЛАКОМ"
	await arena._play_physical({"actor":"player","kind":"strike","damage":6,"outcome":"hit"})
	var fx := arena._accents
	_check(fx._sound.stream == ProfessorCombatImpact.SOUNDS[&"palm"], "Hero strikes with recorded body sample")
	if _capture:
		await create_timer(0.33).timeout
	var choreography: Array[String] = []
	var contacts: Array[AudioStream] = []
	arena._skeleton.swing_releasing.connect(func(_kind: StringName) -> void:
		choreography.append("swing")
		_check(fx._sound.stream == null and fx._swish_sound.playing, "Swish plays before contact")
	)
	arena._skeleton.impact.connect(func(_kind: StringName) -> void:
		choreography.append("contact")
		contacts.append(fx._sound.stream)
	)
	for outcome in ["hit", "block", "dodge"]:
		fx._sound.stream = null
		await arena._play_skeleton_strike({"actor":"professor","kind":"sword",
			"damage":5 if outcome == "hit" else 0,"outcome":outcome,"target_slot":-1})
		_check(fx._swish_sound.stream == ProfessorCombatImpact.SWISHES[contacts.size() - 1], "Select next recorded swish")
		if _capture:
			await create_timer(0.46 if outcome == "dodge" else 0.29).timeout
	_check(choreography == ["swing", "contact", "swing", "contact", "swing", "contact"],
		"Every strike gives one wind-up and one contact marker")
	_check(contacts.size() == 3 and contacts[0] == ProfessorCombatImpact.SOUNDS[&"blade"]
		and contacts[1] == ProfessorCombatImpact.SOUNDS[&"block"] and contacts[2] == null,
		"Cut, shield and no impact at all on a dodge: %s" % str(contacts.map(func(x: AudioStream) -> String:
			return x.resource_path if x != null else "silent")))
	fx.clear()
	_check(not fx._swish_sound.playing and not fx._sound.playing and fx._swish_index == 0,
		"Closing arena stops and resets foley")
	arena.queue_free()
	await process_frame
	print("COMBAT_FOLEY_B: %d checks, %d failures" % [_checks, _fails])
	quit(1 if _fails else 0)
