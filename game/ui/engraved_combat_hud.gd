class_name EngravedCombatHUD
extends VBoxContainer

signal selected(spec: Dictionary)
signal cast_requested
signal roster_requested
signal mode_changed

const Art = preload("res://game/ui/engraved_arena_style.gd")
const TapScroll = preload("res://game/ui/tap_scroll.gd")
const CATEGORIES := ["damage", "heal", "shield", "control"]
const TITLES := ["Урон", "Лечение", "Защита", "Контроль"]

var magic := false
var category := "damage"
var _battle_tab: Button
var _magic_tab: Button
var _list: Button
var _book: HBoxContainer
var _physical: Control
var _battle_page: VBoxContainer
var _opponent_name: Label
var _opponent_hp: Label
var _opponent_stance: Label
var _categories: Dictionary
var _cards: VBoxContainer
var _spell_scroll: TapScroll
var _confirm: Button
var _values: Array[Label] = []
var _dial: CombatTurnDial
var _duel: ProfessorDuel
var _choice := false
var _target := ""
var _card_state := ""
var _category_rail: VBoxContainer
var _page_footer: Label
var _battle_footer: Label
var _action_art: Array[Control] = []
var _compact := false
var _resource_name: Label
var _resource_strip: HBoxContainer
var _resource_plate: PanelContainer
var _resource_pad := 6
var _resource_icons: Array[TextureRect] = []
var _card_rail: VBoxContainer

func setup(physical: Control) -> void:
	_physical = physical
	add_theme_constant_override("separation", 8)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	add_child(tabs)
	_battle_tab = _key(tabs, "Бой", 20, 41)
	_magic_tab = _key(tabs, "Магия", 20, 41)
	var gutter := Control.new()
	gutter.custom_minimum_size.x = 11
	gutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(gutter)
	_list = _key(tabs, "Список", 19, 41)
	_list.icon = preload("res://assets/ui/arena/concept/list.webp")
	_list.expand_icon = true
	_list.add_theme_constant_override("icon_max_width", 22)
	_battle_tab.pressed.connect(set_mode.bind(false))
	_magic_tab.pressed.connect(set_mode.bind(true))
	_list.pressed.connect(func() -> void: roster_requested.emit())
	_book = HBoxContainer.new()
	_book.add_theme_constant_override("separation", 4)
	add_child(_book)
	var categories := VBoxContainer.new()
	categories.custom_minimum_size.x = 105
	_category_rail = categories
	categories.add_theme_constant_override("separation", 2)
	_book.add_child(categories)
	for i in CATEGORIES.size():
		var id: String = CATEGORIES[i]
		var item := _key(categories, "", 17, 61)
		item.tooltip_text = TITLES[i]
		var contents := VBoxContainer.new()
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.add_theme_constant_override("separation", 0)
		item.add_child(contents)
		contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE)
		contents.alignment = BoxContainer.ALIGNMENT_CENTER
		var art := Art.concept_picture(id, Vector2(34, 30))
		_action_art.append(art)
		contents.add_child(art)
		var title := Art.label(TITLES[i], 15)
		_action_art.append(title)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		contents.add_child(title)
		item.pressed.connect(_set_category.bind(id))
		_categories[id] = item
	var page := PanelContainer.new()
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_theme_stylebox_override("panel", Art.skin("panel", 3))
	_book.add_child(page)
	var scroll := TapScroll.new()
	_spell_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 205
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_card_rail = VBoxContainer.new()
	_card_rail.add_theme_constant_override("separation", 2)
	page.add_child(_card_rail)
	_card_rail.add_child(scroll)
	_page_footer = _footer()
	_card_rail.add_child(_page_footer)
	_cards = VBoxContainer.new()
	_cards.mouse_filter = MOUSE_FILTER_IGNORE
	_cards.size_flags_horizontal = SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 4)
	scroll.add_child(_cards)
	_battle_page = VBoxContainer.new()
	_battle_page.add_theme_constant_override("separation", 6)
	add_child(_battle_page)
	_battle_page.add_child(_physical)
	_build_opponent_sheet()
	_battle_footer = _footer()
	_battle_page.add_child(_battle_footer)
	_confirm = _key(self, "Выберите заклинание", 24, 58)
	_confirm.name = "EngravedCast"
	for side in [0, 1]:
		var halo := Art.concept_picture("cast_flare_l" if side == 0 else "cast_flare_r", Vector2(57, 31))
		_confirm.add_child(halo)
		halo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT if side == 0 else Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
		halo.position += Vector2(13 if side == 0 else -66, -15.5)
		halo.show_behind_parent = false
		_halos.append(halo)
	_confirm.pressed.connect(func() -> void: cast_requested.emit())
	_confirm.resized.connect(_fit_confirm_caption)
	set_mode(false)

