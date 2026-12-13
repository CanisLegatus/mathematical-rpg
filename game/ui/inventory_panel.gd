extends Control
## Portrait-first inventory with a live world above the sheet, and a separate equipment view.

signal closed
signal item_action_requested(item_id: String, action: String)
signal world_window_changed(height: float)

const Art = preload("res://game/ui/engraved_arena_style.gd")
const ART := "res://assets/ui/inventory/"
const PANEL_SURFACE = preload("res://game/ui/inventory_paper.gdshader")
const SERIF = preload("res://assets/NotoSerif-Bold.ttf")
const SANS = preload("res://assets/NotoSans-Regular.ttf")
const INK := Color("#10130d")
const GOLD := Color("#cda967")
const PALE := Color("#efdbab")
const MUTED := Color("#c0ab82")
const TEAL := Color("#182b27")
const BROWN := Color("#654c29")
const TABS := [
	["all", "Все", "backpack"],
	["consumables", "Расход.", "potion"],
	["equipment", "Экип.", "armor"],
	["keys", "Ключи", "key"],
	["books", "Книги", "book"],
]
const WEAR := [
	["head", "Голова", "hood"],
	["cloak", "Плащ", "armor"],
	["hand", "Рука", "hand"],
	["amulet", "Амулет", "amulet"],
	["belt", "Пояс", "belt"],
	["relic", "Реликвия", "relic"],
]
const GLYPHS := {"backpack": "♟", "potion": "♧", "armor": "♜", "key": "⚿", "book": "▤", "medkit": "+", "amulet": "◇"}

var _items: Array = []
var _equipped: Dictionary = {}
var _art_cache: Dictionary = {}
var _view := "bag"
var _category := "all"
var _selected_id := ""
var _selected_slot := ""
var _notice := ""
var _page := 0

var _back: ColorRect
var _sheet: Panel
var _material: TextureRect
var _surface_mat: ShaderMaterial
var _header: TextureRect
var _title_plate: TextureRect
var _eyebrow: Label
var _switch_marker: Button
var _wardrobe_frame: Panel
var _contents_plate: TextureRect
var _hero_halo: TextureRect
var _hero_ground: TextureRect
var _rule: ColorRect
var _wardrobe_divider: ColorRect
var _connectors: Control
var _title: Label
var _close: Button
var _switch: Button
var _tabs: Array[Button] = []
var _slots: Array[Button] = []
var _wear_slots: Array[Button] = []
var _wear_labels: Array[Label] = []
var _portrait: TextureRect
var _detail: Panel
var _detail_kicker: Label
var _item_name: Label
var _item_detail: Label
var _action: Button
var _action_caption: Label
var _action_mark: TextureRect
var _prev: Button
var _next: Button
var _page_count: Label
var _contents: Label
var _visible_items: Array = []
var _combat_bag := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_build()
	resized.connect(_layout)
	hide()


func present(items: Array, equipped: Dictionary = {}, view: String = "bag", combat_bag := false) -> void:
	_combat_bag = combat_bag
	_view = "equipment" if view == "equipment" and not combat_bag else "bag"
	_category = "all"
	_page = 0
	_selected_id = ""
	_selected_slot = ""
	_notice = ""
	show()
	update_state(items, equipped)


func update_state(items: Array, equipped: Dictionary = {}) -> void:
	_items = items.duplicate(true)
	_equipped = equipped.duplicate(true)
	_refresh()


func dismiss() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


func set_notice(message: String) -> void:
	_notice = message
	_refresh_detail()


