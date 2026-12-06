extends Control
## Expedition folio. All numbers and the quick-cast slot come from PlayerState.
signal closed

const PORTRAIT = preload("res://assets/ui/inventory/traveler.png")
const HALO = preload("res://assets/ui/inventory/hero_halo.png")
const LEATHER = preload("res://assets/ui/inventory/leather-matte.webp")
const BLUE := Color("#83b8fa")
const GREEN := Color("#9fc394")
const SPELL_TAB := 3
const SPELL_CATEGORIES := [
	["all", "Все"],
	["attack", "Атака"],
	["defense", "Защита"],
	["support", "Поддержка"],
]
const TAB_GLYPHS: Array[Texture2D] = [
	preload("res://assets/ui/inventory/glyphs/hood.svg"),
	preload("res://assets/ui/inventory/glyphs/hand.svg"),
	preload("res://assets/ui/inventory/glyphs/book.svg"),
	preload("res://assets/ui/inventory/glyphs/relic.svg"),
]
const SKILLS := [
	["strike", "Удар", "Точность физических атак"],
	["block", "Блок", "Снижение физического урона"],
	["dodge", "Уклонение", "Ловкость при уклонении"],
	["cast", "Каст", "Успешные заклинания"],
	["reflect", "Отражение", "Заклинания, отправленные обратно"],
	["absorb", "Поглощение", "Поглощённые заклинания"],
]

var _player: PlayerState
var _sheet: PanelContainer
var _portrait: Control
var _level: Label
var _tab_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _body: VBoxContainer
var _tab := 0
var _expedition := ""
var _spell_category := "all"
var _spell_school := ""
var _spell_category_buttons := {}
var _spell_open_tiers := {}
var _spell_results: VBoxContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var scrim := DungeonStyle.shade(Color("#05060bdc"))
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var frame := MarginContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12)
	_sheet = PanelContainer.new()
	var edge := DungeonStyle.box(Color("#19191e"), Color("#80613e"), 0)
	edge.set_corner_radius_all(12)
	edge.set_border_width_all(2)
	_sheet.add_theme_stylebox_override("panel", edge)
	_sheet.clip_contents = true
	frame.add_child(_sheet)
	var stack := DungeonStyle.column(0)
	_sheet.add_child(stack)

	var header := PanelContainer.new()
	var leather := StyleBoxTexture.new()
	leather.texture = LEATHER
	leather.modulate_color = Color("#cba483")
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		leather.set_content_margin(side, 10)
	header.add_theme_stylebox_override("panel", leather)
	stack.add_child(header)
	var masthead := HBoxContainer.new()
	masthead.add_theme_constant_override("separation", 10)
	header.add_child(masthead)
	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(70, 76)
	_portrait.mouse_filter = MOUSE_FILTER_IGNORE
	masthead.add_child(_portrait)
	for art: Texture2D in [HALO, PORTRAIT]:
		var texture := DungeonStyle.image_rect(art, false)
		_portrait.add_child(texture)
		texture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var titles := DungeonStyle.column(1)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	masthead.add_child(titles)
	titles.add_child(DungeonStyle.label("ЛИСТ ПЕРСОНАЖА", 12, DungeonStyle.GOLD))
	titles.add_child(DungeonStyle.label("Путник", 29, DungeonStyle.PAPER, true))
	_level = DungeonStyle.label("", 14)
	_level.name = "CharacterLevel"
	titles.add_child(_level)
	var close := DungeonStyle.button("×", 46, 25)
	close.name = "CloseCharacterSheet"
	close.custom_minimum_size.x = 46
	close.size_flags_vertical = SIZE_SHRINK_CENTER
	close.tooltip_text = "Закрыть (Esc)"
	close.pressed.connect(dismiss)
	masthead.add_child(close)

	var trim := DungeonStyle.shade(Color("#967046"))
	trim.custom_minimum_size.y = 2
	stack.add_child(trim)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	stack.add_child(_inset(tabs, 5, 12))
	for title: String in ["Путник", "Навыки", "Знания", "Заклинания"]:
		var button := DungeonStyle.button(title, 44, 15)
		button.name = ["OverviewTab", "SkillsTab", "KnowledgeTab", "SpellbookTab"][_tab_buttons.size()]
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.tooltip_text = title
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 18)
		button.add_theme_constant_override("h_separation", 6)
		button.pressed.connect(_switch.bind(_tab_buttons.size()))
		tabs.add_child(button)
		_tab_buttons.append(button)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(_scroll)
	_body = DungeonStyle.column(9)
	var margin := _inset(_body, 9, 14)
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(margin)
	resized.connect(_fit)
	_fit()
	hide()

