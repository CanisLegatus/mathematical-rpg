extends SceneTree

const BALANCE = preload("res://data/balance.tres")
const MOVIE := "/tmp/arena-proof"
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame != null:
		frame.save_png("%s/%s.png" % [MOVIE, name])

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(444, 936)
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	var player := PlayerState.new(BALANCE)
	var skel := EnemyProfile.new()
	skel.kind = EnemyProfile.Kind.SHIELD
	skel.title = "Щитоносец"
	skel.health = 36
	var extras: Array[EnemyState] = []
	for i in 2:
		extras.append(EnemyState.new(skel, Vector2i(5 + i, 5), 1, false, BALANCE))
	var guard := OutpostCombat.as_ally(EnemyState.new(OutpostCombat.profile_for("guard"), Vector2i(3, 5), 1, false, BALANCE))
	guard.hp = 12
	guard.speed = 136
	var scholar := OutpostCombat.as_ally(EnemyState.new(OutpostCombat.profile_for("merchant_magic"), Vector2i(3, 6), 1, false, BALANCE))
	var allies: Array[BattleAlly] = [guard, scholar]
	scholar.speed = 118
	var first := EnemyState.new(skel, Vector2i(4, 5), 1, false, BALANCE)
	first.speed = 128
	extras[0].speed = 109
	extras[1].speed = 96
	var duel := ShieldSkeletonDuel.new(player, first, 517, 1, 2, 1, extras, allies)
	duel.round_number = 3
	duel.begin_initiative(&"player")
	arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	await process_frame
	await _capture("physical")
	var stage_size := arena._stage.size
	var field_positions := [arena._hero.position, arena._friendly_rigs[0].position, arena._rigs[0].position]
	_check(arena._artwork.texture.resource_path == ProfessorArena.SKELETON_BACKDROPS[ProfessorArena.SkeletonBackdrop.HALL]
		and arena._artwork.material == null, "HUD uses the original hall artwork and material")
	var mana := duel.player_calc
	arena._engraved._magic_tab.pressed.emit()
	arena._engraved._categories["heal"].pressed.emit()
	var card := arena._engraved._cards.get_child(0) as Button
	card.pressed.emit()
	var pin := arena._friendly_center(0)
	_check(arena._pick_engraved_heal(pin), "Tap on a live guard selects a healing target")
	_check(arena._healing_slot == BattleInitiative.friendly_slot(0), "Direct map tap uses actual initiative slot")
	_check(duel.player_calc == mana and arena._deadline_ms == -1, "Browsing and targeting costs no mana and starts no clock")
	await process_frame
	await process_frame
	_check(arena._stage.size.is_equal_approx(stage_size), "Tab change keeps the arena at one stable size (%s → %s)" % [str(stage_size), str(arena._stage.size)])
	_check(field_positions == [arena._hero.position, arena._friendly_rigs[0].position, arena._rigs[0].position],
		"Tab change does not move fighters on the field")
	_check(arena._engraved._cards.get_child_count() == 3, "All healing tiers are visible")
	_check(arena._round.text == "03" and arena._turn_rail._cards[0].custom_minimum_size.y > arena._turn_rail._cards[1].custom_minimum_size.y,
		"Round plate and initiative emphasis use live data")
	_check(arena._engraved._confirm.get_theme_font_size("font_size") >= 20, "Selected spell has a display-size cast caption")
	_check(not arena._engraved._dial._active, "No countdown shown while selecting")
	for card_row: Button in arena._engraved._cards.get_children():
		var card_title := card_row.get_child(0).get_child(1).get_child(0) as Label
		var text_width := EngravedArenaStyle.SERIF.get_string_size(card_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			card_title.get_theme_font_size("font_size")).x
		_check(text_width <= card_title.size.x + 1, "Spell name fits without ellipsis")
	arena._engraved._list.pressed.emit()
	_check(arena._roster.visible and arena._roster.get_item_index(100) >= 0, "Inventory remains reachable through the visible List control")
	var bag_requests := [0]
	arena.combat_inventory_requested.connect(func() -> void: bag_requests[0] += 1)
	arena._roster.id_pressed.emit(100)
	arena._roster.hide()
	_check(bag_requests[0] == 1 and arena._deadline_ms == -1, "Roster routes the inventory signal without altering turn state")
	await _capture("magic")
	if OS.get_cmdline_user_args().has("--capture"):
		await create_timer(0.7).timeout
	arena._engraved._confirm.pressed.emit()
	_check(duel.phase == ProfessorDuel.Phase.QUESTION and duel.player_calc == mana - 3 and arena._deadline_ms >= 0, "Cast starts the question and spends mana exactly once")
	_check(duel._spell_target == BattleInitiative.friendly_slot(0), "Chosen guard reached actual combat model")
	await process_frame
	await process_frame
	_check(arena._engraved._dial._active, "Clock starts only for the actual problem")
	await _capture("question")
	if OS.get_cmdline_user_args().has("--capture"):
		await create_timer(0.7).timeout
	arena._answer.text = str(duel._answer_value)
	arena._send.pressed.emit()
	await create_timer(0.62).timeout
	await _capture("impact")
	var until := Time.get_ticks_msec() + 12000
	while arena._playing and Time.get_ticks_msec() < until:
		await process_frame
	_check(arena._shown_events.any(func(event: Dictionary) -> bool: return event["kind"] == "green_whorl" and event["amount"] > 0),
		"Solving the actual problem animates and heals the selected guard")
	_check(arena._deadline_ms == -1, "Clock remains inactive between turns")
	_check(absf(arena._stage.size.y - stage_size.y) < 2.0, "No arena reflow after cast")
	for dimensions: Vector2i in [Vector2i(360, 720), Vector2i(888, 444)]:
		root.size = dimensions
		await process_frame
		await process_frame
		_check(arena._engraved._confirm.get_global_rect().end.x <= dimensions.x + 1,
			"Cast tap target stays inside the viewport")
		_check(arena._actions_panel.get_global_rect().end.y <= dimensions.y + 1
			and arena._stage.get_global_rect().end.x <= dimensions.x + 1, "Control and stage fit %s (%s %s)" % [str(dimensions), str(arena._actions_panel.get_global_rect()), str(arena._stage.get_global_rect())])
	arena.queue_free()
	await process_frame
	print("ENGRAVED_ARENA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
