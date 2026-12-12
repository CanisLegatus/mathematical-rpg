extends SceneTree
## The same captain and guard are placed on either side of the real arena.
## The proof recording lets Godot mix the exact audio submitted by contacts.

const BALANCE = preload("res://data/balance.tres")
const SKELETON = preload("res://data/skeleton.tres")
var _checks := 0
var _fails := 0
var _capture := OS.get_cmdline_user_args().has("--capture")


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_fails += 1
		push_error(label)


func _fighter(role: String, tile: Vector2i) -> EnemyState:
	return EnemyState.new(OutpostCombat.profile_for(role), tile, 1, false, BALANCE)


func _fixture(count: int) -> ShieldSkeletonDuel:
	var player := PlayerState.new(BALANCE)
	var allies: Array[BattleAlly] = []
	var foes: Array[EnemyState] = []
	for i in count:
		var role: String = ["captain", "guard", "baker", "mason"][i % 4]
		var foe := _fighter(role, Vector2i(12 + i, 8))
		var ally := _fighter(role, Vector2i(5 + i, 7))
		foes.append(foe)
		allies.append(OutpostCombat.as_ally(ally))
	var first: EnemyState = foes.pop_front()
	return ShieldSkeletonDuel.new(player, first, 12, 1, 2, 1, foes, allies)


func _run() -> void:
	root.size = Vector2i(420, 840)
	root.content_scale_size = Vector2i.ZERO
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
	if not _capture:
		for view in [Vector2i(360, 720), Vector2i(420, 840), Vector2i(888, 444)]:
			root.size = view
			await process_frame
			for count in [1, 3, 15]:
				var duel := _fixture(count)
				arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
				await process_frame
				await process_frame
				for i in count:
					var left := arena._friendly_rigs[i]
					var right := arena._rigs[i]
					_check(left.size.is_equal_approx(right.size), "Same build on both sides: %s %d/%d" % [view, i, count])
					_check(OutpostCombatArt.paint_extent(left, left.neutral_art).is_equal_approx(
						OutpostCombatArt.paint_extent(right, right.neutral_art)), "Visible size also matches")
				arena._set_crowd_focus(0, count - 1)
				_check(arena._friendly_rigs[count - 1].size.is_equal_approx(arena._rigs[count - 1].size),
					"Promoting a reserve cannot resize the character")
				if count > 1:
					_check(arena._rigs[0].size.y > arena._rigs[1].size.y, "Captain still taller than a guard")
	var demonstration := _fixture(3)
	arena.present(demonstration, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	await process_frame
	arena._deadline_ms = -1
	if _capture:
		await create_timer(0.7).timeout
	var punch := {"actor":"player", "kind":"strike", "damage":6, "outcome":"hit"}
	if _capture:
		arena._play_physical(punch)
		await create_timer(0.23).timeout
	else:
		arena._physical_contact(punch)
	_check(arena._accents._sound.stream == ProfessorCombatImpact.SOUNDS[&"palm"]
		and arena._accents._sound.playing, "Body impact plays in the arena")
	if _capture:
		await create_timer(0.62).timeout
	arena._show_slot(1)
	var sword := {"actor":"professor", "kind":"sword", "damage":5, "outcome":"hit"}
	if _capture:
		await arena._play_skeleton_strike(sword)
		# The rig returns after the one-shot has sounded.
		_check(arena._accents._sound.stream == ProfessorCombatImpact.SOUNDS[&"blade"], "Steel cue from animation")
	else:
		arena._physical_contact(sword)
		_check(arena._accents._sound.stream == ProfessorCombatImpact.SOUNDS[&"blade"]
			and arena._accents._sound.playing, "Steel contact plays a separate sample")
	if _capture:
		await create_timer(0.20).timeout
	arena._physical_contact({"actor":"professor", "kind":"sword", "damage":0, "outcome":"block"})
	_check(arena._accents._sound.stream == ProfessorCombatImpact.SOUNDS[&"block"]
		and arena._accents._sound.playing, "Shield contact plays a separate sample")
	var sources := [ProfessorCombatImpact.SOUNDS[&"palm"], ProfessorCombatImpact.SOUNDS[&"blade"], ProfessorCombatImpact.SOUNDS[&"block"]]
	_check(sources[0] != sources[1] and sources[1] != sources[2] and sources[0] != sources[2]
		and sources.all(func(clip: AudioStream) -> bool: return clip.get_length() < 0.55),
		"Three short recordings with bounded reflections")
	if _capture:
		await create_timer(0.66).timeout
	else:
		var rat_profile := EnemyProfile.new()
		rat_profile.kind = EnemyProfile.Kind.RAT
		var giant_profile := EnemyProfile.new()
		giant_profile.kind = EnemyProfile.Kind.DROWNED
		var rat := EnemyState.new(rat_profile, Vector2i(4, 4), 1, false, BALANCE)
		var giant := EnemyState.new(giant_profile, Vector2i(6, 6), 1, false, BALANCE)
		var duel := ShieldSkeletonDuel.new(PlayerState.new(BALANCE), rat, 12, 1, 2, 1,
			[_fighter("guard", Vector2i(5, 5)), giant])
		arena.present(duel)
		await process_frame
		_check(arena._rigs[0].size.y < arena._rigs[1].size.y and arena._rigs[2].size.y > arena._rigs[1].size.y,
			"Rat and giant retain authored size differences")
	arena.queue_free()
	await process_frame
	print("COMBAT_SCALE_FOLEY: %d checks, %d failures" % [_checks, _fails])
	quit(1 if _fails else 0)