func _build() -> void:
	_back = ColorRect.new()
	_back.color = Color("#071211de")
	add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_sheet = Panel.new()
	_sheet.clip_contents = true
	add_child(_sheet)

	_material = _paint(_sheet)
	_surface_mat = ShaderMaterial.new()
	_surface_mat.shader = PANEL_SURFACE
	_material.material = _surface_mat
	_wardrobe_frame = Panel.new()
	_wardrobe_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wardrobe_frame.add_theme_stylebox_override("panel", Art.skin("panel", 0))
	_sheet.add_child(_wardrobe_frame)
	_connectors = Control.new()
	_connectors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_connectors)
	_connectors.draw.connect(_draw_links)
	_rule = ColorRect.new()
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_rule)
	_wardrobe_divider = ColorRect.new()
	_wardrobe_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wardrobe_divider.color = Color("#bc9b5899")
	_sheet.add_child(_wardrobe_divider)
	_header = _paint(_sheet)
	_header.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title_plate = _paint(_sheet)
	_title_plate.texture = _asset("paper_plate")
	_eyebrow = _label(_sheet, "ВЕЩИ ПУТНИКА", 11, GOLD, true)
	_title = _label(_sheet, "", 27, PALE, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.clip_text = true
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_close = _button("×", 21)
	_close.tooltip_text = "Закрыть"
	_close.name = "CloseInventory"
	_close.pressed.connect(dismiss)
	_switch = _button("", 12)
	_switch.clip_text = true
	_switch.name = "SwitchInventoryView"
	_switch.pressed.connect(_switch_view)
	_switch_marker = _button("", 14)
	_switch_marker.name = "CurrentInventoryView"
	_switch_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_skin(_switch_marker, true, "button")

	for tab: Array in TABS:
		var b := _button("", 11)
		b.name = "Category_" + str(tab[0])
		(b.get_node("Caption") as Label).text = str(tab[1])
		b.tooltip_text = {"consumables": "Расходники", "equipment": "Снаряжение"}.get(tab[0], tab[1])
		_set_icon(b, str(tab[2]), true)
		b.pressed.connect(_set_category.bind(str(tab[0])))
		_tabs.append(b)

	for i in range(16):
		var b := _button()
		b.name = "BagSlot%d" % (i + 1)
		b.pressed.connect(_select_bag.bind(i))
		_slots.append(b)

	_hero_halo = _paint(_sheet)
	_hero_halo.texture = _asset("hero_halo")
	_hero_halo.modulate = Color(0.82, 0.74, 0.52, 0.57)
	_hero_halo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_ground = _paint(_sheet)
	_hero_ground.texture = _asset("hero_ground")
	_hero_ground.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait = _paint(_sheet)
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture = _asset("traveler")
	for slot: Array in WEAR:
		var b := _button()
		b.name = "Wear_" + str(slot[0])
		b.pressed.connect(_select_wear.bind(str(slot[0])))
		_wear_slots.append(b)
		var caption := _label(_sheet, str(slot[1]), 12, PALE)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wear_labels.append(caption)

	_contents_plate = _paint(_sheet)
	_contents_plate.texture = _asset("paper_plate")
	_contents = _label(_sheet, "ПРЕДМЕТЫ", 14, INK, true)
	_contents.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prev = _button("‹", 24)
	_prev.tooltip_text = "Предыдущая страница"
	_prev.pressed.connect(_turn_page.bind(-1))
	_next = _button("›", 24)
	_next.tooltip_text = "Следующая страница"
	_next.pressed.connect(_turn_page.bind(1))
	_page_count = _label(_sheet, "", 13, PALE)
	_page_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_detail = Panel.new()
	_detail.add_theme_stylebox_override("panel", Art.skin("panel", 0))
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_detail)
	_detail_kicker = _label(_detail, "", 10, GOLD, true)
	_item_name = _label(_detail, "", 17, PALE, true)
	_item_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_item_detail = _label(_detail, "", 13, MUTED)
	_item_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_detail.max_lines_visible = 2
	_item_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_action = _button("", 17)
	# Keep native Button text for accessibility; draw the word and hand as one centered group.
	for font_variant in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color", "font_hover_pressed_color"]:
		_action.add_theme_color_override(font_variant, Color.TRANSPARENT)
	var action_center := CenterContainer.new()
	action_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action.add_child(action_center)
	action_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var action_line := HBoxContainer.new()
	action_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_line.add_theme_constant_override("separation", 10)
	action_center.add_child(action_line)
	_action_mark = _paint(action_line)
	_action_mark.texture = _asset("res://assets/ui/inventory/hand.svg")
	_action_mark.custom_minimum_size = Vector2(26, 29)
	_action_mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_action_caption = _label(action_line, "", 18, PALE, true)
	_action_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_action.add_theme_stylebox_override("normal", _action_background(Color.WHITE))
	_action.add_theme_stylebox_override("hover", _action_background(Color(1.11, 1.10, 1.04)))
	_action.add_theme_stylebox_override("pressed", _action_background(Color(0.82, 0.78, 0.66)))
	_action.add_theme_stylebox_override("disabled", _action_background(Color(0.58, 0.55, 0.47)))
	_action.name = "SelectedItemAction"
	_action.pressed.connect(_activate)