func _key(parent: Control, title: String, px: int, height: int) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.clip_text = true
	btn.custom_minimum_size.y = height
	btn.size_flags_horizontal = SIZE_EXPAND_FILL
	Art.hud_button(btn, false, false, px)
	parent.add_child(btn)
	return btn

func create_resources() -> Control:
	var plate := PanelContainer.new()
	plate.name = "EngravedResources"
	_resource_plate = plate
	plate.add_theme_stylebox_override("panel", Art.skin("panel", 6))
	var strip := HBoxContainer.new()
	_resource_strip = strip
	strip.custom_minimum_size.y = 51
	strip.add_theme_constant_override("separation", 6)
	plate.add_child(strip)
	var inset := Control.new()
	inset.custom_minimum_size.x = 7
	strip.add_child(inset)
	var wanderer := Art.label("Путник", 25)
	_resource_name = wanderer
	wanderer.size_flags_horizontal = SIZE_EXPAND_FILL
	strip.add_child(wanderer)
	strip.add_child(_resource_rule())
	for spec in [["heart", "Здоровье"], ["stamina", "Выносливость"], ["mana", "Исчисление"]]:
		var entry := HBoxContainer.new()
		entry.add_theme_constant_override("separation", 3)
		entry.tooltip_text = spec[1]
		strip.add_child(entry)
		var art := Art.concept_picture(spec[0], Vector2(20, 24))
		_resource_icons.append(art)
		art.size_flags_vertical = SIZE_SHRINK_CENTER
		entry.add_child(art)
		var value := Art.label("—", 15)
		entry.add_child(value)
		_values.append(value)
	strip.add_child(_resource_rule())
	_dial = CombatTurnDial.new()
	strip.add_child(_dial)
	return plate

func resources(values: Array[Label]) -> void:
	for i in mini(_values.size(), values.size()):
		var full := values[i].text
		_values[i].text = full.get_slice(" · ", 0)
		if " · " in full:
			_values[i].add_theme_color_override("font_color", Art.RED if i == 0 else Art.CYAN)
		else:
			_values[i].add_theme_color_override("font_color", Art.IVORY)
		_values[i].tooltip_text = values[i].tooltip_text

func clock(active: bool, ratio := 0.0, text := "", tone := Art.GREEN) -> void:
	_dial.update_clock(active, ratio, text, tone)

static func spell_category(family: String) -> String:
	match family:
		"heal": return "heal"
		"force", "starfall": return "damage"
		_: return "control"

func reset(duel: ProfessorDuel) -> void:
	_duel = duel
	category = spell_category(duel.spell_family)
	_card_state = ""
	set_mode(false)

func set_mode(use_magic: bool) -> void:
	magic = use_magic
	_book.visible = magic
	_confirm.visible = magic
	_battle_page.visible = not magic
	Art.hud_button(_battle_tab, not magic, false, 20)
	Art.hud_button(_magic_tab, magic, false, 20)
	_refresh_cards()
	mode_changed.emit()

func _set_category(id: String) -> void:
	category = id
	_refresh_cards()
	_refresh_confirm()
	mode_changed.emit()

func update_choice(duel: ProfessorDuel, choosing: bool, target_name: String) -> void:
	_duel = duel
	_choice = choosing
	_target = target_name
	_battle_tab.disabled = not choosing
	_magic_tab.disabled = not choosing
	_list.disabled = not choosing
	if magic:
		_refresh_cards()
	_refresh_confirm()

func _refresh_confirm() -> void:
	if _duel == null:
		return
	var current := spell_category(_duel.spell_family) == category
	var heal_label := "Исцелить %s" % _target if _target in ["Путника", "стражника", "капитана"] else "Исцелить: %s" % _target
	_confirm.text = heal_label if current and category == "heal" else (
		"Кастовать «%s»" % Knowledge.spell_title(_duel.selected_spell()) if current else "Выберите заклинание")
	Art.hud_button(_confirm, false, true, 19 if _compact else 24)
	_fit_confirm_caption()
	for halo in _halos:
		halo.visible = current and category == "heal" and not _compact
	_confirm.disabled = not (_choice and current and _duel.spell_can_prepare(_duel.spell_family, _duel.spell_tier))

