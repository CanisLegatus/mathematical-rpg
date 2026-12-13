extends SceneTree

const INVENTORY = preload("res://game/ui/inventory_panel.gd")
const ITEMS := [
	{"id": "kit", "name": "Полевая аптечка", "description": "Снимает тяжёлые ранения и восстанавливает здоровье.",
		"icon": "medkit", "count": 2, "category": "consumables", "action": "use"},
	{"id": "ward", "name": "Медный оберег", "description": "Изгибы бронзы хранят тепло костра.",
		"icon": "amulet", "count": 1, "category": "equipment", "action": "equip"},
	{"id": "key", "name": "Старый ключ", "description": "Резьба почти стёрлась.",
		"icon": "key", "count": 1, "category": "keys"},
]
var _checks := 0
var _fails := 0
var _events: Array[String] = []
var _closed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(420, 840)
	root.add_child(viewport)
	var panel := INVENTORY.new()
	viewport.add_child(panel)
	panel.closed.connect(func() -> void: _closed += 1)
	panel.item_action_requested.connect(func(id: String, verb: String) -> void: _events.append(id + ":" + verb))
	await process_frame
	_check(not panel.is_open(), "starts hidden")
	panel.present(ITEMS)
	await process_frame
	_check(panel.is_open() and not panel._back.visible and panel._sheet.position.y >= 162,
		"bag keeps substantial live field visible above the sheet")
	_check(panel._slots.size() == 16 and panel._slots[15].visible and panel._slots[15].disabled,
		"4×4 slots, with empty slots visible but inert")
	_check(panel._slots[0].get_node("Count").text == "2", "stack displays count on the slot")
	_check(panel._slots[0].size.x >= 44 and panel._slots[0].size.y >= 44, "portrait items have large hit targets")
	_check(panel._material.texture != null and panel._header.texture != null
		and panel._slots[0].get_node("ItemArt").texture != null, "engraved materials, header and inventory art load")
	_check(panel._sheet.get_theme_stylebox("panel") is StyleBoxTexture
		and not panel._surface_mat.get_shader_parameter("parchment")
		and panel._switch_marker.visible and panel._switch_marker.text == "Предметы",
		"inventory uses the common engraved frame and shows both pages")
	_click(viewport, panel._slots[0])
	_check(panel._item_name.text == "Полевая аптечка" and panel._action.visible, "actual UI click selects item and shows Use")
	_click(viewport, panel._action)
	_check(_events == ["kit:use"], "Use emits selected item and intended verb")
	panel.set_notice("Аптечка уже не нужна.")
	_check(panel._item_detail.text == "Аптечка уже не нужна.", "shell can report gameplay feedback")
	_click(viewport, panel._tabs[3])
	_check(panel._visible_items.size() == 1 and panel._visible_items[0].id == "key"
		and panel._action.disabled, "category click filters inventory and clears stale action")
	_click(viewport, panel._switch)
	_check(panel._view == "equipment" and panel._back.visible and panel._portrait.texture != null
		and not panel._tabs[0].visible and panel._wear_slots.size() == 6,
		"equipment opens a separate screen with portrait and equipment slots")
	_check(panel._portrait.texture.get_height() >= 760 and not panel._surface_mat.get_shader_parameter("parchment"),
		"Equipment uses a high-resolution portrait and its own panel material")
	_check(panel._wear_slots[3].size.x >= 42 and panel._wear_slots[3].visible, "wear target has usable size")
	var worn: Dictionary = ITEMS[1].duplicate()
	worn.action = "unequip"
	panel.update_state([ITEMS[0], ITEMS[2]], {"amulet": worn})
	_click(viewport, panel._wear_slots[3])
	_check(panel._item_name.text == "Медный оберег" and panel._action.text == "Снять", "worn slot exposes Unequip")
	_click(viewport, panel._action)
	_check(_events == ["kit:use", "ward:unequip"], "Unequip sends the exact worn ID")
	_click(viewport, panel._switch)
	_check(panel._view == "bag" and not panel._back.visible, "back to bag restores live world strip")
	_click(viewport, panel._close)
	_check(not panel.is_open() and _closed == 1, "close emits exactly once")

	viewport.size = Vector2i(840, 420)
	await process_frame
	panel.present(ITEMS)
	_check(panel._slots[15].get_rect().end.y < panel._sheet.size.y and panel._action.get_rect().end.y <= panel._sheet.size.y,
		"landscape bag slots and action remain on screen")
	panel.present(ITEMS, {"amulet": worn}, "equipment")
	_check(panel._wear_slots[4].get_rect().end.y < panel._sheet.size.y and not panel._slots[8].visible,
		"landscape equipment retains all six slots and eight-item page")
	_check(not panel._detail.get_rect().intersects(panel._wear_labels[4].get_rect()),
		"landscape item details do not overlap belt hit area")
	var expanded: Array = []
	for i in range(19):
		var next: Dictionary = ITEMS[0].duplicate()
		next.id = "kit_%d" % i
		expanded.append(next)
	panel.present(expanded)
	_click(viewport, panel._next)
	_check(panel._page == 1 and panel._slots[2].visible and not panel._slots[2].disabled
		and panel._slots[3].disabled, "pager preserves all 19 items in an extensible inventory")

	viewport.size = Vector2i(320, 640)
	await process_frame
	panel.present(ITEMS)
	_check(panel._sheet.position.x >= 8 and panel._title.get_rect().end.x < panel._close.position.x
		and panel._detail.get_rect().end.y <= panel._sheet.size.y,
		"compact portrait can fit title, close and item details")
	print("INVENTORY_PANEL_OK: %d checks" % _checks if _fails == 0 else "INVENTORY_PANEL_FAILED: %d/%d" % [_fails, _checks])
	quit(_fails)


func _click(viewport: Viewport, target: Control) -> void:
	var position_on_surface := target.get_global_transform_with_canvas() * (target.size * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = position_on_surface
	viewport.push_input(press, true)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	viewport.push_input(release, true)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_fails += 1
		push_error(message)