func _layout() -> void:
	if _sheet == null:
		return
	var wide := size.x > size.y * 1.12
	var bag := _view == "bag"
	var width := minf(size.x - 20.0, 690.0 if wide else 470.0)
	var max_bag_height := 620.0 if width >= 410.0 else width + 210.0
	var height := minf(size.y - 20.0, 500.0 if wide else 794.0)
	if bag:
		height = minf(size.y * (0.86 if wide else 0.79), 465.0 if wide else max_bag_height)
	if width < 100.0 or height < 100.0:
		return
	var top := size.y - height - 8.0 if bag else (size.y - height) * 0.5
	_rect(_sheet, (size.x - width) * 0.5, top, width, height)
	_rect(_material, 0, 0, width, height)
	_surface_mat.set_shader_parameter("panel_size", Vector2(width, height))
	_rect(_connectors, 0, 0, width, height)
	var title_size := 27 if width >= 365.0 else 21
	var close_x := width - 58.0
	var nav_y := 69.0 if not wide else 52.0
	var nav_h := 40.0 if not wide else 37.0
	var tab_y := (68.0 if _combat_bag else nav_y + nav_h + 8.0) if not wide else 96.0
	var nav_w := (width - 32.0) * 0.5
	if wide:
		nav_w = width * 0.24
		tab_y = 63.0
		nav_y = 12.0
	_rect(_header, close_x - 37.0, 15, 30, 34)
	_rect(_eyebrow, 17, 7, 180, 18)
	_title.add_theme_font_size_override("font_size", title_size)
	_rect(_title_plate, 0, 0, 1, 1)
	_rect(_title, 17, 22, close_x - 62, 33)
	if wide:
		_rect(_switch_marker, width - nav_w * 2.0 - 67.0 if bag else width - nav_w - 62.0, nav_y, nav_w, nav_h)
		_rect(_switch, width - nav_w - 62.0 if bag else width - nav_w * 2.0 - 67.0, nav_y, nav_w, nav_h)
		_header.hide()
	else:
		_rect(_switch_marker, 14.0 if bag else 18.0 + nav_w, nav_y, nav_w, nav_h)
		_rect(_switch, 18.0 + nav_w if bag else 14.0, nav_y, nav_w, nav_h)
	_rect(_close, close_x, 11, 44, 44)
	_switch_marker.text = "Предметы" if bag else "Снаряжение"
	_switch.text = "Снаряжение" if bag else "Предметы"
	_switch.tooltip_text = "Перейти к снаряжению" if bag else "Вернуться к рюкзаку"
	_rect(_rule, 15, 60 if not wide else 57, width - 30, 1)
	if bag:
		var tab_gap := 4.0
		var tab_area := width * 0.60 if wide else width - 28.0
		var tab_width := (tab_area - 4.0 * tab_gap) / 5.0
		for i in range(_tabs.size()):
			var button := _tabs[i]
			_rect(button, 14.0 + i * (tab_width + tab_gap), tab_y, tab_width, 40)
			_place_decor(button, 0.25, 0.07, 0.50, 0.52)
			_place_caption(button, 0.0, 0.57, 1.0, 0.37)
			(button.get_node("Caption") as Label).add_theme_font_size_override("font_size", 10 if tab_width >= 69 else 9)
	else:
		var center_hero := width * (0.255 if wide else 0.50)
		var portrait_width := minf(width * (0.31 if wide else 0.56), 242.0)
		var portrait_top := 69.0 if wide else 127.0
		var portrait_height := height - 155.0 if wide else height * 0.38
		_rect(_portrait, center_hero - portrait_width * 0.5, portrait_top, portrait_width, portrait_height)
		var scenery := minf(portrait_width, portrait_height * 0.69)
		_rect(_hero_halo, center_hero - scenery * 0.50, portrait_top + 2.0, scenery, scenery)
		_rect(_hero_ground, center_hero - portrait_width * 0.61, portrait_top + portrait_height - 34.0, portrait_width * 1.22, 46)
		_rect(_wardrobe_frame, 14, portrait_top - 8, width * 0.48 - 14 if wide else width - 28, portrait_height + 24)
		var s := clampf(minf(width * (0.085 if wide else 0.185), portrait_height * 0.28), 43.0, 80.0)
		var slot_offset := portrait_width * 0.46 + s * 0.44
		var y1 := portrait_top + portrait_height * 0.09
		var y2 := portrait_top + portrait_height * 0.38
		var y3 := portrait_top + portrait_height * 0.67
		var positions := [Vector2(center_hero - slot_offset - s * 0.5, y1),
			Vector2(center_hero - slot_offset - s * 0.5, y2),
			Vector2(center_hero - slot_offset - s * 0.5, y3),
			Vector2(center_hero + slot_offset - s * 0.5, y1),
			Vector2(center_hero + slot_offset - s * 0.5, y2),
			Vector2(center_hero + slot_offset - s * 0.5, y3)]
		for i in range(_wear_slots.size()):
			var p: Vector2 = positions[i]
			_rect(_wear_slots[i], clampf(p.x, 12.0, width - s - 12.0), p.y, s, s)
			_rect(_wear_labels[i], _wear_slots[i].position.x, p.y + s - 19, s, 17)
			_place_decor(_wear_slots[i], 0.14, 0.07, 0.72, 0.59)
		_connectors.queue_redraw()

	var grid_top := (tab_y + 47.0) if bag else (104.0 if wide else maxf(348.0, height * 0.635))
	var grid_bottom := height - (151.0 if bag else 123.0)
	var grid_x := 14.0
	var grid_width := width - 28.0
	if wide:
		grid_x = width * 0.52 if not bag else 14.0
		grid_width = width * 0.45 if not bag else width * 0.60
		grid_bottom = height - 40.0
	var rows := 4 if bag else 2
	var gap := 5.0
	var cell := minf((grid_width - 3.0 * gap) / 4.0, (grid_bottom - grid_top - (rows - 1) * gap) / rows)
	cell = maxf(cell, 32.0)
	var used := cell * 4.0 + gap * 3.0
	grid_x += (grid_width - used) * 0.5
	if not bag:
		_rect(_wardrobe_divider, grid_x, grid_top - 33.0, used, 1.0)
		_rect(_contents_plate, grid_x + used * 0.285, grid_top - 44.0, used * 0.43, 36.0)
		_rect(_contents, grid_x, grid_top - 43.0, used, 34.0)
	for i in range(_slots.size()):
		_rect(_slots[i], grid_x + (i % 4) * (cell + gap), grid_top + floorf(float(i) / 4.0) * (cell + gap), cell, cell)

	var grid_end := grid_top + rows * cell + (rows - 1) * gap
	var detail_width := width - 28.0
	var detail_x := 14.0
	var detail_y := height - 110.0
	var action_y := height - 56.0
	var pager_y := grid_end + 2.0
	if wide:
		detail_width = width * (0.33 if bag else 0.45)
		detail_x = width - detail_width - 14.0
		detail_y = 120.0 if bag else maxf(grid_end + 2.0, height - 100.0)
		action_y = height - 60.0
	if _prev.visible and not bag:
		pager_y = maxf(62.0, grid_top - 34.0)
		_contents.hide()
		_wardrobe_divider.hide()
	_rect(_prev, grid_x, pager_y, 40, 35)
	_rect(_next, grid_x + used - 40, pager_y, 40, 35)
	_rect(_page_count, grid_x + 40, pager_y, used - 80.0, 35)
	_page_count.visible = _prev.visible

	var description_height := height - detail_y - 10.0
	_rect(_detail, detail_x, detail_y, detail_width, description_height)
	var has_kicker := not bag
	_rect(_detail_kicker, 10, 5, detail_width - 20, 15)
	_detail_kicker.visible = has_kicker and not _selected_slot.is_empty()
	var title_y := 18.0 if _detail_kicker.visible else 6.0
	_rect(_item_name, 10, title_y, detail_width - 20, 24)
	_rect(_item_detail, 10, title_y + 24, detail_width - 20, maxf(23, action_y - detail_y - title_y - 27))
	_rect(_action, width - detail_width - 14.0 if wide else 14.0, action_y, detail_width if wide else width - 28.0, 43)
	if visible:
		world_window_changed.emit(top if bag else 0.0)


