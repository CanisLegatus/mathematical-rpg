class_name AtlasView
extends Control
## The atlas never moves a player, calls reveal, or creates the browsed area.

signal closed

const Engraving = preload("res://game/ui/engraved_arena_style.gd")
const GOLD := Engraving.GOLD
const PAPER := Engraving.IVORY
const MUTED := Engraving.MUTED

var _world: WorldState
var _local := false
var _local_ready := false
var _layer := 0
var _selected := Vector3i.ZERO
var _body: BoxContainer
var _details: VBoxContainer
var _card: PanelContainer
var _map_frame: Control
var _painter_clip: Control
var _surface: AtlasSurface
var _rings: VBoxContainer
var _layer_buttons: Array[Button] = []
var _world_tab: Button
var _local_tab: Button
var _home: Button
var _back: Button
var _close: Button
var _eyebrow: Label
var _depth_heading: Label
var _heading: Label
var _name: Label
var _coordinates: Label
var _faction: Label
var _province: Label
var _cell_type: Label
var _district_heading: Label
var _card_scroll: ScrollContainer
var _district_rows: VBoxContainer
var _district_key := ""
var _detail_density := 1.0
var _connections: Label
var _legend: Label


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	theme = DungeonStyle.make_theme()
	var base := DungeonStyle.shade(Engraving.INK)
	add_child(base)
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 17)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := DungeonStyle.column(8)
	margin.add_child(layout)

	var heading_row := HBoxContainer.new()
	layout.add_child(heading_row)
	var heading_stack := DungeonStyle.column(-1)
	heading_stack.size_flags_horizontal = SIZE_EXPAND_FILL
	heading_row.add_child(heading_stack)
	_eyebrow = Engraving.label("КАРТОГРАФИЯ", 12, GOLD)
	heading_stack.add_child(_eyebrow)
	_heading = Engraving.label("Атлас экспедиции", 29)
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading_stack.add_child(_heading)
	_close = _button("×", 44, 25)
	_close.tooltip_text = "Закрыть атлас"
	_close.custom_minimum_size.x = 46.0
	_close.size_flags_vertical = SIZE_SHRINK_CENTER
	_close.pressed.connect(func() -> void: closed.emit())
	heading_row.add_child(_close)
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.48)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	layout.add_child(rule)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	layout.add_child(tabs)
	_world_tab = _tab("Владения", false)
	_local_tab = _tab("Подземелье", true)
	tabs.add_child(_world_tab)
	tabs.add_child(_local_tab)

	_body = BoxContainer.new()
	_body.add_theme_constant_override("separation", 9)
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(_body)

	_map_frame = Control.new()
	_map_frame.size_flags_horizontal = SIZE_EXPAND_FILL
	_map_frame.size_flags_vertical = SIZE_EXPAND_FILL
	_map_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_map_frame.custom_minimum_size = Vector2(225, 175)
	_body.add_child(_map_frame)

	var frame := Panel.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", Engraving.skin("panel", 0))
	_map_frame.add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_painter_clip = Control.new()
	_painter_clip.clip_contents = true
	_painter_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_map_frame.add_child(_painter_clip)
	_painter_clip.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_painter_clip.offset_right = -56
	_surface = AtlasSurface.new()
	_painter_clip.add_child(_surface)
	_surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_surface.territory_selected.connect(_choose_territory)
	_surface.resized.connect(_place_rings)

	_rings = DungeonStyle.column(5)
	_map_frame.add_child(_rings)
	_depth_heading = DungeonStyle.label("ЯРУС", 11, PAPER, true)
	_depth_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rings.add_child(_depth_heading)
	for z in range(AtlasSurface.WIDTH):
		var depth := _button(str(z), 44, 16)
		depth.custom_minimum_size.x = 48
		depth.toggle_mode = true
		depth.pressed.connect(_choose_layer.bind(z))
		depth.tooltip_text = "Ярус Z %d" % z
		_rings.add_child(depth)
		_layer_buttons.append(depth)

	_details = DungeonStyle.column(7)
	_details.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(_details)
	_card_scroll = ScrollContainer.new()
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_card_scroll.follow_focus = true
	_card_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_details.add_child(_card_scroll)
	_card = PanelContainer.new()
	_card.size_flags_horizontal = SIZE_EXPAND_FILL
	_card.add_theme_stylebox_override("panel", Engraving.skin("panel", 16))
	_card_scroll.add_child(_card)
	var records := DungeonStyle.column(4)
	_card.add_child(records)
	_name = Engraving.label("", 26)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coordinates = Engraving.label("", 12, GOLD)
	_coordinates.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_coordinates)
	records.add_child(_name)
	_province = DungeonStyle.label("", 13, PAPER)
	_province.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_province)
	_cell_type = DungeonStyle.label("", 13, PAPER)
	_cell_type.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_cell_type)
	_faction = DungeonStyle.label("", 14, PAPER)
	_faction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_faction)
	_connections = DungeonStyle.label("", 11, MUTED)
	_connections.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_connections)
	_district_heading = Engraving.label("РАЙОНЫ КЛЕТКИ", 11, GOLD)
	records.add_child(_district_heading)
	_district_rows = DungeonStyle.column(2)
	_district_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	records.add_child(_district_rows)
	_legend = DungeonStyle.label("", 11, MUTED)
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.add_child(_legend)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	_details.add_child(footer)
	_home = _button("К игроку", 44, 15)
	_home.tooltip_text = "Показать текущее положение Путника"
	_home.pressed.connect(_return_to_player)
	footer.add_child(_home)
	_back = _button("Назад на карту", 44, 15)
	_back.size_flags_horizontal = SIZE_EXPAND_FILL
	_back.pressed.connect(func() -> void: closed.emit())
	footer.add_child(_back)
	resized.connect(_fit_layout)
	_fit_layout()
	hide()


