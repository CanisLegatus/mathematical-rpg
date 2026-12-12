extends SceneTree
## Drive the production arena buttons and wait for its real animation signals,
## projectile nodes, props and impact particles rather than merely reading the
## combat model. Use -- wide on the same suite for landscape coverage.

const RULES = preload("res://data/balance.tres")
const RAT = preload("res://data/outpost_rat.tres")
const JESTER = preload("res://data/outpost_jester.tres")
const PRIEST = preload("res://data/outpost_priest.tres")
const DROWNED = preload("res://data/outpost_drowned.tres")
const SHIELD = preload("res://data/skeleton.tres")

var _checks := 0
var _errors := 0
var _arena: ProfessorArena


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(message)


func _run() -> void:
	var wide := OS.get_cmdline_user_args().has("wide")
	root.size = Vector2i(888, 444) if wide else Vector2i(444, 888)
	_arena = ProfessorArena.new()
	_arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_arena)
	await process_frame
	await _test_mixed_layout()
	await _test_rat()
	await _test_jester()
	await _test_ritual()
	await _test_grab()
	await _test_slam_particles()
	await _test_powerful_reactions()
	_arena.queue_free()
	await process_frame
	print("OUTPOST_FOE_COMBAT_UI_OK: %d checks, %d failures (%s)" % [
		_checks, _errors, "landscape" if wide else "portrait"])
	quit(1 if _errors else 0)


func _spawn(profile: EnemyProfile) -> EnemyState:
	return EnemyState.new(profile, Vector2i.RIGHT, 1, false, RULES)


func _new_fight(profile: EnemyProfile, seed_value: int, others: Array[EnemyState] = [], target_hp := 0) -> ShieldSkeletonDuel:
	var player := PlayerState.new(RULES)
	player.max_hp = 180
	player.hp = 180
	var target := _spawn(profile)
	if target_hp > 0:
		target.hp = target_hp
		target.max_hp = target_hp
	var duel := ShieldSkeletonDuel.new(player, target, seed_value, 1, 2, 1, others)
	duel.begin_initiative(&"player")
	_arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	return duel


func _press(action: int) -> bool:
	if not _arena._active_choice():
		return false
	var button: Button
	if action == ProfessorDuel.Action.CAST:
		_arena._engraved._magic_tab.pressed.emit()
		_arena._engraved._set_category(EngravedCombatHUD.spell_category(_arena._duel.spell_family))
		button = _arena._engraved._confirm
	else:
		_arena._engraved._battle_tab.pressed.emit()
		button = _arena._buttons[action]
	if not button.is_visible_in_tree() or button.disabled:
		return false
	button.pressed.emit()
	return true


