extends Control
## Portrait-first inventory with a live world above the sheet, and a separate equipment view.

signal closed
signal item_action_requested(item_id: String, action: String)
signal world_window_changed(height: float)

const ART := "res://assets/ui/inventory/"
const SERIF = preload("res://assets/NotoSerif-Bold.ttf")
const SANS = preload("res://assets/NotoSans-Regular.ttf")
const INK := Color("#201f17")
const GOLD := Color("#cda967")
const PALE := Color("#efdbab")
const MUTED := Color("#c0ab82")
const TEAL := Color("#182b27")
const BROWN := Color("#654c29")
const TABS := [
	["all", "Все", "backpack"],
	["consumables", "Расходники", "potion"],
	["equipment", "Снаряжение", "armor"],
	["keys", "Ключи", "key"],
	["books", "Книги", "book"],
]
const WEAR := [
	["head", "Голова", "armor"],
	["cloak", "Плащ", "armor"],
	["hand", "Рука", "book"],
	["amulet", "Амулет", "amulet"],
	["belt", "Пояс", "backpack"],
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
var _header: TextureRect
var _title: Label
var _close: Button
var _switch: Button
var _tabs: Array[Button] = []
var _slots: Array[Button] = []
var _wear_slots: Array[Button] = []
var _wear_labels: Array[Label] = []
var _portrait: TextureRect
var _gear_label: Label
var _detail: Panel
var _item_name: Label
var _item_detail: Label
var _action: Button
var _prev: Button
var _next: Button
var _page_count: Label
var _contents: Label
var _visible_items: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	resized.connect(_layout)
	hide()


func present(items: Array, equipped: Dictionary = {}, view: String = "bag") -> void:
	_view = "equipment" if view == "equipment" else "bag"
	_category = "all"
	_page = 0
	_selected_id = ""
	_selected_slot = ""
	_notice = ""
	show()
	update_state(items, equipped)
	_layout()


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
	_material.stretch_mode = TextureRect.STRETCH_TILE
	_header = _paint(_sheet)
	_header.texture = _asset("header")
	_title = _label(_sheet, "", 26, INK, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_close = _button("×", 24)
	_close.tooltip_text = "Закрыть"
	_close.name = "CloseInventory"
	_close.pressed.connect(dismiss)
	_switch = _button("", 13)
	_switch.name = "SwitchInventoryView"
	_switch.pressed.connect(_switch_view)

	for tab: Array in TABS:
		var b := _button("", 11)
		b.name = "Category_" + str(tab[0])
		(b.get_node("Caption") as Label).text = str(tab[1])
		_set_icon(b, str(tab[2]))
		b.pressed.connect(_set_category.bind(str(tab[0])))
		_tabs.append(b)

	for i in range(16):
		var b := _button()
		b.name = "BagSlot%d" % (i + 1)
		b.pressed.connect(_select_bag.bind(i))
		_slots.append(b)

	_portrait = _paint(_sheet)
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture = _asset("traveler")
	_gear_label = _label(_sheet, "ПУТНИК", 15, PALE, true)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for slot: Array in WEAR:
		var b := _button()
		b.name = "Wear_" + str(slot[0])
		b.pressed.connect(_select_wear.bind(str(slot[0])))
		_wear_slots.append(b)
		var caption := _label(_sheet, str(slot[1]), 12, PALE)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wear_labels.append(caption)

	_contents = _label(_sheet, "ПРЕДМЕТЫ", 14, PALE, true)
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
	_detail.add_theme_stylebox_override("panel", _box(Color("#172823"), Color("#9e7943"), 1, 5))
	_sheet.add_child(_detail)
	_item_name = _label(_detail, "", 17, PALE, true)
	_item_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_item_detail = _label(_detail, "", 13, MUTED)
	_item_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_detail.max_lines_visible = 3
	_item_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_action = _button("", 15, _detail)
	_action.name = "SelectedItemAction"
	_action.pressed.connect(_activate)


func _layout() -> void:
	if _sheet == null:
		return
	var wide := size.x > size.y * 1.12
	var bag := _view == "bag"
	var width := minf(size.x - 20, 690.0 if wide else 470.0)
	var height := minf(size.y - 20, 500.0 if wide else 770.0)
	if bag:
		height = minf(size.y * (0.86 if wide else 0.77), 465.0 if wide else 625.0)
	if width < 100.0 or height < 100.0:
		return
	var top := size.y - height - 8.0 if bag else (size.y - height) * 0.5
	_rect(_sheet, (size.x - width) * 0.5, top, width, height)
	_rect(_material, 4, 4, width - 8, height - 8)
	_rect(_header, 12, 12, width - 75, 58)
	_rect(_title, 16, 12, width - 84, 54)
	_rect(_close, width - 53, 14, 40, 42)
	_rect(_switch, width * 0.59 if bag and wide else 14.0, 68, 153 if bag else 134, 39)
	if bag:
		var tab_gap := 4.0
		var tab_area := width * 0.56 if wide else width - 28.0
		var tab_width := (tab_area - 4.0 * tab_gap) / 5.0
		for i in range(_tabs.size()):
			var b := _tabs[i]
			_rect(b, 14.0 + i * (tab_width + tab_gap), 68 if wide else 113, tab_width, 49)
			_place_decor(b, 0.09, 0.07, 0.82, 0.50)
			_place_caption(b, 0.0, 0.55, 1.0, 0.39)
	else:
		var portrait_width := minf(width * (0.32 if wide else 0.44), 190)
		var portrait_x := (width * 0.47 - portrait_width) * 0.5 if wide else (width - portrait_width) * 0.5
		var portrait_height := maxf(120.0, height - 248.0) if wide else height * 0.34
		_rect(_portrait, portrait_x, 117, portrait_width, portrait_height)
		_rect(_gear_label, portrait_x, 114 + portrait_height, portrait_width, 22)
		var s := minf(57.0, width * (0.08 if wide else 0.144))
		var low := 122 + portrait_height * 0.62 if wide else 148 + portrait_height * 0.66
		var positions := [Vector2(portrait_x - s * 0.70, 127), Vector2(portrait_x - s * 0.82, 146 + portrait_height * 0.31),
			Vector2(portrait_x + portrait_width - s * 0.30, 127), Vector2(portrait_x + portrait_width - s * 0.17, 146 + portrait_height * 0.31),
			Vector2(portrait_x + portrait_width - s * 0.45, low)]
		for i in range(_wear_slots.size()):
			var p: Vector2 = positions[i]
			_rect(_wear_slots[i], clampf(p.x, 12, width - s - 12), p.y, s, s)
			_rect(_wear_labels[i], clampf(p.x - 9, 5, width - s - 23), p.y + s + 1, s + 18, 19)

	var grid_top := (122.0 if wide else 171.0) if bag else (123.0 if wide else height * 0.55)
	var grid_bottom := height - 136.0
	var grid_x := 14.0
	var grid_width := width - 28.0
	if wide:
		grid_x = width * 0.50 if not bag else 18.0
		grid_width = width * 0.47 if not bag else width * 0.58 - 26.0
		grid_bottom = height - 45.0
	var rows := 4 if bag else 2
	var gap := 5.0
	var cell := minf((grid_width - 3.0 * gap) / 4.0, (grid_bottom - grid_top - (rows - 1) * gap) / rows)
	cell = maxf(cell, 32.0)
	var used := cell * 4.0 + gap * 3.0
	grid_x += (grid_width - used) * 0.5
	if not bag:
		_rect(_contents, grid_x, grid_top - 25.0, used, 22)
	for i in range(_slots.size()):
		_rect(_slots[i], grid_x + (i % 4) * (cell + gap), grid_top + floorf(float(i) / 4.0) * (cell + gap), cell, cell)

	var pager_y := grid_top + rows * cell + (rows - 1) * gap + 3.0
	_rect(_prev, grid_x, pager_y, 38, 35)
	_rect(_next, grid_x + used - 38, pager_y, 38, 35)
	_rect(_page_count, grid_x + 38, pager_y, used - 76.0, 35)
	var detail_width := width - 26.0
	var detail_x := 13.0
	var detail_y := height - 92.0
	if wide:
		detail_width = width * (0.41 if bag else 0.44) - 13.0
		detail_x = width - detail_width - 13.0 if bag else 13.0
		detail_y = 120.0 if bag else height - 89.0
	_rect(_detail, detail_x, detail_y, detail_width, 80 if not bag or not wide else 104)
	var horizontal := detail_width >= 310
	var action_width := 125.0 if horizontal else detail_width - 20.0
	_rect(_item_name, 11, 6, detail_width - 22, 24)
	_rect(_item_detail, 11, 31, detail_width - (143 if horizontal else 22), 44 if horizontal else 24)
	if horizontal:
		_rect(_action, detail_width - action_width - 8, 29, action_width, 42)
	else:
		_rect(_action, 10, 54, action_width, 34)
		# A wider phone keeps the description and action side by side; narrow
		# landscape panes leave sufficient height for the stacked action.
		_detail.size.y = 91.0
		_detail.position.y = minf(_detail.position.y, height - 97.0)
	if visible:
		world_window_changed.emit(top if bag else 0.0)


func _refresh() -> void:
	if _sheet == null:
		return
	var bag := _view == "bag"
	_back.visible = not bag
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_theme_stylebox_override("panel",
		_box(Color("#d2b685") if bag else Color("#172a25"), BROWN if bag else GOLD, 2, 8))
	_material.texture = _asset("paper" if bag else "leather")
	_material.modulate = Color(1.0, 1.0, 1.0, 0.29 if bag else 0.41)
	_title.text = "РЮКЗАК" if bag else "СНАРЯЖЕНИЕ"
	_title.add_theme_color_override("font_color", INK if bag or _header.texture != null else PALE)
	_switch.text = "Снаряжение ›" if bag else "‹ Рюкзак"
	_portrait.visible = not bag
	_gear_label.visible = not bag
	_contents.visible = not bag
	for i in range(_tabs.size()):
		_tabs[i].visible = bag
		var marked := str(TABS[i][0]) == _category
		_set_skin(_tabs[i], marked, "button")
		var tab_label := _tabs[i].get_node("Caption") as Label
		tab_label.add_theme_color_override("font_color", INK if marked else PALE)
	for i in range(_wear_slots.size()):
		var s := _wear_slots[i]
		var key := str(WEAR[i][0])
		var item: Dictionary = _equipped.get(key, {})
		s.visible = not bag
		s.tooltip_text = str(item.get("name", WEAR[i][1]))
		_set_skin(s, _selected_slot == key and not bag, "slot_dark")
		_set_icon(s, str(item.get("icon", WEAR[i][2])))
		(s.get_node("ItemArt") as TextureRect).modulate.a = 1.0 if not item.is_empty() else 0.35
		(s.get_node("Glyph") as Label).modulate.a = 1.0 if not item.is_empty() else 0.35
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
	_prev.visible = pages > 1
	_next.visible = pages > 1
	_prev.disabled = _page <= 0
	_next.disabled = _page >= pages - 1
	_page_count.visible = pages > 1
	_page_count.text = "%d / %d" % [_page + 1, pages]
	_page_count.add_theme_color_override("font_color", INK if bag else PALE)
	_refresh_detail()


func _refresh_detail() -> void:
	if _item_name == null:
		return
	var entry := _selection()
	var action := str(entry.get("action", ""))
	_item_name.text = str(entry.get("name", "Выбери предмет" if _selected_slot.is_empty() else "Пустой слот"))
	_item_detail.text = _notice if not _notice.is_empty() else str(entry.get("description", "Нажми на слот, чтобы осмотреть его." if _selected_slot.is_empty() else "Здесь пока ничего не надето."))
	_action.visible = not action.is_empty()
	_action.disabled = not bool(entry.get("enabled", true))
	var default_labels := {"use": "Использовать", "equip": "Надеть", "unequip": "Снять"}
	_action.text = str(entry.get("action_label", default_labels.get(action, "Выбрать")))


func _selection() -> Dictionary:
	if not _selected_slot.is_empty():
		return _equipped.get(_selected_slot, {})
	if not _selected_id.is_empty():
		for entry: Variant in _items:
			if entry is Dictionary and str(entry.get("id", "")) == _selected_id and int(entry.get("count", 1)) > 0:
				return entry
	return {}


func _switch_view() -> void:
	_view = "equipment" if _view == "bag" else "bag"
	_page = 0
	_selected_slot = ""
	_selected_id = ""
	_notice = ""
	_refresh()
	_layout()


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
	selection.visible = selected and art != "button"
	if art == "button":
		var base := Color("#e8cb8f") if selected else TEAL
		var edge := Color("#8a6236") if selected else GOLD
		button.add_theme_stylebox_override("normal", _box(base, edge, 1, 5))
		button.add_theme_stylebox_override("hover", _box(base.lightened(0.10), edge, 2, 5))
		button.add_theme_stylebox_override("pressed", _box(base.darkened(0.09), edge, 2, 5))
		button.add_theme_stylebox_override("disabled", _box(Color("#2e342a"), BROWN, 1, 5))
		return
	var fallback := Color("#3d3021") if art == "slot_light" else TEAL
	button.add_theme_stylebox_override("normal", _skin(art, fallback, selected, Color.WHITE))
	button.add_theme_stylebox_override("hover", _skin(art, fallback.lightened(0.13), true, Color(1.12, 1.12, 1.12)))
	button.add_theme_stylebox_override("pressed", _skin(art, fallback.darkened(0.12), true, Color(0.82, 0.87, 0.79)))
	button.add_theme_stylebox_override("disabled", _skin(art, fallback.darkened(0.15), false, Color(0.77, 0.74, 0.66)))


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
		box.set_texture_margin(edge, 16.0 if art == "button" else 9.0)
	return box


func _set_icon(button: Button, key: String) -> void:
	var art := button.get_node("ItemArt") as TextureRect
	var glyph := button.get_node("Glyph") as Label
	art.texture = _asset(key)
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