func present(world: WorldState) -> void:
	if world == null or world.global_map == null:
		return
	_world = world
	_local = false
	_local_ready = false
	_layer = world.coordinates.z
	_selected = world.coordinates
	show()
	_fit_layout()
	_refresh()


func dismiss() -> void:
	_world = null
	_surface.synchronize(null, _layer, _selected, _local, false)
	hide()


func _tab(caption: String, local: bool) -> Button:
	var value := _button(caption, 43, 16)
	value.size_flags_horizontal = SIZE_EXPAND_FILL
	value.toggle_mode = true
	value.add_theme_color_override("font_pressed_color", PAPER)
	value.add_theme_color_override("font_hover_pressed_color", PAPER)
	value.pressed.connect(_choose_tab.bind(local))
	return value


func _choose_tab(local: bool) -> void:
	_local = local
	_refresh()


func _choose_layer(z: int) -> void:
	_layer = clampi(z, 0, AtlasSurface.WIDTH - 1)
	_selected.z = _layer
	_refresh()


func _choose_territory(at: Vector3i) -> void:
	if not _local and at.z == _layer:
		_selected = at
		_refresh()


func _return_to_player() -> void:
	if _world == null:
		return
	_layer = _world.coordinates.z
	_selected = _world.coordinates
	_refresh()
	if _local:
		_surface.recenter()


func _refresh() -> void:
	if _world == null:
		return
	_heading.text = "План подземелья" if _local else "Атлас экспедиции"
	_local_tab.set_pressed_no_signal(_local)
	_world_tab.set_pressed_no_signal(not _local)
	_rings.visible = not _local
	_painter_clip.offset_right = 0 if _local else -(_layer_buttons[0].custom_minimum_size.x + 10)
	for z in range(_layer_buttons.size()):
		_layer_buttons[z].set_pressed_no_signal(z == _layer)
	_surface.synchronize(_world, _layer, _selected, _local, _local and not _local_ready)
	if _local:
		_local_ready = true
	_place_rings()
	var position := _world.coordinates if _local else _selected
	var sector := _world.atlas_sector(position)
	var status := int(sector.get("status", 0))
	var title := str(sector.get("title", ""))
	var coord_text := "X %d   Y %d   Z %d" % [position.x, position.y, position.z]
	var province := str(sector.get("province", "")) if status != 0 else ""
	var cell_type := str(sector.get("cell_type", "")) if status != 0 else ""
	var local_district := str(OutpostDistricts.NAMES.get(
		_world.map.district_at.get(_world.player.cell, ""), "")) if _local else ""
	_province.text = "Провинция: " + province
	_province.visible = not province.is_empty()
	_cell_type.text = "Тип клетки: " + cell_type
	if not local_district.is_empty():
		_cell_type.text += "\nСейчас: " + local_district
	_cell_type.visible = not cell_type.is_empty()
	_show_districts(sector.get("districts", []) if status == WorldState.VISITED and not _local else [])
	if status == 0:
		_name.text = "Неизвестный сектор"
		_coordinates.text = coord_text
		_faction.text = "Местность и переходы скрыты."
		_faction.show()
		_connections.text = ""
		_connections.hide()
	else:
		var knowledge := "Ты здесь" if position == _world.coordinates else "Посещено" if status == 2 else "Обнаружено"
		_name.text = title if not title.is_empty() else "Сектор"
		_coordinates.text = "%s   ·   %s" % [coord_text, knowledge]
		var biome := int(sector.get("biome", -1))
		var biome_name := ExplorationMap.NAMES[biome] if biome >= 0 and biome < ExplorationMap.NAMES.size() else ""
		var faction := str(sector.get("faction", ""))
		var reading := PackedStringArray()
		if province.is_empty() and cell_type.is_empty() and biome_name != title and not biome_name.is_empty():
			reading.append(biome_name)
		if not faction.is_empty():
			reading.append("Фракция: %s" % faction)
		_faction.text = " · ".join(reading)
		_faction.visible = not reading.is_empty()
		var directions := PackedStringArray()
		for to: Vector3i in sector.get("links", []):
			directions.append(AtlasSurface.direction_label(position, to))
		_connections.visible = not directions.is_empty()
		_connections.text = "Переходы: " + ", ".join(directions)
	_legend.text = "◆ Игрок     ◇ Выход     ↑↓ Лестницы\nСветлое — в поле зрения · тёмное — разведано\nСвайп — сдвиг · щипок — масштаб" if _local else (
		"? Неизвестно   ◌ Обнаружено   ◆ Посещено   ↑↓ Лестницы"
	)