func _wait_playback(timeout_ms := 14000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while _arena._playing and Time.get_ticks_msec() < deadline:
		await process_frame
	return not _arena._playing


func _test_mixed_layout() -> void:
	var duel := _new_fight(DROWNED, 1, [_spawn(PRIEST), _spawn(RAT), _spawn(JESTER)])
	await process_frame
	await process_frame
	var ready := true
	for slot in range(duel.opponents.size()):
		var rig := _arena._rigs[slot] as OutpostFoeAnimator
		ready = ready and rig != null and rig.is_visible_in_tree() and rig.kind == duel.opponents[slot].profile.kind \
			and rig._catalog.has("idle") and rig._catalog.has("strike") \
			and rig._catalog["idle"] != rig._catalog["strike"] and rig.get_rect().size.x > 0
	_check(ready, "All four roles really have distinct drawn arena cels and visible rig footprints")
	_check(_arena._rigs[0].size.y > _arena._rigs[2].size.y and _arena._rigs[0].size.x > _arena._rigs[2].size.x,
		"The actual Drowned control is large, the rat control small")
	var stack := _arena._stack_of(3)
	var marker := _arena._stack_markers[stack]
	_check(marker.is_visible_in_tree() and _arena._stack_members(stack).size() == 2,
		"The live four-enemy arena exposes the second target stack")
	_stage_tap(marker.position + marker.size * 0.5)
	await create_timer(0.28).timeout
	var jester := _arena._rigs[3]
	_stage_tap(jester.position + Vector2(jester.pose_origin().x, jester.size.y * 0.52))
	_check(duel.selected_slot == 3 and _arena._skeleton == jester
		and (_arena._right["name"] as Label).text.contains(JESTER.title),
		"Tapping the stack and then the jester picks the correct target and name, not a shield dummy")


func _stage_tap(world_point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.position = world_point * _arena._scene.scale + _arena._scene.position
	event.pressed = true
	_arena._stage.gui_input.emit(event)


func _test_rat() -> void:
	var duel := _new_fight(RAT, 70)
	await process_frame
	var rig := _arena._rigs[0] as OutpostFoeAnimator
	var flashes: Array[StringName] = []
	rig.impact.connect(func(kind: StringName) -> void: flashes.append(kind))
	_check(_press(ProfessorDuel.Action.BLOCK), "Can choose defense against a rat using the real button")
	_check(await _wait_playback(), "Quick rat playback completes")
	_check(&"bite" in flashes and _arena._shown_events.any(func(e: Dictionary) -> bool: return e["kind"] == "bite"),
		"The drawn rat clip emits an actual contact callback and bite gets presented")
	_check(duel.player_hp > 0 and not _arena._buttons[ProfessorDuel.Action.BLOCK].disabled,
		"Fast rat cues return input promptly instead of stranding the player")


func _test_jester() -> void:
	var duel := _new_fight(JESTER, 22)
	await process_frame
	var real_arm := false
	var arm_travel := false
	var points: Array[Vector2] = []
	_check(_press(ProfessorDuel.Action.BLOCK), "Jester first move starts through real arena control")
	var deadline := Time.get_ticks_msec() + 12000
	while _arena._playing and Time.get_ticks_msec() < deadline:
		var arm: OutpostArmProp = _arena._fallen_arms.get(0)
		if is_instance_valid(arm):
			real_arm = true
			points.append(arm.position)
			arm_travel = arm_travel or arm.position.distance_to(points[0]) > 25.0
		await process_frame
	_check(real_arm and arm_travel and not _arena._playing and _arena._fallen_arms.is_empty(),
		"Jester animates a separate moving hand prop and retrieves it rather than leaving visual debris")
	_check(_press(ProfessorDuel.Action.BLOCK) and await _wait_playback(), "Second real turn launches mud")
	_check(duel.phase == ProfessorDuel.Phase.REACTION and _arena._question_box.is_visible_in_tree()
		and _arena._incoming.get("spell_style") == "mud" and _arena._projectile.visible,
		"Incoming mud has a visible orbit, mud style, and playable timed reaction")
	_arena._answer.text = str(duel._answer_value)
	_arena._send.pressed.emit()
	_check(await _wait_playback(), "Returning the mud orbit completes")
	_check(_arena._shown_events.any(func(e: Dictionary) -> bool:
		return e.get("spell_style") == "mud" and e.get("outcome") == "reflect"),
		"Fast answer visibly returns the actual mud, not a replacement power effect")


func _test_ritual() -> void:
	var duel := _new_fight(PRIEST, 79, [_spawn(SHIELD)])
	await process_frame
	_arena._target_buttons[1].pressed.emit()
	_check(_press(ProfessorDuel.Action.CAST), "Can cast on one target while the priest watches")
	_arena._answer.text = str(duel._answer_value)
	_arena._send.pressed.emit()
	_check(await _wait_playback(), "Visible spell defeat animation completes")
	_check(duel.hp_at(1) == 0 and _arena._slot_hp[1] == 0 and _arena._target_buttons[1].disabled,
		"Dead target is removed from the live arena roster before the ritual")
	for i in range(4):
		if _arena._shown_events.any(func(e: Dictionary) -> bool: return e["kind"] == "raise"):
			break
		if not _press(ProfessorDuel.Action.BLOCK) or not await _wait_playback():
			break
	var prepare := _arena._shown_events.find_custom(func(e: Dictionary) -> bool: return e["kind"] == "raise_prepare")
	var revived := _arena._shown_events.find_custom(func(e: Dictionary) -> bool: return e["kind"] == "raise")
	_check(prepare >= 0 and revived > prepare and _arena._shown_events[prepare]["turn_index"] < _arena._shown_events[revived]["turn_index"],
		"Ritual warning plays before the separately scheduled resurrection")
	_check(_arena._rigs[1].is_visible_in_tree() and _arena._slot_hp[1] == duel.opponents[1].max_hp
		and not _arena._target_buttons[1].disabled, "Risen body is drawn, fully healed and selectable again")


func _test_grab() -> void:
	var duel := _new_fight(DROWNED, 1)
	await process_frame
	for i in range(7):
		if duel.player_grabbed():
			break
		if not _press(ProfessorDuel.Action.STRIKE) or not await _wait_playback():
			break
	var guard: Button = _arena._buttons[ProfessorDuel.Action.BLOCK]
	_check(duel.player_grabbed() and "вырваться" in guard.text.to_lower() and not guard.disabled,
		"Active Drowned grab exposes the actual stamina escape button")
	_check(_press(ProfessorDuel.Action.BLOCK) and await _wait_playback(), "Escape plays in the live arena")
	_check(not duel.player_grabbed() and _arena._shown_events.any(func(e: Dictionary) -> bool:
		return e["kind"] == "break_grab"), "Escape removes the visible grip and returns normal combat")


func _test_slam_particles() -> void:
	var duel := _new_fight(DROWNED, 1)
	await process_frame
	for i in range(7):
		if duel.player_grabbed():
			break
		if not _press(ProfessorDuel.Action.STRIKE) or not await _wait_playback():
			break
	_check(duel.player_grabbed(), "Can reach live grab and choose not to escape")
	var blood_seen := false
	var dust_seen := false
	var body_moved := false
	var impact_seen := false
	var rig := _arena._rigs[0]
	var impacts: Array[StringName] = []
	rig.impact.connect(func(kind: StringName) -> void: impacts.append(kind))
	for i in range(3):
		if not _press(ProfessorDuel.Action.STRIKE):
			break
		var deadline := Time.get_ticks_msec() + 5500
		while _arena._playing and Time.get_ticks_msec() < deadline:
			for contact in _arena._accents._contacts:
				if contact.kind == &"blood" and not contact.motes.is_empty():
					blood_seen = true
				if contact.kind == &"dust" and not contact.motes.is_empty():
					dust_seen = true
			body_moved = body_moved or rig.position.distance_to(_arena._rig_homes[0]) > 18.0
			impact_seen = impact_seen or (_arena._kick_power > 0.70 and _arena._angle_age < 0.18)
			await process_frame
		if _arena._shown_events.any(func(e: Dictionary) -> bool: return e["kind"] == "slam"):
			break
	_check(&"slam" in impacts and body_moved and blood_seen and dust_seen and impact_seen and duel.wound_hp > 0,
		"Living slam traverses the floor, hits by drawn clip callback and emits blood, dust and camera kick")

func _test_powerful_reactions() -> void:
	var duel := _new_fight(RAT, 70, [], 90)
	await process_frame
	var rig := _arena._rigs[0] as OutpostFoeAnimator
	var light := false
	var airborne := false
	for i in range(3):
		if not _press(ProfessorDuel.Action.STRIKE):
			break
		var deadline := Time.get_ticks_msec() + 4500
		while _arena._playing and Time.get_ticks_msec() < deadline:
			light = light or rig._state == &"hurt"
			airborne = airborne or rig._reaction_lift > 0.0
			await process_frame
		if light:
			break
	_check(light and not airborne, "Ordinary strike uses a light pose without launching the rat")
	duel.select_spell(3)
	_check(_press(ProfessorDuel.Action.CAST), "Rat's arena accepts a high-tier force spell above 35%")
	if duel.phase != ProfessorDuel.Phase.QUESTION:
		return
	_arena._answer.text = str(duel._answer_value)
	_arena._send.pressed.emit()
	var reach := 0.0
	var max_height := 0.0
	var wall_hit := false
	var max_tilt := 0.0
	var end := Time.get_ticks_msec() + 6000
	while _arena._playing and Time.get_ticks_msec() < end:
		reach = maxf(reach, absf(rig.position.x - _arena._rig_homes[0].x))
		max_height = maxf(max_height, rig._reaction_lift)
		max_tilt = maxf(max_tilt, absf(rig._reaction_angle))
		for item in _arena._accents._contacts:
			if item.kind == &"wall_hit":
				wall_hit = absf(item.point.x - _arena._stage.size.x * 0.945) < 1.0 and item.motes.size() > 0
		await process_frame
	_check(not _arena._playing and reach > 20.0 and max_height > 19.0 and max_tilt > 1.3 and wall_hit,
		"Force sends this rat spinning into the bounded wall, with a second particle impact and recovery")

	duel = _new_fight(DROWNED, 70, [], 75)
	await process_frame
	duel.select_spell(3)
	rig = _arena._rigs[0] as OutpostFoeAnimator
	_check(_press(ProfessorDuel.Action.CAST), "Drowned can take the same real force cast as the rat")
	if duel.phase != ProfessorDuel.Phase.QUESTION:
		return
	_arena._answer.text = str(duel._answer_value)
	_arena._send.pressed.emit()
	var planted := true
	var grip := false
	var skid := 0.0
	end = Time.get_ticks_msec() + 10000
	while _arena._playing and Time.get_ticks_msec() < end:
		if rig._state == &"heavy_hurt":
			skid = maxf(skid, absf(rig.position.x - _arena._rig_homes[0].x))
			grip = grip or rig._visible_frame == "heavy_hit"
			planted = planted and absf(rig.position.y - _arena._rig_homes[0].y) < 0.01 and is_zero_approx(rig._reaction_lift)
		await process_frame
	_check(not _arena._playing and skid > 25.0 and planted and grip,
		"The Drowned clutches its abdomen in a new drawn frame and skids back without lifting its feet")