func _draw_links() -> void:
	if _view != "equipment" or _portrait == null:
		return
	var hero := _portrait.get_rect()
	var link := Color("#a68d5880")
	for i in range(_wear_slots.size()):
		var slot := _wear_slots[i].get_rect()
		var left := i < 3
		var from := Vector2(slot.end.x if left else slot.position.x, slot.get_center().y)
		var target := Vector2(hero.get_center().x + (-1.0 if left else 1.0) * hero.size.x * 0.24, from.y + (7.0 if i % 2 == 0 else -5.0))
		var elbow := Vector2(lerpf(from.x, target.x, 0.42), from.y)
		_connectors.draw_polyline(PackedVector2Array([from, elbow, target]), link, 1.0, true)
		_connectors.draw_circle(from, 1.8, Color("#c8ab6e97"), true, -1.0, true)


func _refresh() -> void:
	if _sheet == null:
		return
	var bag := _view == "bag"
	_back.visible = not bag
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Leather is the substrate; the same engraved frame and contrast rules as combat sit above it.
	_material.texture = _asset(ART + "leather-matte.webp")
	_surface_mat.set_shader_parameter("parchment", false)
	_sheet.add_theme_stylebox_override("panel", Art.skin("panel", 0))
	_material.modulate = Color("#353825")
	_header.texture = _glyph_texture("backpack" if bag else "armor")
	_header.show()
	_header.modulate = PALE
	_title.text = ("Боевой рюкзак" if _combat_bag else "Рюкзак") if bag else "Снаряжение"
	_switch.visible = not _combat_bag
	_switch_marker.visible = not _combat_bag
	_eyebrow.text = "СНАРЯЖЕНИЕ В БОЮ" if _combat_bag else "ВЕЩИ ПУТНИКА"
	_title_plate.hide()
	_rule.color = Color("#bc9b5899")
	_wardrobe_frame.visible = not bag
	_wardrobe_divider.visible = not bag
	_connectors.visible = not bag
	_connectors.queue_redraw()
	_portrait.visible = not bag
	_hero_halo.visible = not bag
	_hero_ground.visible = not bag
	_contents_plate.hide()
	_contents.visible = not bag
	_contents.add_theme_color_override("font_color", GOLD)
	for i in range(_tabs.size()):
		_tabs[i].visible = bag
		var marked := str(TABS[i][0]) == _category
		_set_skin(_tabs[i], marked, "button")
		var tab_label := _tabs[i].get_node("Caption") as Label
		tab_label.add_theme_color_override("font_color", PALE)
		(_tabs[i].get_node("ItemArt") as TextureRect).modulate = PALE
	for i in range(_wear_slots.size()):
		var s := _wear_slots[i]
		var key := str(WEAR[i][0])
		var item: Dictionary = _equipped.get(key, {})
		s.visible = not bag
		s.tooltip_text = str(item.get("name", WEAR[i][1]))
		_set_skin(s, _selected_slot == key and not bag, "slot_dark")
		_set_icon(s, str(item.get("icon", WEAR[i][2])), item.is_empty())
		var slot_tint := Color("#a49b715e") if item.is_empty() else Color.WHITE
		(s.get_node("ItemArt") as TextureRect).modulate = slot_tint
		(s.get_node("Glyph") as Label).modulate = slot_tint
		_wear_labels[i].visible = not bag

	_visible_items.clear()
	for entry: Variant in _items:
		if entry is not Dictionary or int(entry.get("count", 1)) <= 0:
			continue
		if not bag or _category == "all" or str(entry.get("category", "")) == _category:
			_visible_items.append(entry)
	var per_page := 16 if bag else 8
	var pages := maxi(1, ceili(float(_visible_items.size()) / per_page))
	_page = clampi(_page, 0, pages - 1)
	for i in range(_slots.size()):
		var s := _slots[i]
		s.visible = i < per_page
		var index := _page * per_page + i
		var item: Dictionary = _visible_items[index] if i < per_page and index < _visible_items.size() else {}
		_set_skin(s, not item.is_empty() and _selected_slot.is_empty() and _selected_id == str(item.get("id", "")), "slot_light" if bag else "slot_dark")
		_set_icon(s, str(item.get("icon", "")))
		var count := int(item.get("count", 0))
		var count_label := s.get_node("Count") as Label
		count_label.text = str(count) if count > 1 else ""
		count_label.visible = count > 1
		s.disabled = item.is_empty()
		s.tooltip_text = str(item.get("name", "Пустой слот"))
	_prev.visible = bag or pages > 1
	_next.visible = bag or pages > 1
	_prev.disabled = _page <= 0
	_next.disabled = _page >= pages - 1
	_page_count.visible = pages > 1
	_page_count.text = "%d / %d" % [_page + 1, pages]
	_page_count.add_theme_color_override("font_color", PALE)
	_refresh_detail()
	_layout()


