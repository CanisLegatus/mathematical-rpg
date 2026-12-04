class_name AtlasView
extends Control
## The atlas never moves a player, calls reveal, or creates the browsed area.

signal closed

const GOLD := Color("#dcb56b")
const PAPER := Color("#f1e2bd")
const MUTED := Color("#b7aa8d")
const SLATE := Color("#232b2e")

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
var _close: Button
var _eyebrow: Label
var _depth_heading: Label
var _heading: Label
var _name: Label
var _coordinates: Label
var _faction: Label
var _connections: Label
var _legend: Label


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	theme = DungeonStyle.make_theme()
	var base := DungeonStyle.shade(Color("#111619"))
	add_child(base)
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var art := DungeonStyle.image_rect(AtlasSurface.TERRITORY_ART, true)
	art.modulate = Color(0.49, 0.49, 0.46)
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var veil := DungeonStyle.shade(Color("#0c131aab"))
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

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
	_eyebrow = DungeonStyle.label("MRPG  ·  КАРТОГРАФИЯ", 11, GOLD, true)
	heading_stack.add_child(_eyebrow)
	_heading = DungeonStyle.label("Карта владений", 29, PAPER, true)
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading_stack.add_child(_heading)
	_close = _button("×", 44, 25)
	_close.tooltip_text = "Закрыть атлас"
	_close.custom_minimum_size.x = 46.0
	_close.size_flags_vertical = SIZE_SHRINK_CENTER
	_close.pressed.connect(func() -> void: closed.emit())
	heading_row.add_child(_close)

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
	frame.add_theme_stylebox_override("panel", _slab(Color("#151b2089"), Color("#786041"), 0))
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
		for style: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var pill := depth.get_theme_stylebox(style) as StyleBoxFlat
			pill.set_corner_radius_all(13)
		depth.pressed.connect(_choose_layer.bind(z))
		depth.tooltip_text = "Ярус Z %d" % z
		_rings.add_child(depth)
		_layer_buttons.append(depth)

	_details = DungeonStyle.column(7)
	_details.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(_details)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _slab(SLATE, Color("#947344"), 11))
	_details.add_child(_card)
	var records := DungeonStyle.column(2)
	_card.add_child(records)
	_name = DungeonStyle.label("", 23, PAPER, true)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_name)
	_coordinates = DungeonStyle.label("", 12, GOLD, true)
	_coordinates.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_coordinates)
	_faction = DungeonStyle.label("", 14, PAPER)
	_faction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_faction)
	_connections = DungeonStyle.label("", 11, MUTED)
	_connections.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records.add_child(_connections)
	_legend = DungeonStyle.label("", 11, MUTED)
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.add_child(_legend)
	_home = _button("К игроку", 44, 16)
	_home.pressed.connect(_return_to_player)
	_details.add_child(_home)

	var flourish := Control.new()
	flourish.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(flourish)
	flourish.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	flourish.draw.connect(_draw_frame.bind(flourish))
	flourish.resized.connect(flourish.queue_redraw)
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
	var selected := _slab(Color("#372f21d9"), GOLD, 5)
	selected.set_border_width_all(0)
	selected.border_width_bottom = 3
	value.add_theme_stylebox_override("pressed", selected)
	value.add_theme_stylebox_override("hover_pressed", selected)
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
	_heading.text = "План подземелья" if _local else "Карта владений"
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
		if biome_name != title and not biome_name.is_empty():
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
	_legend.text = "◆ Игрок     ◇ Выход     ↑↓ Лестницы\nСвайп — сдвиг · щипок — масштаб" if _local else (
		"? Неизвестно   ◌ Обнаружено   ◆ Посещено   ↑↓ Лестницы"
	)


func _fit_layout() -> void:
	var landscape := size.x >= size.y * 1.15
	_body.vertical = not landscape
	# With expand-mode stretch the logical height can remain 840 units on a
	# phone turned sideways. Keep the text readable and controls finger-sized.
	var display_scale := get_viewport().get_final_transform().get_scale().y
	var density := clampf(1.0 / maxf(0.01, display_scale), 1.0, 1.62) if landscape else 1.0
	_details.custom_minimum_size.x = clampf(size.x * 0.252, 183.0, 382.0) if landscape else 0.0
	_details.size_flags_vertical = SIZE_SHRINK_CENTER if landscape else SIZE_FILL
	_scale_label(_eyebrow, 11, density)
	_scale_label(_heading, 26 if landscape else 29, density)
	_scale_label(_name, 20 if landscape else 23, density)
	_scale_label(_coordinates, 12, density)
	_scale_label(_faction, 14, density)
	_scale_label(_connections, 11, density)
	_scale_label(_legend, 11, density)
	_scale_label(_depth_heading, 11, density)
	_scale_button(_close, 46, 44, 25, density)
	_scale_button(_home, 46, 44, 16, density)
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


func _draw_frame(layer: Control) -> void:
	var area := Rect2(Vector2(5, 5), layer.size - Vector2(10, 10))
	if area.size.x < 30 or area.size.y < 30:
		return
	layer.draw_style_box(_slab(Color.TRANSPARENT, Color("#a5824e"), 0), area)
	layer.draw_style_box(_slab(Color.TRANSPARENT, Color("#68543b"), 0), area.grow(-4))
	for axis: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var corner := area.get_center() - (area.size * 0.5 - Vector2.ONE * 8) * axis
		layer.draw_polyline(PackedVector2Array([corner + axis * Vector2(0, 24), corner,
			corner + axis * Vector2(24, 0)]), GOLD, 1.0, true)
		layer.draw_colored_polygon(PackedVector2Array([corner + axis * Vector2(4, 4), corner + axis * Vector2(11, 5),
			corner + axis * Vector2(5, 11)]), GOLD)


static func _slab(background: Color, stroke: Color, margin: int) -> StyleBoxFlat:
	var slab := DungeonStyle.box(background, stroke, margin)
	slab.set_corner_radius_all(4)
	return slab


static func _button(caption: String, height: int, points: int) -> Button:
	var button := DungeonStyle.button(caption, height, points)
	button.add_theme_font_override("font", DungeonStyle.SERIF)
	button.add_theme_color_override("font_color", PAPER)
	button.add_theme_color_override("font_hover_color", PAPER)
	button.add_theme_color_override("font_pressed_color", Color("#291e15"))
	button.add_theme_color_override("font_hover_pressed_color", Color("#291e15"))
	button.add_theme_stylebox_override("normal", _slab(Color("#21292ce0"), Color("#7d6240"), 5))
	button.add_theme_stylebox_override("hover", _slab(Color("#3a3530"), GOLD, 5))
	button.add_theme_stylebox_override("pressed", _slab(Color("#eac477"), GOLD, 5))
	button.add_theme_stylebox_override("hover_pressed", _slab(Color("#ffdb95"), GOLD, 5))
	return button


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