func _show_districts(districts: Array) -> void:
	var visible_rows := PackedStringArray()
	for district: Dictionary in districts:
		var district_name := str(district.get("name", "")).strip_edges()
		if district_name.is_empty():
			continue
		var level := str(district.get("level", "")).strip_edges()
		if not level.is_empty():
			district_name += " · " + level
		var share := " %d%%" % roundi(float(district["percent"])) if district.has("percent") else ""
		visible_rows.append(district_name + "\t" + share)
	var key := "\n".join(visible_rows)
	_district_heading.visible = not key.is_empty()
	_district_rows.visible = _district_heading.visible
	if key == _district_key:
		return
	_district_key = key
	for child in _district_rows.get_children():
		_district_rows.remove_child(child)
		child.queue_free()
	for formatted in visible_rows:
		var parts := formatted.split("\t", true, 1)
		var entry := HBoxContainer.new()
		_district_rows.add_child(entry)
		var caption := DungeonStyle.label(parts[0], 12, PAPER)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.size_flags_horizontal = SIZE_EXPAND_FILL
		entry.add_child(caption)
		var percentage := Engraving.label(parts[1], 12, GOLD)
		entry.add_child(percentage)
	_card_scroll.set_deferred("scroll_vertical", 0)
	_fit_card_height()
	_fit_district_rows()


func _fit_district_rows() -> void:
	for row in _district_rows.get_children():
		for label: Label in row.get_children():
			_scale_label(label, 12, _detail_density)


func _fit_card_height() -> void:
	# The whole information card scrolls as one unit; the map and footer stay fixed.
	_card_scroll.custom_minimum_size.y = clampf(size.y * 0.305, 150.0, 265.0) if _body.vertical else 105.0


func _fit_layout() -> void:
	var landscape := size.x >= size.y * 1.15
	_body.vertical = not landscape
	# With expand-mode stretch the logical height can remain 840 units on a
	# phone turned sideways. Keep the text readable and controls finger-sized.
	var display_scale := get_viewport().get_final_transform().get_scale().y
	var density := clampf(1.0 / maxf(0.01, display_scale), 1.0, 1.62) if landscape else 1.0
	_details.custom_minimum_size.x = clampf(size.x * 0.252, 183.0, 382.0) if landscape else 0.0
	_details.size_flags_vertical = SIZE_FILL
	_scale_label(_eyebrow, 11, density)
	_scale_label(_heading, 26 if landscape else 29, density)
	_scale_label(_name, 20 if landscape else 26, density)
	_scale_label(_coordinates, 12, density)
	_scale_label(_faction, 14, density)
	_scale_label(_province, 13, density)
	_scale_label(_cell_type, 13, density)
	_scale_label(_district_heading, 11, density)
	_detail_density = density
	_fit_card_height()
	_fit_district_rows()
	_scale_label(_connections, 11, density)
	_scale_label(_legend, 11, density)
	_scale_label(_depth_heading, 11, density)
	_scale_button(_close, 46, 44, 25, density)
	_scale_button(_home, 46, 44, 14, density)
	_scale_button(_back, 46, 44, 14, density)
	_scale_button(_world_tab, 44, 43, 16, density)
	_scale_button(_local_tab, 44, 43, 16, density)
	for depth in _layer_buttons:
		_scale_button(depth, 47, 42, 16, density)
	if not _local:
		_painter_clip.offset_right = -roundf(57.0 * density)
	_place_rings()


static func _scale_label(node: Label, base: int, density: float) -> void:
	node.add_theme_font_size_override("font_size", roundi(float(base) * density))


static func _scale_button(node: Button, width: int, height: int, base: int, density: float) -> void:
	node.custom_minimum_size = Vector2(width, height) * density
	node.add_theme_font_size_override("font_size", roundi(float(base) * density))


func _place_rings() -> void:
	if _local or _rings == null:
		return
	var frame := _surface._grid()
	var minimum := _rings.get_combined_minimum_size()
	_rings.position = Vector2(minf(frame.end.x + 10.0, _map_frame.size.x - minimum.x - 4.0),
		maxf(0.0, frame.get_center().y - minimum.y * 0.5))
	_rings.size = minimum


static func _button(caption: String, height: int, points: int) -> Button:
	var button := DungeonStyle.button(caption, height, points)
	Engraving.hud_button(button, false, false, points)
	button.add_theme_stylebox_override("hover_pressed", Engraving.skin("chosen", 5))
	return button


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
