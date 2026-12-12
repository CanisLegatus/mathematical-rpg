extends SceneTree

const BALANCE := preload("res://data/balance.tres")
const SKELETON := preload("res://data/skeleton.tres")
var _errors := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(420, 840)
	root.content_scale_size = Vector2i.ZERO
	var arena := ProfessorArena.new()
	root.add_child(arena)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for view: Vector2i in [Vector2i(360, 720), Vector2i(420, 840), Vector2i(888, 444)]:
		root.size = view
		await process_frame
		for count in [1, 3, 6, 10, 15]:
			var hero := PlayerState.new(BALANCE)
			var allies: Array[BattleAlly] = []
			for i in count:
				var profile := OutpostCombat.profile_for(["captain", "guard", "citizen", "merchant_magic"][i % 4])
				var actor := EnemyState.new(profile, Vector2i(5 + i, 8), 1, false, BALANCE)
				var ally := OutpostCombat.as_ally(actor)
				ally.hp -= i
				allies.append(ally)
			var opponents: Array[EnemyState] = []
			for i in 10:
				opponents.append(EnemyState.new(SKELETON, Vector2i(5 + i, 9), 1, false, BALANCE))
			var first: EnemyState = opponents.pop_front()
			var duel := ShieldSkeletonDuel.new(hero, first, 42, 1, 2, 1, opponents, allies)
			duel.begin_initiative(&"player")
			arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
			await process_frame
			await process_frame
			var scene_rect := Rect2(Vector2.ZERO, arena._stage.size)
			var hero_rect := Rect2(arena._hero.position, arena._hero.size)
			var standing := 0
			_check(arena._friendly_strip.get_minimum_size().y < 62.0, "Roster stays compact on " + str(view))
			for i in count:
				var rig := arena._friendly_rigs[i]
				var rect := Rect2(rig.position, rig.size)
				var meter := arena._friendly_life[i]
				standing += int(rig.visible)
				_check(rect.size.y >= arena._hero.size.y * (0.30 if count > 4 else 0.37)
					and scene_rect.encloses(rect)
					and rect.end.y >= scene_rect.size.y * 0.60 and rect.end.y <= hero_rect.end.y + 1,
					"Readable character in a shallow ground rank " + str([view, count, i]))
				_check(scene_rect.has_point(arena._friendly_point(i)) and scene_rect.has_point(arena._spell_feet(BattleInitiative.friendly_slot(i))),
					"Combat and healing anchors stay in bounds")
				_check(meter.visible == (count > 2 and rig.visible) and int(meter.value) == allies[i].hp,
					"Formation keeps individual HP, even for reserves")
			_check(standing == mini(count, AllyFormation.cohort_count(count) * 2),
				"Every small-party actor visible; maximal groups show two figures per cohort")
			if count > 6:
				_check(arena._friendly_cohort_tags.all(func(chip: Label) -> bool: return chip.visible and chip.text.begins_with("×")),
					"Every condensed cohort displays its full size")
			arena._set_crowd_focus(0, count - 1)
			_check(arena._friendly_rigs[count - 1].visible and arena._friendly_rigs[count - 1].material == null
				and arena._friendly_rigs[count - 1].z_index == 5,
				"Acting ally visibly takes their cohort's front position")
			if count > 1:
				_check(arena._friendly_rigs[0].material != null, "Spectator treatment preserves identification")
			if count > 6:
				arena._set_crowd_focus(0, count - 1, count - 4)
				_check(arena._friendly_rigs[count - 1].visible and arena._friendly_rigs[count - 4].visible,
					"Two relevant reserve actors can both appear during the same event")
			arena._set_crowd_focus()
			var target_slot := BattleInitiative.friendly_slot(count - 1)
			_check(duel.healing_targets().any(func(row: Dictionary) -> bool: return row["slot"] == target_slot),
				"Last ally remains available for targeted healing")
			if args.has("capture") and count in [3, 6, 15] and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("/tmp/allied-formation-%s-%s.png" % [view.x, count])
			if count == 15:
				_check(duel.select_spell_family("heal", 1, true), "Equip healing in the maximal party fixture")
				(arena._buttons[ProfessorDuel.Action.CAST] as Button).pressed.emit()
				var picked := -1
				for i in arena._heal_rows.size():
					if arena._heal_rows[i]["slot"] == target_slot:
						picked = i
						break
				_check(picked >= 0 and arena._heal_menu.item_count > picked and duel.phase == ProfessorDuel.Phase.CHOOSE,
					"Cast opens the real target list, with an entry for the last ally")
				if picked >= 0:
					arena._heal_menu.id_pressed.emit(picked)
					_check(duel.phase == ProfessorDuel.Phase.QUESTION and duel._cast_target == target_slot,
						"Select the last ally and begin casting on the intended slot")
				arena._heal_menu.hide()
	arena.queue_free()
	await process_frame
	print("ALLIED_FORMATION: %d checks, %d failures" % [_checks, _errors])
	quit(int(_errors > 0))
