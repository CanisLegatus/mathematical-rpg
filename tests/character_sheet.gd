extends SceneTree

var _failures := 0
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(420, 840)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames()
	game._seed_input.text = "70"
	game._start(false)
	await _frames()
	var p: PlayerState = game._turns.world.player
	p.level = 3
	p.experience = 7
	p.experience_target = 25
	p.wound_hp = 5
	p.hp = p.recoverable_hp() - 3
	p.stamina_spent = 2
	p.knowledge.learn(Knowledge.MATH, 18, p.intellect)
	p.knowledge.set_energy(Knowledge.MATH, 4, p.intellect)
	p.knowledge.lock_mana(Knowledge.MATH, p.intellect)
	p.knowledge.spend_concentration()
	for i in range(5):
		p.knowledge.train_skill("strike")
	var saved := p.knowledge.encode()
	var start := p.cell
	_click(game._hud_chip)
	await _frames()
	var sheet: Control = game._stats_panel
	_check(sheet.visible, "field HUD opens sheet by real UI input")
	_check(not game._field_footer.visible, "field controls are hidden")
	_check(_label(sheet, "CharacterLevel") == "Уровень 3", "current character level")
	var xp := _bar(sheet, "CharacterXP")
	_check(xp != null and int(xp.value) == 7 and int(xp.max_value) == 25, "XP into next character level")
	var health := _bar(sheet, "CharacterHealth")
	_check(health != null and health.value == p.hp and health.max_value == p.max_hp and health.get("_effective") == p.recoverable_hp(), "injury-locked health cap")
	var stamina := _bar(sheet, "CharacterStamina")
	_check(stamina != null and stamina.value == p.field_stamina() and stamina.max_value == p.field_stamina_max(), "live stamina")
	var mana := _bar(sheet, "CharacterMana")
	_check(mana != null and mana.value == 4 and mana.max_value == p.knowledge.total_capacity(Knowledge.MATH, p.intellect)
		and mana.get("_effective") == p.knowledge.capacity(Knowledge.MATH, p.intellect), "live math mana with a locked section")	
	var focus := _bar(sheet, "CharacterFocus")
	_check(focus != null and int(focus.value) == 1 and int(focus.max_value) == 2, "focus shown as its own resource")
	_click(sheet.find_child("SkillsTab", true, false))
	await _frames()
	_check(_label(sheet, "Skill_strike") == "5" and _label(sheet, "Skill_block") == "0", "trained and unused skill counts")
	_click(sheet.find_child("KnowledgeTab", true, false))
	await _frames()
	var school_xp := _bar(sheet, "MathXP")
	_check(_label(sheet, "MathRank") == "2" and school_xp != null and school_xp.value == 6 and school_xp.max_value == 36, "rank and per-rank mastery bar")
	_check(p.knowledge.encode() == saved and p.cell == start, "reading the folio doesn't change progression or movement")
	_press(KEY_SPACE)
	_check(sheet.visible and p.cell == start, "field keyboard shortcuts do not dismiss the sheet")
	root.size = Vector2i(840, 420)
	await _frames()
	var close := sheet.find_child("CloseCharacterSheet", true, false) as Control
	_check(root.get_visible_rect().encloses(close.get_global_rect()), "close stays reachable in landscape")
	_click(close)
	_check(not sheet.visible and game._field_footer.visible, "close returns to the field")
	p.experience = 9
	_press(KEY_C)
	await _frames()
	xp = _bar(sheet, "CharacterXP")
	_check(sheet.visible and xp != null and xp.value == 9, "desktop shortcut reopens with current XP")
	_press(KEY_ESCAPE)
	_check(not sheet.visible, "Escape closes sheet")
	for rank in range(1, Knowledge.MAX_RANK + 1):
		var book := Knowledge.new()
		book.points[Knowledge.MATH] = Knowledge.points_for_rank(rank)
		_check(book.rank(Knowledge.MATH) == rank, "display cutoff matches school rank %d" % rank)
	print("CHARACTER_SHEET: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _frames() -> void:
	for i in range(3):
		await process_frame

func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for state in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = position
		click.pressed = state
		root.push_input(click, true)

func _press(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = true
	root.push_input(event, true)

func _bar(host: Control, name: String) -> ProgressBar:
	return host.find_child(name, true, false) as ProgressBar

func _label(host: Control, name: String) -> String:
	var label := host.find_child(name, true, false) as Label
	return label.text if label != null else ""

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
