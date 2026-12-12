extends SceneTree
## Measure the transparent art's visible standing ink, not the outer Control.

const BALANCE = preload("res://data/balance.tres")
const RAT = preload("res://data/outpost_rat.tres")
const DROWNED = preload("res://data/outpost_drowned.tres")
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


func _ink(path: String, size: Vector2i) -> float:
	var art := load(path) as Texture2D
	return float(art.get_image().get_region(Rect2i(Vector2i.ZERO, size)).get_used_rect().size.y)


func _human_ink(rig: Control) -> float:
	var neutral: Texture2D = rig.neutral_art
	var atlas := OutpostCombatArt.motion_for(neutral)
	var px := atlas.get_image().get_region(Rect2i(Vector2i.ZERO, Vector2i(232, 232))).get_used_rect().size.y
	return float(px) * OutpostCombatArt.cel_unit(rig, neutral)


func _foe(role: String, offset: int) -> EnemyState:
	return EnemyState.new(OutpostCombat.profile_for(role), Vector2i(4 + offset, 6), 1, false, BALANCE)


func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(444, 888)
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	var hero := PlayerState.new(BALANCE)
	var hero_px := _ink("res://assets/woodcut/hero/battle_poses.webp", Vector2i(340, 400))
	var mentor_px := _ink("res://assets/woodcut/professor/book.webp", Vector2i(448, 448))
	for view: Vector2i in [Vector2i(360, 720), Vector2i(444, 888), Vector2i(888, 444)]:
		root.size = view
		await process_frame
		arena.present(ProfessorDuel.new(hero, 63))
		await process_frame
		await process_frame
		var wanderer := hero_px * arena._hero.size.y / WoodcutHeroAnimator.FRAME_SIZE.y
		var mentor := mentor_px * arena._professor.pose_unit()
		_check(absf(mentor / wanderer - 1.04) < 0.012, "Sparring: mentor and hero share one visible scale")
		_check(absf(arena._hero.position.y + arena._hero.soles_y()
			- arena._professor.position.y - arena._professor.pose_origin().y) < 1.0, "Sparring: both stand on the same floor")
		var setup := arena._hero.size
		arena._hero.play_pose(&"block", 0.0)
		arena._layout_stage()
		_check(arena._hero.size.is_equal_approx(setup), "Crouched block uses the same canvas scale")
		arena._hero.play_pose(&"cast", 0.0)
		arena._layout_stage()
		_check(arena._hero.size.is_equal_approx(setup), "Cast does not recalculate character stature")
		arena._hero.play_pose(&"idle")
		if _capture and view.x == 444:
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png("/tmp/krpg-013/KRPG-0.10.13-Спарринг.png") == OK, "Save real sparring screenshot")
		var solitary := EnemyState.new(DROWNED, Vector2i(4, 6), 1, false, BALANCE)
		arena.present(ShieldSkeletonDuel.new(hero, solitary, 63))
		await process_frame
		var solo_ratio := arena._rigs[0].size.y / arena._hero.size.y
		for party in [1, 3, 14]:
			var foes: Array[EnemyState] = [_foe("captain", 1), EnemyState.new(RAT, Vector2i(6,6), 1, false, BALANCE),
				EnemyState.new(DROWNED, Vector2i(7,6), 1, false, BALANCE)]
			if party == 14:
				for i in 11:
					foes.append(_foe("guard", i + 4))
			var allies: Array[BattleAlly] = [BattleAlly.new("Жульбэн")]
			for i in range(1, party):
				allies.append(OutpostCombat.as_ally(_foe("guard", i + 40)))
			var squad := ShieldSkeletonDuel.new(hero, _foe("guard", 0), 63, 1, 2, 1, foes, allies)
			arena.present(squad)
			await process_frame
			await process_frame
			wanderer = hero_px * arena._hero.size.y / WoodcutHeroAnimator.FRAME_SIZE.y
			mentor = mentor_px * arena._friendly_rigs[0].pose_unit()
			_check(absf(mentor / wanderer - 1.04) < 0.012, "Group: allied mentor retains sparring height ratio")
			_check(absf(_human_ink(arena._rigs[0]) / wanderer - 1.0) < 0.017, "Guard scale stays relative to hero")
			_check(absf(_human_ink(arena._rigs[1]) / wanderer - 1.12) < 0.017, "Captain remains taller than a guard")
			_check(arena._rigs[2].size.y < arena._rigs[0].size.y
				and absf(arena._rigs[3].size.y / arena._hero.size.y - solo_ratio) < 0.012, "Rat stays small; Drowned stays large without a solo boost")
			if party > 1:
				_check(absf(_human_ink(arena._friendly_rigs[1]) - _human_ink(arena._rigs[0])) < 0.5,
					"Same visible guard size on either side")
	arena.queue_free()
	await process_frame
	print("COMBAT_STATURE: %d checks, %d failures" % [_checks, _fails])
	quit(1 if _fails else 0)