func _refresh_detail() -> void:
	if _item_name == null:
		return
	var entry := _selection()
	var action := str(entry.get("action", ""))
	var bag := _view == "bag"
	_detail_kicker.text = "ВЫБРАНО"
	for slot: Array in WEAR:
		if slot[0] == _selected_slot:
			_detail_kicker.text = "ВЫБРАНО  /  " + String(slot[1]).to_upper()
			break
	_item_name.text = str(entry.get("name", "Пустой слот" if not _selected_slot.is_empty() else ""))
	_item_detail.text = _notice if not _notice.is_empty() else str(entry.get("description", "Здесь пока ничего не надето." if not _selected_slot.is_empty() else ""))
	_action.visible = bag or not entry.is_empty()
	_action.disabled = action.is_empty() or not bool(entry.get("enabled", true))
	var default_labels := {"use": "Использовать", "equip": "Надеть", "unequip": "Снять"}
	var caption := str(entry.get("action_label", default_labels.get(action, "Использовать")))
	_action.text = caption
	_action_caption.text = caption
	var action_tint := MUTED if _action.disabled else PALE
	_action_caption.add_theme_color_override("font_color", action_tint)
	_action_mark.modulate = Color(0.7, 0.65, 0.55) if _action.disabled else Color.WHITE


func _selection() -> Dictionary:
	if not _selected_slot.is_empty():
		return _equipped.get(_selected_slot, {})
	if not _selected_id.is_empty():
		for entry: Variant in _items:
			if entry is Dictionary and str(entry.get("id", "")) == _selected_id and int(entry.get("count", 1)) > 0:
				return entry
	return {}


