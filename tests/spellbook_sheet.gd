extends SceneTree

const Folio = preload("res://game/ui/character_sheet.gd")

var _checks := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(420, 840)
	var sheet := Folio.new()
	sheet.theme = DungeonStyle.make_theme()
	root.add_child(sheet)
	var player := PlayerState.new(GameBalance.new())
	player.knowledge.set_energy(Knowledge.MATH, 1, player.intellect)
	var initial := player.knowledge.encode()
	sheet.present(player, "Проверка книги")
	await _frames()
	var book_tab := _named(sheet, "SpellbookTab") as Button
	_check(book_tab != null and book_tab.is_visible_in_tree() and book_tab.text == "Заклинания", "fourth tab is visible")
	if book_tab == null:
		quit(1)
		return
	_click(book_tab)
	await _frames()
	_check(book_tab.button_pressed and _named(sheet, "SpellbookResults") != null, "book opens from folio UI")
	for id in ["force", "starfall", "heal"]:
		_check(_named(sheet, "SpellFamily_" + id) != null, "known spell family %s" % id)
	# A physical viewport swipe that starts on a tier card must move the
	# scroll, not select that tier. A short release on the same card selects.
	var force_two := _named(sheet, "SpellTierTab_force_2") as Control
	var scroll := sheet._scroll as ScrollContainer
	if force_two != null:
		var point := force_two.get_global_transform_with_canvas() * (force_two.size * 0.5)
		_check(scroll.get_global_rect().has_point(point), "tier card is a visible touch target")
		_touch(point, true)
		var travel := Vector2(0, -68)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = point + travel
		drag.relative = travel
		root.push_input(drag, true)
		_touch(point + travel, false)
		await _frames()
		_check(scroll.scroll_vertical >= 60 and _named(sheet, "SpellTier_force_1") != null
			and _named(sheet, "SpellTier_force_2") == null, "viewport swipe scrolls without activating the tier")
		scroll.scroll_vertical = 0
		await _frames()
		_touch(point, true)
		_touch(point, false)
		await _frames()
		_check(_named(sheet, "SpellTier_force_2") != null, "short touchscreen tap changes the selected tier")
	var school := _named(sheet, "SpellSchoolFilter") as OptionButton
	_check(school != null and school.item_count == 2 and school.get_item_metadata(1) == Knowledge.MATH,
		"only used schools are offered")
	if school != null:
		school.select(1)
		school.item_selected.emit(1)
	_check(_named(sheet, "SpellFamily_force") != null and _named(sheet, "SpellFamily_heal") != null,
		"math filter keeps math spells")

	var filter := _named(sheet, "SpellFilter_defense") as Button
	if filter != null:
		filter.pressed.emit()
	await _frames()
	_check(filter != null and filter.button_pressed and _named(sheet, "SpellFamily_heal") != null
		and _named(sheet, "SpellFamily_force") == null and _named(sheet, "SpellFamily_starfall") == null,
		"defense only shows healing")
	_check(_named(sheet, "SpellFilter_support") == null, "unused category is absent")
	_check(player.knowledge.encode() == initial, "reading and filtering the book do not spend resources")

	var attack := _named(sheet, "SpellFilter_attack") as Button
	if attack != null:
		attack.pressed.emit()
	await _frames()
	_check(_named(sheet, "SpellFamily_starfall") != null and _named(sheet, "SpellFamily_force") != null
		and _named(sheet, "SpellFamily_heal") == null, "attack filter shows both attacks")
	var force_three := _named(sheet, "SpellTierTab_force_3") as Button
	if force_three != null:
		force_three.pressed.emit()
	await _frames()
	var detail := _named(sheet, "SpellTier_force_3")
	var copied := _labels(detail)
	_check(detail != null and copied.contains("ранг") and copied.contains("рекомендовано")
		and copied.contains("цена") and copied.contains("запас 1") and copied.contains("Не хватает маны"),
		"third tier shows comparison against the live rank and mana pool")
	var quick := _named(sheet, "SpellQuick_force_3") as Button
	if quick != null:
		quick.pressed.emit()
	_check(quick != null and player.knowledge.quick_spell_id == "force" and player.knowledge.quick_spell_tier == 3,
		"higher recommendation does not block choosing a tier for the quick slot")
	_check(player.knowledge.energy(Knowledge.MATH, player.intellect) == 1, "setting the quick slot does not pay the cast cost")
	root.size = Vector2i(320, 640)
	await _frames()
	_check(root.get_visible_rect().encloses(book_tab.get_global_rect()), "fourth tab reachable on a narrow portrait viewport")
	root.size = Vector2i(840, 420)
	await _frames()
	_check(root.get_visible_rect().encloses(book_tab.get_global_rect()), "fourth tab reachable in landscape")
	sheet.dismiss()
	sheet.present(player, "Проверка книги", Folio.SPELL_TAB)
	await _frames()
	_check(book_tab.button_pressed and _named(sheet, "SpellTier_force_3") != null,
		"direct book opening restores the chosen quick-slot tier")
	print("SPELLBOOK_SHEET: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)

func _named(parent: Node, child_name: String) -> Node:
	return parent.find_child(child_name, true, false)

func _labels(parent: Node) -> String:
	if parent == null:
		return ""
	var summary: String = (parent as Label).text if parent is Label else ""
	for child in parent.get_children():
		summary += "\n" + _labels(child)
	return summary

func _frames() -> void:
	for i in range(3):
		await process_frame

func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.pressed = pressed
		root.push_input(event, true)

func _touch(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(why)