func _fit_confirm_caption() -> void:
	var font_px := 19 if _compact else 25
	var padding := 112.0 if category == "heal" and not _compact else 24.0
	var width := maxf(_confirm.size.x, get_viewport_rect().size.x * 0.77) - padding
	while font_px > 12 and Art.SERIF.get_string_size(_confirm.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x > width:
		font_px -= 1
	_confirm.add_theme_font_size_override("font_size", font_px)


func _fit_card_caption(label: Label, normal_px: int) -> void:
	var px := normal_px
	while px > 10 and Art.SERIF.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > label.size.x - 1:
		px -= 1
	label.add_theme_font_size_override("font_size", px)


func _refresh_cards() -> void:
	if _cards == null or _duel == null or not magic:
		return
	for id: String in _categories:
		Art.hud_button(_categories[id], id == category, false, 15)
	var state := "%s %s %d %d %s %s" % [category, _duel.spell_family, _duel.spell_tier, _duel.player_calc,
		str(_choice), str(_duel.player_school_rank(Knowledge.MATH))]
	if state == _card_state:
		return
	var scroll := _cards.get_parent() as ScrollContainer
	var previous_scroll := scroll.scroll_vertical if _card_state.begins_with(category + " ") else 0
	_card_state = state
	for node: Node in _cards.get_children():
		_cards.remove_child(node)
		node.queue_free()
	for spec: Dictionary in Knowledge.spell_specs():
		if spell_category(spec["id"]) == category:
			_spell_card(spec)
	if _cards.get_child_count() == 0:
		var empty := Art.label("Нет заклинаний\nэтой категории", 15, Art.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 180
		_cards.add_child(empty)
	scroll.set_deferred("scroll_vertical", previous_scroll)

func _spell_card(spec: Dictionary) -> void:
	var card := _key(_cards, "", 13, 53 if _compact else 65)
	var active: bool = _duel.spell_family == spec["id"] and _duel.spell_tier == int(spec["tier"])
	Art.hud_button(card, active, false, 13)
	card.disabled = not _choice
	card.pressed.connect(func() -> void: selected.emit(spec))
	_spell_scroll.register_tap(card)
	var caption := HBoxContainer.new()
	caption.add_theme_constant_override("separation", 6)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	var image_id: String = ["heal_card", "heal_card_2", "heal_card_3"][int(spec["tier"]) - 1] if spec["id"] == "heal" else spec["id"]
	var illustration := Art.concept_picture(image_id, Vector2(58, 53) if _compact else Vector2(100, 57))
	illustration.size_flags_vertical = SIZE_SHRINK_CENTER
	caption.add_child(illustration)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 1)
	caption.add_child(words)
	var title := Art.label(Knowledge.spell_title(spec), 13 if _compact else 17)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(title)
	title.resized.connect(_fit_card_caption.bind(title, 13 if _compact else 18))
	var limits: Vector2 = spec["bounds"]
	var description := "+%d–%d" % [limits.x, limits.y] if spec["id"] == "heal" else "%d–%d" % [limits.x, limits.y]
	if spec["target"] == "enemies":
		description += " всем врагам"
	var power := Art.label(description, 16 if _compact else 19, Art.GREEN if spec["id"] == "heal" else Art.GOLD)
	words.add_child(power)
	var cost := Art.label(str(spec["cost"].get(Knowledge.MATH, 0)), 17 if _compact else 20, Art.CYAN)
	var rank := int(spec["requires"].get(Knowledge.MATH, 1))
	var price := HBoxContainer.new()
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.add_theme_constant_override("separation", 3)
	price.size_flags_vertical = SIZE_SHRINK_CENTER
	caption.add_child(price)
	price.add_child(Art.concept_picture("mana", Vector2(17, 22) if _compact else Vector2(25, 28)))
	price.add_child(cost)
	card.tooltip_text = "%s\nРекомендованный ранг: %d. Ваш ранг: %d." % [spec["description"], rank, _duel.player_school_rank(Knowledge.MATH)]
	if not _duel.spell_can_prepare(spec["id"], spec["tier"]):
		card.tooltip_text += "\nНе хватает исчисления."
		power.modulate.a = 0.55
		cost.modulate.a = 0.70

var _defense_title: Label

func illustrate_physical(strike: Button, defend: Button) -> void:
	_decorate_action(strike, "Удар", "Без задачи", "sword")
	_defense_title = _decorate_action(defend, "Защита", "Блок · выносливость", "guard_card")

func _decorate_action(btn: Button, caption: String, hint: String, id: String) -> Label:
	btn.custom_minimum_size.y = 118.0
	# Keep the real Button text for keyboard/accessibility; the decorative
	# subtree supplies visible artwork and type, without intercepting touch.
	for color in ["font_color", "font_hover_color", "font_disabled_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(color, Color.TRANSPARENT)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 1)
	btn.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE)
	var art := Art.picture(id, 50)
	content.add_child(art)
	var title := Art.label(caption, 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var detail := Art.label(hint, 11, Art.MUTED)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(detail)
	return title

func set_defense_title(value: String) -> void:
	if _defense_title != null:
		_defense_title.text = value

var _halos: Array[TextureRect] = []

func compact(landscape: bool, width: float, height: float) -> void:
	if _book == null:
		return
	var tight := landscape or height < 760 or width < 430
	if _compact != tight:
		_compact = tight
		_card_state = ""
		_refresh_cards()
	var desired_pad := 4 if landscape else 6
	if _resource_pad != desired_pad:
		_resource_pad = desired_pad
		_resource_plate.add_theme_stylebox_override("panel", Art.skin("panel", desired_pad))
	_resource_strip.custom_minimum_size.y = 41 if landscape else 51
	_dial.custom_minimum_size.y = 42 if landscape else 48
	_category_rail.custom_minimum_size.x = 91 if tight else 106
	for id: String in _categories:
		(_categories[id] as Button).custom_minimum_size.y = 49 if landscape or height < 760 else 60
	for item: Control in _action_art:
		if item is Label:
			item.add_theme_font_size_override("font_size", 12 if tight else 15)
		else:
			item.custom_minimum_size.y = 25 if tight else 30
	(_cards.get_parent() as ScrollContainer).custom_minimum_size.y = 158 if landscape or height < 760 else 203
	_confirm.custom_minimum_size.y = 46 if landscape or height < 760 else 59
	_resource_name.add_theme_font_size_override("font_size", 19 if tight else 25)
	for val in _values:
		val.add_theme_font_size_override("font_size", 12 if tight else 15)
	for rune in _resource_icons:
		rune.custom_minimum_size.x = 15 if tight else 20
	_dial.custom_minimum_size.x = 48 if tight else 57
	if _physical != null:
		for btn: Button in _physical.get_children():
			btn.custom_minimum_size.y = 96 if tight else 134
	_refresh_confirm()


func _build_opponent_sheet() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Art.frame("panel", 9))
	_battle_page.add_child(panel)
	var side := HBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	panel.add_child(side)
	var target_icon := Art.picture("damage", 33)
	target_icon.size_flags_vertical = SIZE_SHRINK_CENTER
	side.add_child(target_icon)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	side.add_child(info)
	var heading := Art.label("ТЕКУЩАЯ ЦЕЛЬ", 9, Art.GOLD)
	info.add_child(heading)
	_opponent_name = Art.label("", 17)
	_opponent_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_opponent_name)
	_opponent_stance = Art.label("", 11, Art.GOLD)
	info.add_child(_opponent_stance)
	var health := HBoxContainer.new()
	health.alignment = BoxContainer.ALIGNMENT_END
	side.add_child(health)
	var heart := Art.picture("heart", 17)
	heart.size_flags_vertical = SIZE_SHRINK_CENTER
	health.add_child(heart)
	_opponent_hp = Art.label("", 14)
	health.add_child(_opponent_hp)

func opponent(caption: String, hp: String, stance: String) -> void:
	_opponent_name.text = caption
	_opponent_hp.text = hp
	_opponent_stance.visible = not stance.is_empty()
	_opponent_stance.text = stance


func _footer() -> Label:
	var line := Art.label("", 10, Art.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.max_lines_visible = 2
	return line

func status(note: String, urgent: bool) -> void:
	_battle_footer.text = note
	_page_footer.text = note if urgent else ""
	_page_footer.visible = urgent
	_page_footer.add_theme_color_override("font_color", Art.GOLD)

func _resource_rule() -> Control:
	var rule := VSeparator.new()
	rule.size_flags_vertical = SIZE_SHRINK_CENTER
	rule.custom_minimum_size = Vector2(1, 30)
	var edge := StyleBoxLine.new()
	edge.color = Color("#a58040")
	edge.vertical = true
	edge.thickness = 1
	rule.add_theme_stylebox_override("separator", edge)
	return rule
