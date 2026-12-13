extends SceneTree
## Drives the released battle HUD via actual viewport touch and mouse events.

const BALANCE = preload("res://data/balance.tres")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _touch(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func _drag(at: Vector2, from: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = at
	event.relative = at - from
	root.push_input(event, true)


func _mouse(at: Vector2, down: bool, emulated := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.device = InputEvent.DEVICE_ID_EMULATION if emulated else 0
	event.pressed = down
	root.push_input(event, true)


func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(444, 936)
	var arena := ProfessorArena.new()
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(arena)
	await process_frame
	var duel := ProfessorDuel.new(PlayerState.new(BALANCE), 294)
	arena.present(duel, ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	arena._engraved._magic_tab.pressed.emit()
	await process_frame
	await process_frame
	var hud: EngravedCombatHUD = arena._engraved
	var scroll := hud._cards.get_parent() as ScrollContainer
	_check(hud._cards.get_child_count() == 6 and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
		"Six damage spell cards overflow the actual released scroll area")
	var selections := [0]
	hud.selected.connect(func(_spell: Dictionary) -> void: selections[0] += 1)
	var start := (hud._cards.get_child(1) as Button).get_global_rect().get_center()
	var finish := start - Vector2(0, 100)
	# Android can also synthesize a click around the native touch sequence.
	_mouse(start, true, true)
	_touch(start, true)
	_drag(finish, start)
	_touch(finish, false)
	_mouse(finish, false, true)
	await process_frame
	_check(scroll.scroll_vertical >= 90 and selections[0] == 0,
		"Touch swipe starting on a damage card scrolls instead of selecting (value %d, selections %d)" % [scroll.scroll_vertical, selections[0]])
	scroll.scroll_vertical = 0
	await process_frame
	start = (hud._cards.get_child(1) as Button).get_global_rect().get_center()
	_mouse(start, true, true)
	_touch(start, true)
	_touch(start + Vector2(2, 1), false)
	_mouse(start, false, true)
	await process_frame
	_check(selections[0] == 1 and duel.spell_tier == 2, "Short touch tap selects exactly one spell despite emulated mouse events")
	start = (hud._cards.get_child(0) as Button).get_global_rect().get_center()
	_mouse(start, true)
	_mouse(start, false)
	await process_frame
	_check(selections[0] == 2 and duel.spell_tier == 1, "Mouse click still selects")
	var focused := hud._cards.get_child(2) as Button
	focused.grab_focus()
	var key := InputEventAction.new()
	key.action = &"ui_accept"
	key.pressed = true
	root.push_input(key)
	key = InputEventAction.new()
	key.action = &"ui_accept"
	key.pressed = false
	root.push_input(key)
	await process_frame
	_check(selections[0] == 3 and duel.spell_tier == 3, "Keyboard activation of the focused card still selects")
	var scroll_rect := scroll.get_global_rect()
	var visible_point := scroll_rect.position + Vector2(26, 34)
	scroll.scroll_vertical = 0
	await process_frame
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = visible_point
	wheel.global_position = visible_point
	wheel.pressed = true
	root.push_input(wheel, true)
	await process_frame
	_check(scroll.scroll_vertical > 0 and selections[0] == 3, "Native wheel scrolling stays available")
	scroll.scroll_vertical = 0
	await process_frame
	visible_point = (hud._cards.get_child(0) as Button).get_global_rect().get_center()
	_touch(visible_point, true)
	_drag(visible_point + Vector2(18, 15), visible_point)
	_drag(visible_point, visible_point + Vector2(18, 15))
	_touch(visible_point, false)
	await process_frame
	_check(scroll.scroll_vertical == 0 and selections[0] == 3, "A swipe at the scroll limit returning to the same card cannot select")
	_check(duel.phase == ProfessorDuel.Phase.CHOOSE and arena._deadline_ms < 0, "Browsing does not spend the turn or start a clock")
	arena.queue_free()
	await process_frame
	print("Combat spell swipe: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