func _switch_view() -> void:
	if _combat_bag:
		return
	_view = "equipment" if _view == "bag" else "bag"
	_page = 0
	_selected_slot = ""
	_selected_id = ""
	_notice = ""
	_refresh()


func _set_category(category: String) -> void:
	_category = category
	_page = 0
	_selected_slot = ""
	_selected_id = ""
	_notice = ""
	_refresh()


func _turn_page(step: int) -> void:
	_page += step
	_selected_slot = ""
	_selected_id = ""
	_notice = ""
	_refresh()


func _select_bag(index: int) -> void:
	var real_index := _page * (16 if _view == "bag" else 8) + index
	if real_index >= _visible_items.size():
		return
	_selected_id = str(_visible_items[real_index].get("id", ""))
	_selected_slot = ""
	_notice = ""
	_refresh()


func _select_wear(slot: String) -> void:
	_selected_slot = slot
	_selected_id = ""
	_notice = ""
	_refresh()


func _activate() -> void:
	var entry := _selection()
	var action := str(entry.get("action", ""))
	if not action.is_empty() and bool(entry.get("enabled", true)):
		item_action_requested.emit(str(entry.get("id", "")), action)


func _asset(id: String) -> Texture2D:
	if id.is_empty():
		return null
	var path := id if id.begins_with("res://") else ART + id + ".png"
	if not _art_cache.has(path):
		_art_cache[path] = load(path) if ResourceLoader.exists(path) else null
	var texture: Texture2D = _art_cache[path]
	return texture