func _fit() -> void:
	# Leave the frame full width on a phone; keep reading columns bounded on desktop.
	var frame := _sheet.get_parent() as MarginContainer
	var horizontal := maxf(10.0, (size.x - 620.0) * 0.5)
	frame.offset_left = horizontal
	frame.offset_right = -horizontal
	_portrait.visible = size.y >= 470.0
	frame.offset_top = 10
	frame.offset_bottom = -10
	# All four destinations stay on one row in portrait without clipping the longest label.
	var wide_tabs := size.x >= 490.0
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].icon = TAB_GLYPHS[i] if wide_tabs else null
		_tab_buttons[i].add_theme_font_size_override("font_size", 15 if wide_tabs else (12 if size.x < 370.0 else 13))

func present(player: PlayerState, expedition: String, opening_tab := 0) -> void:
	_player = player
	_expedition = expedition
	_spell_category = "all"
	_spell_school = ""
	_spell_open_tiers.clear()
	show()
	_switch(clampi(opening_tab, 0, SPELL_TAB))

func dismiss() -> void:
	if not visible:
		return
	hide()
	_player = null
	closed.emit()

func _switch(index: int) -> void:
	if _player == null:
		return
	_tab = index
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].set_pressed_no_signal(i == index)
	reload()
	_scroll.set_deferred("scroll_vertical", 0)

func reload() -> void:
	if _player == null:
		return
	for node in _body.get_children():
		_body.remove_child(node)
		node.queue_free()
	_level.text = "Уровень %d" % _player.level
	match _tab:
		0: _overview()
		1: _skills()
		2: _knowledge()
		SPELL_TAB: _spellbook()

func _overview() -> void:
	var p := _player
	var progress := _card("Опыт персонажа")
	_meter(progress, "До следующего уровня", p.experience, p.experience_target, DungeonStyle.GOLD, "CharacterXP")
	var vitals := _card("Состояние")
	var health := HealthMeter.make(Color("#e67b6e"), 8)
	health.name = "CharacterHealth"
	_row(vitals, "Здоровье", HealthMeter.amount_text(p.hp, p.max_hp, p.recoverable_hp()))
	health.set_health(p.hp, p.max_hp, p.recoverable_hp())
	vitals.add_child(health)
	if p.wound_hp > 0:
		_note(vitals, "Тяжёлые ранения: −%d к максимуму до лечения." % p.wound_hp)
	_meter(vitals, "Выносливость", p.field_stamina(), p.field_stamina_max(), GREEN, "CharacterStamina")
	_mana_meter(vitals, "CharacterMana")
	_meter(vitals, "Концентрация", p.knowledge.concentration, Knowledge.CONCENTRATION_MAX, Color("#b09af0"), "CharacterFocus")
	var attrs := _card("Характеристики")
	_row(attrs, "Сила", str(p.strength))
	_row(attrs, "Ловкость", str(p.agility))
	_row(attrs, "Интеллект", str(p.intellect))
	var armor := p.inventory.armor()
	_row(attrs, "Защита", "%d  (%d + %d)" % [p.effective_defense(), p.defense, armor] if armor > 0 else str(p.effective_defense()))
	_row(attrs, "Инициатива", str(100 + (maxi(1, p.agility) - 1) * 7))
	if not _expedition.is_empty():
		_note(_body, _expedition)

