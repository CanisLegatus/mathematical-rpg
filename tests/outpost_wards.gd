extends SceneTree

const RULES = preload("res://data/balance.tres")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _foe(role: String) -> EnemyState:
	return EnemyState.new(OutpostCombat.profile_for(role), Vector2i.RIGHT, 1, false, RULES)


func _fight() -> ShieldSkeletonDuel:
	var player := PlayerState.new(RULES)
	player.max_hp = 200
	player.hp = 200
	return ShieldSkeletonDuel.new(player, _foe("captain"), 12, 1, 2, 1, [_foe("guard")],
		[OutpostCombat.as_ally(_foe("captain")), OutpostCombat.as_ally(_foe("guard"))])


func _run() -> void:
	for role in OutpostCombat.ROLES:
		var actor := _foe(role)
		_check(not actor.profile.shatters_on_spell() and OutpostCombat.as_ally(actor).role_id == role,
			"Stable role and recoil for " + role)
	for slot in [-1, -3, 0, 1]:
		for kind in [ShieldSkeletonDuel.Ward.PHYSICAL, ShieldSkeletonDuel.Ward.MAGICAL, ShieldSkeletonDuel.Ward.ABSOLUTE]:
			for magic in [false, true]:
				var duel := _fight()
				var before := duel._slot_hp(slot)
				_check(duel.give_ward(slot, kind), "Can ward every team member")
				_check(duel._damage_slot(slot, 0, magic) == 0 and duel.wards.has(slot), "A miss keeps ward")
				var matching: bool = kind == ShieldSkeletonDuel.Ward.ABSOLUTE or magic == (kind == ShieldSkeletonDuel.Ward.MAGICAL)
				var damage := duel._damage_slot(slot, 3, magic)
				_check(damage == (0 if matching else 3) and duel._slot_hp(slot) == before - damage, "Filter damage once")
				_check(duel.wards.has(slot) != matching, "Only matching attacks remove wards")
				_check(duel._damage_slot(slot, 3, magic) == 3, "Second matching hit succeeds")
	var battle := _fight()
	var notes: Array[String] = []
	battle.give_ward(1, ShieldSkeletonDuel.Ward.MAGICAL)
	battle.give_ward(0, ShieldSkeletonDuel.Ward.PHYSICAL)
	battle._apply_starfall(26, notes)
	_check(battle.last_exchange[0].impacts[1].damage == 0 and battle.last_exchange[0].impacts[0].damage == 26,
		"Starfall checks each target independently")
	var volley: Dictionary = battle.last_exchange[0]
	_check(not volley.impacts[1].powerful and volley.impacts[0].powerful, "No heavy reaction behind a magical ward")
	_check(volley.wards.has(0) and not volley.wards.has(1), "Starfall leaves physical barrier intact")
	var clash := _fight()
	clash.give_ward(0, ShieldSkeletonDuel.Ward.PHYSICAL)
	_check(clash._damage(false, 26) == 0 and not clash._resolved_impact, "Physical ward suppresses heavy strike")
	_check(clash._damage(false, 26) == 26 and clash._resolved_impact, "Next strike is powerful")
	var match_ui := _fight()
	match_ui.begin_initiative(&"player")
	root.size = Vector2i(444, 888)
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	arena.present(match_ui, ProfessorArena.SkeletonBackdrop.HALL)
	Engine.time_scale = 4
	var ward_seen := false
	var sweep_targets := {}
	for i in 4:
		if match_ui.phase != ProfessorDuel.Phase.CHOOSE:
			break
		arena._buttons[ProfessorDuel.Action.BLOCK].pressed.emit()
		var deadline := Time.get_ticks_msec() + 12000
		while arena._playing and Time.get_ticks_msec() < deadline:
			await process_frame
			for rig in [arena._rigs[1], arena._friendly_rigs[1]]:
				var seal: Node = rig.get_node_or_null("WardSeal")
				if seal != null and seal.visible:
					ward_seen = true
		_check(not arena._playing, "No stalled playback")
		for entry in match_ui.last_exchange:
			if entry.kind == "ward":
				_check(entry.source_slot != entry.target_slot and entry.source_slot * entry.target_slot >= 0,
					"Captain protects another combatant on same side")
			if entry.kind == "captain_sweep":
				sweep_targets[entry.target_slot] = true
	_check(ward_seen, "Arena plays a ward seal")
	for target in [-1, -3, -4, 0, 1]:
		_check(sweep_targets.has(target), "Both captains sweep every opponent, including %d" % target)
	await create_timer(2.0).timeout
	arena.queue_free()
	await process_frame
	print("OUTPOST_WARDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