func _button(caption := "", points := 15, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", SERIF)
	b.add_theme_font_size_override("font_size", points)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_hover_color", Color("#fff1cc"))
	b.add_theme_color_override("font_pressed_color", PALE)
	b.add_theme_color_override("font_disabled_color", MUTED)
	(parent if parent != null else _sheet).add_child(b)
	var item_art := _paint(b)
	item_art.name = "ItemArt"
	item_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var glyph := _label(b, "", 22, PALE, true)
	glyph.name = "Glyph"
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var count := _label(b, "", 14, Color.WHITE, true)
	count.name = "Count"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.add_theme_color_override("font_outline_color", Color("#181c17"))
	count.add_theme_constant_override("outline_size", 5)
	count.anchor_left = 0.32
	count.anchor_top = 0.64
	count.anchor_right = 0.94
	count.anchor_bottom = 0.99
	count.hide()
	var under := _label(b, "", points, PALE, true)
	under.name = "Caption"
	under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	under.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var selection := Panel.new()
	selection.name = "SelectionFrame"
	selection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(selection)
	_place_relative(selection, 0.04, 0.04, 0.92, 0.92)
	var selection_box := _box(Color.TRANSPARENT, Color("#ffe395"), 3, 5)
	selection_box.draw_center = false
	selection.add_theme_stylebox_override("panel", selection_box)
	selection.hide()
	_place_decor(b, 0.15, 0.10, 0.70, 0.78)
	_set_skin(b, false, "button")
	return b


func _set_skin(button: Button, selected: bool, art: String) -> void:
	var selection := button.get_node("SelectionFrame") as Panel
	selection.hide()
	button.add_theme_stylebox_override("normal", Art.skin("chosen" if selected else "button", 0))
	button.add_theme_stylebox_override("hover", Art.skin("chosen", 0))
	button.add_theme_stylebox_override("pressed", Art.skin("cast", 0))
	button.add_theme_stylebox_override("disabled", Art.skin("button" if art != "button" else "muted", 0))


func _skin(art: String, color: Color, selected: bool, modulate: Color) -> StyleBox:
	var fill := _asset(art)
	if fill == null:
		return _box(color, Color("#f9d681") if selected else BROWN, 3 if selected else 1, 5)
	if selected:
		modulate = modulate * Color(1.15, 1.08, 0.80)
	var box := StyleBoxTexture.new()
	box.texture = fill
	box.modulate_color = modulate
	for edge in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(edge, 5.0)
		box.set_texture_margin(edge, 13.0 if art.ends_with("action-frame.svg") else 9.0)
	return box


func _glyph_texture(key: String) -> Texture2D:
	return _asset(ART + "glyphs/" + key + ".svg")


func _action_background(tint: Color) -> StyleBox:
	return Art.skin("cast" if tint.r >= 0.95 else ("chosen" if tint.r > 0.75 else "muted"), 3)


func _set_icon(button: Button, key: String, as_glyph := false) -> void:
	var art := button.get_node("ItemArt") as TextureRect
	var glyph := button.get_node("Glyph") as Label
	art.texture = _glyph_texture(key) if as_glyph else _asset(key)
	art.visible = art.texture != null
	glyph.text = str(GLYPHS.get(key, ""))
	glyph.visible = art.texture == null and not glyph.text.is_empty()


func _paint(parent: Control) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	parent.add_child(rect)
	return rect


func _label(parent: Control, caption: String, points: int, color: Color, bold := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", SERIF if bold else SANS)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _box(fill: Color, stroke: Color, weight: int, rounding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = stroke
	box.set_border_width_all(weight)
	box.set_corner_radius_all(rounding)
	return box


func _rect(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x, y)
	node.size = Vector2(maxf(w, 1.0), maxf(h, 1.0))


func _place_decor(button: Button, x: float, y: float, w: float, h: float) -> void:
	_place_relative(button.get_node("ItemArt") as Control, x, y, w, h)
	_place_relative(button.get_node("Glyph") as Control, x, y, w, h)


func _place_caption(button: Button, x: float, y: float, w: float, h: float) -> void:
	_place_relative(button.get_node("Caption") as Control, x, y, w, h)


func _place_relative(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.anchor_left = x
	node.anchor_top = y
	node.anchor_right = x + w
	node.anchor_bottom = y + h
	node.offset_left = 0
	node.offset_top = 0
	node.offset_right = 0
	node.offset_bottom = 0