func _skills() -> void:
	var card := _card("Боевой опыт")
	_note(card, "Засчитываются успешные действия в настоящих боях.")
	for spec: Array in SKILLS:
		var key: String = spec[0]
		var count := int(_player.knowledge.skills.get(key, 0))
		_row(card, spec[1], str(count), "Skill_" + key)
		var description: String = spec[2]
		if key in ["strike", "block", "dodge"]:
			description += " · бонус +%d" % int(_player.knowledge.skill_bonus(key))
		_note(card, description)

func _knowledge() -> void:
	var book := _player.knowledge
	var school := Knowledge.MATH
	var rank := book.rank(school)
	var points := int(book.points.get(school, 0))
	var card := _card("Математика", BLUE)
	_row(card, "Ранг школы", str(rank), "MathRank")
	if rank < Knowledge.MAX_RANK:
		var floor_xp := Knowledge.points_for_rank(rank)
		var next_xp := Knowledge.points_for_rank(rank + 1)
		_meter(card, "Опыт в этом ранге", points - floor_xp, next_xp - floor_xp, BLUE, "MathXP")
	else:
		_note(card, "Достигнут максимальный ранг.")
	_row(card, "Всего мастерства", str(points))
	_row(card, "Бонус к урону школы", "+%d%%" % roundi((Knowledge.scale(rank) - 1.0) * 100.0))
	_mana_meter(card, "MathMana")
	if book.concentration_wait() > 0:
		_note(card, "+1 концентрация через %d ходов на карте." % book.concentration_wait())
	_note(card, "В безопасном месте ману восстанавливает медитация. Учебный стол снимает блокировку и развивает мастерство.")

func _spellbook() -> void:
	var specs := Knowledge.spell_specs()
	var categories := {}
	var schools := {}
	for spec in specs:
		categories[spec["category"]] = true
		for field: String in ["cost", "requires"]:
			var values: Dictionary = spec[field]
			for school: String in values:
				if Knowledge.SCHOOLS.has(school):
					schools[school] = true
	if not categories.has(_spell_category):
		_spell_category = "all"
	if not schools.has(_spell_school):
		_spell_school = ""

	var filter := _card("Книга заклинаний")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	filter.add_child(row)
	_spell_category_buttons.clear()
	for category: Array in SPELL_CATEGORIES:
		var id: String = category[0]
		if id != "all" and not categories.has(id):
			continue
		var button := DungeonStyle.button(category[1], 40, 13)
		button.name = "SpellFilter_" + id
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.set_pressed_no_signal(_spell_category == id)
		button.pressed.connect(_set_spell_category.bind(id))
		row.add_child(button)
		_spell_category_buttons[id] = button
	var school_filter := OptionButton.new()
	school_filter.name = "SpellSchoolFilter"
	school_filter.custom_minimum_size.y = 40
	school_filter.add_theme_font_size_override("font_size", 14)
	school_filter.add_item("Все школы")
	school_filter.set_item_metadata(0, "")
	for school: String in Knowledge.SCHOOLS:
		if not schools.has(school):
			continue
		var idx := school_filter.item_count
		school_filter.add_item(Knowledge.SCHOOLS[school][0])
		school_filter.set_item_metadata(idx, school)
		if _spell_school == school:
			school_filter.select(idx)
	school_filter.item_selected.connect(func(index: int) -> void:
		_spell_school = str(school_filter.get_item_metadata(index))
		_rebuild_spell_results()
	)
	filter.add_child(school_filter)
	_note(filter, "Ранг ниже рекомендации усложняет пример, но не закрывает заклинание.")

	_spell_results = DungeonStyle.column(9)
	_spell_results.name = "SpellbookResults"
	_body.add_child(_spell_results)
	_rebuild_spell_results()

func _set_spell_category(id: String) -> void:
	_spell_category = id
	for key: String in _spell_category_buttons:
		(_spell_category_buttons[key] as Button).set_pressed_no_signal(key == id)
	_rebuild_spell_results()

