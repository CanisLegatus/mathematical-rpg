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
	root.size = Vector2i(888, 444) if args.has("wide") else Vector2i(420, 840)
	var arena := ProfessorArena.new()
	root.add_child(arena)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var traveler := PlayerState.new(BALANCE)
	traveler.defense = 99
	var opponents: Array[EnemyState] = []
	for n in range(ShieldSkeletonDuel.MAX_OPPONENTS):
		var profile := SKELETON.duplicate() as EnemyProfile
		profile.combat_speed = 170 if n == ShieldSkeletonDuel.MAX_OPPONENTS - 1 else 100
		var enemy := EnemyState.new(profile, Vector2i(n + 10, 4), 1, false, BALANCE)
		enemy.hp = 30
		enemy.max_hp = 30
		opponents.append(enemy)
	var first: EnemyState = opponents.pop_front()
	var duel := ShieldSkeletonDuel.new(traveler, first, 42, 1, 2, 1, opponents)
	duel.begin_initiative(&"player")
	arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	await process_frame
	_check(arena._rigs.size() == 15 and arena._rigs.all(func(rig: Control) -> bool: return rig.visible),
		"All fifteen drawn opponents have independent actors.")
	_check(not arena._target_row.visible and arena._turn_rail._slots.size() == 7
		and arena._turn_rail._slots[0] == -1, "The compact mobile rail starts with the player's faction icon.")
	for slot in range(ShieldSkeletonDuel.MAX_OPPONENTS):
		var rig := arena._rigs[slot]
		var ground := rig.position + rig.pose_origin()
		_check(Rect2(Vector2.ZERO, arena._stage.size).has_point(ground),
			"Everyone fits in the arena without hiding at an offscreen anchor.")
	var last_stack := arena._stack_of(14)
	_check(last_stack == 4 and arena._stack_markers[last_stack].visible,
		"The fifth stack, including the fifteenth skeleton, has a visible label.")
	var label_node: Label = arena._stack_markers[last_stack]
	_check(arena._stage_target_at(label_node.position + label_node.size * 0.5), "Tap the extra stack.")
	await create_timer(0.25).timeout
	var last: ShieldSkeletonAnimator = arena._rigs[14]
	_check(arena._fan_stack == last_stack and arena._stage_target_at(last.position + last.size * Vector2(0.54, 0.55))
		and duel.selected_slot == 14, "The fifteenth enemy can be picked with the normal touch interaction.")
	await create_timer(0.25).timeout
	arena._pick_target(0)
	var stack := arena._stack_of(1)
	var members := arena._stack_members(stack)
	_check(members.size() == 3, "The first cluster visibly holds three foes.")
	var rig: ShieldSkeletonAnimator = arena._rigs[1]
	var closed_gap := rig.position.distance_to(arena._rigs[2].position)
	var closed_neighbor := arena._rigs[5].position
	if args.has("demo"):
		await create_timer(0.7).timeout
	_check(arena._stage_target_at(rig.position + rig.size * Vector2(0.5, 0.5)), "First tap hits the stack.")
	await create_timer(0.25).timeout
	_check(arena._fan_stack == stack and duel.selected_slot == 0,
		"Opening a cluster does not spend the turn or change targets.")
	_check(rig.position.distance_to(arena._rigs[2].position) > closed_gap * 1.65,
		"The open fan separates the three hitboxes.")
	_check(arena._rigs[5].position.distance_to(closed_neighbor) > 4.0
		and arena._rigs[5].material != null and rig.material == null,
		"Other clusters slide away and soften while the fan is sharp.")
	if args.has("demo"):
		await create_timer(1.0).timeout
	_check(arena._stage_target_at(rig.position + rig.size * Vector2(0.55, 0.52))
		and duel.selected_slot == 1 and arena._fan_stack == -1,
		"Second tap picks the exact intended opponent and closes the fan.")
	await create_timer(0.25).timeout
	arena._stage_target_at(rig.position + rig.size * Vector2(0.55, 0.52))
	_check(arena._fan_stack == stack, "A previously selected cluster can be opened again.")
	await create_timer(0.25).timeout
	_check(arena._stage_target_at(Vector2(5, 5)) and arena._fan_stack == -1 and duel.selected_slot == 1,
		"Tap in empty space collapses the stack without changing targets.")
	await create_timer(0.22).timeout
	(arena._buttons[ProfessorDuel.Action.BLOCK] as Button).pressed.emit()
	var limit := 800
	while arena._playing and arena._active_rig_slot < 0 and limit > 0:
		limit -= 1
		await create_timer(0.02).timeout
	var active := arena._active_rig_slot
	_check(active >= 0 and arena._rigs[active].material == null and arena._hero.material == null
		and arena._rigs[(active + 1) % ShieldSkeletonDuel.MAX_OPPONENTS].material != null,
		"During an enemy action only the attacker and the hero are sharp.")
	_check(active >= 0 and arena._turn_rail._slots[0] == active, "The rail highlights the currently animated attacker.")
	limit = 1100
	while arena._playing and limit > 0:
		limit -= 1
		await create_timer(0.02).timeout
	_check(not arena._playing and arena._active_rig_slot == -1, "The complete speed phase returns to unfiltered targeting.")
	if args.has("demo"):
		root.get_node("AmbientMusic").stop()
		await create_timer(0.2).timeout
	arena.queue_free()
	await process_frame
	if _errors == 0:
		print("CROWD_ARENA_OK: %d checks" % _checks)
	quit(int(_errors > 0))