func _rebuild_spell_results() -> void:
	for node in _spell_results.get_children():
		_spell_results.remove_child(node)
		node.queue_free()
	var families := {}
	for spec in Knowledge.spell_specs():
		var cost: Dictionary = spec["cost"]
		var required: Dictionary = spec["requires"]
		if _spell_category != "all" and spec["category"] != _spell_category:
			continue
		if not _spell_school.is_empty() and not cost.has(_spell_school) and not required.has(_spell_school):
			continue
		var id: String = spec["id"]
		if not families.has(id):
			families[id] = []
		(families[id] as Array).append(spec)
	for id: String in families:
		_spell_family(id, families[id])
	if families.is_empty():
		_note(_spell_results, "Нет заклинаний с такими фильтрами.")

func _spell_family(id: String, tiers: Array) -> void:
	tiers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tier"]) < int(b["tier"]))
	var first: Dictionary = tiers[0]
	var category: String = first["category"]
	var tint := Color("#83b8fa") if category == "attack" else DungeonStyle.GOLD
	if category == "defense":
		tint = GREEN
	var card := _card(first["name"], tint, _spell_results)
	card.get_parent().name = "SpellFamily_" + id
	var category_label := category
	for entry: Array in SPELL_CATEGORIES:
		if category == entry[0]:
			category_label = entry[1]
			break
	var target: String = first["target"]
	var aim := "Одна цель"
	match target:
		"any": aim = "Любая живая цель"
		"enemies": aim = "Урон по площади"
	_note(card, "%s · %s" % [category_label, aim])
	_note(card, first["description"])
	var book := _player.knowledge
	var current := int(_spell_open_tiers.get(id, book.quick_spell_tier if book.quick_spell_id == id else first["tier"]))
	var active: Dictionary = first
	for spec: Dictionary in tiers:
		if int(spec["tier"]) == current:
			active = spec
			break
	if tiers.size() > 1:
		var selector := HBoxContainer.new()
		selector.add_theme_constant_override("separation", 5)
		card.add_child(selector)
		for spec: Dictionary in tiers:
			var step := int(spec["tier"])
			var token := _tier_label(step)
			var button := DungeonStyle.button(token, 38, 13)
			button.name = "SpellTierTab_%s_%d" % [id, step]
			button.size_flags_horizontal = SIZE_EXPAND_FILL
			button.tooltip_text = "Ступень %d" % step
			if book.quick_spell_id == id and book.quick_spell_tier == step:
				button.text += "  ✓"
				button.tooltip_text += " (быстрый слот)"
			button.toggle_mode = true
			button.set_pressed_no_signal(step == int(active["tier"]))
			button.pressed.connect(_open_spell_tier.bind(id, step))
			selector.add_child(button)
	_spell_tier(card, id, active, tint)

func _open_spell_tier(id: String, tier: int) -> void:
	_spell_open_tiers[id] = tier
	_rebuild_spell_results()

static func _tier_label(tier: int) -> String:
	var roman := ["I", "II", "III", "IV", "V"]
	return roman[tier - 1] if tier > 0 and tier <= roman.size() else str(tier)

func _spell_tier(card: VBoxContainer, id: String, spec: Dictionary, tint: Color) -> void:
	var panel := PanelContainer.new()
	panel.name = "SpellTier_%s_%d" % [id, int(spec["tier"])]
	panel.add_theme_stylebox_override("panel", DungeonStyle.box(Color("#1a1b24"), Color("#443a36"), 7))
	card.add_child(panel)
	var tier := DungeonStyle.column(3)
	panel.add_child(tier)
	var bounds: Vector2 = spec["bounds"]
	var effect := "лечение" if id == "heal" else "урон"
	var headline := DungeonStyle.label("Ступень %d   ·   %s %d–%d" % [int(spec["tier"]), effect,
		roundi(bounds.x), roundi(bounds.y)], 14, tint, true)
	headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tier.add_child(headline)
	var book := _player.knowledge
	var cost: Dictionary = spec["cost"]
	var requirements: Dictionary = spec["requires"]
	for school: String in Knowledge.SCHOOLS:
		if cost.has(school):
			var amount := int(cost[school])
			var stocked := book.energy(school, _player.intellect)
			var details := Knowledge.SCHOOLS[school][1] as String
			_spell_detail(tier, "%s: цена %d · запас %d" % [details, amount, stocked],
				DungeonStyle.PAPER if stocked >= amount else Color("#ed9c83"))
		if requirements.has(school):
			var actual := book.rank(school)
			var expected := int(requirements[school])
			var detail := "%s: ранг %d / %d рекомендовано" % [Knowledge.SCHOOLS[school][0], actual, expected]
			if actual < expected:
				detail += " · сложнее"
			_spell_detail(tier, detail, DungeonStyle.MUTED if actual >= expected else DungeonStyle.GOLD)
	if not book.afford(cost, _player.intellect):
		_spell_detail(tier, "Не хватает маны для этой ступени.", Color("#ed9c83"))
	var step := int(spec["tier"])
	var selected := book.quick_spell_id == id and book.quick_spell_tier == step
	var quick := DungeonStyle.button("✓ В быстром слоте" if selected else "В быстрый слот", 40, 13)
	quick.name = "SpellQuick_%s_%d" % [id, step]
	quick.toggle_mode = true
	quick.set_pressed_no_signal(selected)
	quick.tooltip_text = "Выбрать для каста одним нажатием в бою"
	quick.pressed.connect(_set_quick_spell.bind(id, step))
	tier.add_child(quick)

func _set_quick_spell(id: String, tier: int) -> void:
	_player.knowledge.set_quick_spell(id, tier)
	_rebuild_spell_results()

func _spell_detail(host: VBoxContainer, text: String, tint: Color) -> void:
	var label := DungeonStyle.label(text, 13, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(label)

func _mana_meter(host: VBoxContainer, node_name: String) -> void:
	var book := _player.knowledge
	var school := Knowledge.MATH
	var amount := book.energy(school, _player.intellect)
	var total := book.total_capacity(school, _player.intellect)
	var cap := book.capacity(school, _player.intellect)
	_row(host, "Исчисление", HealthMeter.amount_text(amount, total, cap))
	var bar := HealthMeter.make(BLUE, 8, true)
	bar.name = node_name
	bar.set_health(amount, total, cap)
	host.add_child(bar)
	if total > cap:
		_note(host, "Заблокировано %d ед. Учёба возвращает доступ к запасу." % (total - cap))

func _card(title: String, tint: Color = DungeonStyle.GOLD, parent: VBoxContainer = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	var edge := DungeonStyle.box(Color("#232128"), Color("#624c39"), 9)
	edge.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", edge)
	(_body if parent == null else parent).add_child(panel)
	var card := DungeonStyle.column(5)
	panel.add_child(card)
	card.add_child(DungeonStyle.label(title, 19, tint, true))
	var rule := DungeonStyle.shade(Color("#705339"))
	rule.custom_minimum_size.y = 1
	card.add_child(rule)
	return card

func _row(host: VBoxContainer, title: String, value: String, node_name := "") -> void:
	var line := HBoxContainer.new()
	host.add_child(line)
	var caption := DungeonStyle.label(title, 15)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(caption)
	var number := DungeonStyle.label(value, 15, DungeonStyle.GOLD, true)
	if not node_name.is_empty():
		number.name = node_name
	line.add_child(number)

func _meter(host: VBoxContainer, title: String, value: int, maximum: int, tint: Color, node_name: String) -> void:
	_row(host, title, "%d / %d" % [value, maximum])
	var bar := DungeonStyle.bar(tint, 7)
	bar.name = node_name
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.max_value = maxi(1, maximum)
	bar.value = value
	host.add_child(bar)

func _note(host: VBoxContainer, text: String) -> void:
	var caption := DungeonStyle.label(text, 13, DungeonStyle.MUTED)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(caption)

static func _inset(child: Control, vertical: int, horizontal: int) -> MarginContainer:
	var padding := MarginContainer.new()
	for side in ["top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, vertical)
	for side in ["left", "right"]:
		padding.add_theme_constant_override("margin_" + side, horizontal)
	padding.add_child(child)
	return padding
