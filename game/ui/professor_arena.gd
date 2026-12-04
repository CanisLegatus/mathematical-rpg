class_name ProfessorArena
extends Control
## Canvas for the voluntary sparring match at the Old Outpost.

signal closed

const PAPER := Color("#ede2cf")
const GOLD := Color("#e5be86")
const MUTED := Color("#c1b6a6")
const BLUE := Color("#99d3f0")
const EDGE := Color("#80613e")
const OPENING := "«Начинайте. Мне любопытно, где вы ошибётесь»."
const BG := "res://assets/professor/arena_background.jpg"
const HERO := "res://assets/professor/arena_hero.png"

var _duel: ProfessorDuel
var _root: VBoxContainer
var _stage: Control
var _artwork: TextureRect
var _combat_fx: ProfessorArenaFX
var _actions_panel: PanelContainer
var _status: Label
var _round: Label
var _left: Dictionary
var _right: Dictionary
var _buttons: Dictionary = {}
var _action_grid: GridContainer
var _question_box: VBoxContainer
var _question: Label
var _answer_options: GridContainer
var _answer: LineEdit
var _result: Label
var _exit: Button
var _professor: ProfessorAnimator
var _hero: TextureRect
var _hero_home: Vector2
var _effect: Label
var _player_shadow: Polygon2D
var _prof_shadow: Polygon2D
var _playing := false
var _session := 0
var _held := &""


func _ready() -> void:
	hide()
	theme = DungeonStyle.make_theme()
	var base := DungeonStyle.shade(Color("#0d1118"))
	add_child(base)
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_root = DungeonStyle.column(8)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_root.offset_left = 12
	_root.offset_right = -12
	_root.offset_top = 10
	_root.offset_bottom = -10
	_root.mouse_filter = MOUSE_FILTER_IGNORE

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	_root.add_child(heading)
	var place := DungeonStyle.label("СТАРАЯ ЗАСТАВА", 11, MUTED)
	place.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(place)
	var nameplate := _pill("СПАРРИНГ", 15, GOLD, EDGE)
	nameplate.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(nameplate)
	_round = DungeonStyle.label("", 12, GOLD)
	_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_round.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(_round)

	var fighters := HBoxContainer.new()
	fighters.add_theme_constant_override("separation", 7)
	_root.add_child(fighters)
	_left = _fighter(fighters, "Путник", Color("#7db7bc"))
	_right = _fighter(fighters, "Профессор Жульбэн", Color("#d48466"))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_root.add_child(body)

	var stage_panel := PanelContainer.new()
	stage_panel.add_theme_stylebox_override("panel", _panel(Color("#252b31"), EDGE, 2))
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(220, 180)
	_stage.size_flags_horizontal = SIZE_EXPAND_FILL
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	_stage.clip_contents = true
	stage_panel.add_child(_stage)
	stage_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(stage_panel)
	_stage.set_meta(&"frame", stage_panel)
	_build_stage()

	_actions_panel = PanelContainer.new()
	_actions_panel.add_theme_stylebox_override("panel", _panel(Color("#171d26"), EDGE, 10))
	_actions_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_root.add_child(_actions_panel)
	var controls := DungeonStyle.column(7)
	_actions_panel.add_child(controls)
	_status = DungeonStyle.label("", 15, BLUE, true)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(_status)
	_result = DungeonStyle.label("", 13, PAPER)
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.custom_minimum_size.y = 36
	_result.max_lines_visible = 2
	controls.add_child(_result)
	_action_grid = GridContainer.new()
	_action_grid.columns = 3
	_action_grid.add_theme_constant_override("h_separation", 5)
	_action_grid.add_theme_constant_override("v_separation", 5)
	controls.add_child(_action_grid)
	_add_action(ProfessorDuel.Action.STRIKE, "Удар", "Выносливость · физический урон без задачи", Color("#b56c50"))
	_add_action(ProfessorDuel.Action.BLOCK, "Блок", "Надёжно смягчить физический удар", Color("#728b8d"))
	_add_action(ProfessorDuel.Action.DODGE, "Уворот", "Расход выносливости; против сильной магии шанс мал", Color("#799e96"))
	_add_action(ProfessorDuel.Action.CAST, "Исчисление", "Математическое заклинание · задача", Color("#6096bb"))
	_add_action(ProfessorDuel.Action.COUNTER, "Контрприём", "Остановить сильную магию решением задачи", Color("#6096bb"))
	_add_action(ProfessorDuel.Action.REST, "Вдох", "Потратить ход и вернуть выносливость", Color("#a48a56"))

	_question_box = DungeonStyle.column(5)
	controls.add_child(_question_box)
	_question = DungeonStyle.label("", 23, PAPER, true)
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_box.add_child(_question)
	_answer_options = GridContainer.new()
	_answer_options.columns = 4
	_answer_options.add_theme_constant_override("h_separation", 5)
	_answer_options.add_theme_constant_override("v_separation", 5)
	_question_box.add_child(_answer_options)
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	_question_box.add_child(input_row)
	_answer = LineEdit.new()
	_answer.placeholder_text = "Введи ответ"
	_answer.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_answer.size_flags_horizontal = SIZE_EXPAND_FILL
	_answer.custom_minimum_size.y = 43
	_answer.max_length = 12
	_answer.text_submitted.connect(_send_answer)
	input_row.add_child(_answer)
	var send := _button("Ответить", BLUE)
	send.pressed.connect(func() -> void: _send_answer(_answer.text))
	input_row.add_child(send)
	_exit = _button("Остановить спарринг", GOLD)
	_exit.pressed.connect(_leave)
	controls.add_child(_exit)
	resized.connect(_responsive.bind(body, stage_panel))
	_responsive(body, stage_panel)


func _build_stage() -> void:
	_artwork = DungeonStyle.image_rect(_load_art(BG, "res://assets/backdrop.png"), false)
	_artwork.stretch_mode = TextureRect.STRETCH_SCALE
	_stage.add_child(_artwork)
	var shade := DungeonStyle.shade(Color(0.06, 0.09, 0.12, 0.14))
	_stage.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_player_shadow = _shadow()
	_stage.add_child(_player_shadow)
	_prof_shadow = _shadow()
	_stage.add_child(_prof_shadow)
	_hero = DungeonStyle.image_rect(_load_art(HERO, "res://assets/hero.png"), false)
	_stage.add_child(_hero)
	_professor = ProfessorAnimator.new()
	_professor.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_professor)
	_professor.impact.connect(_professor_impact)
	_combat_fx = ProfessorArenaFX.new()
	_stage.add_child(_combat_fx)
	_combat_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_effect = DungeonStyle.label("", 26, GOLD, true)
	_effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_effect.mouse_filter = MOUSE_FILTER_IGNORE
	_effect.hide()
	_stage.add_child(_effect)
	_stage.resized.connect(_layout_stage)
	_layout_stage()


func _responsive(body: HBoxContainer, stage_panel: PanelContainer) -> void:
	var landscape := size.x > size.y * 1.16 and size.x >= 620.0
	if landscape and _actions_panel.get_parent() != body:
		_actions_panel.reparent(body, false)
		_actions_panel.custom_minimum_size.x = 265.0
		_actions_panel.size_flags_horizontal = SIZE_FILL
		stage_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	elif not landscape and _actions_panel.get_parent() != _root:
		_actions_panel.reparent(_root, false)
		_actions_panel.custom_minimum_size.x = 0.0
		_actions_panel.size_flags_horizontal = SIZE_EXPAND_FILL


func _layout_stage() -> void:
	if _hero == null:
		return
	var w := _stage.size.x
	var h := _stage.size.y
	var floor_y := h * 0.88
	var art_size := _artwork.texture.get_size()
	_artwork.size = art_size * maxf(w / art_size.x, h / art_size.y)
	_artwork.position = Vector2((w - _artwork.size.x) * 0.055, (h - _artwork.size.y) * 0.75)
	var figure_height := minf(h * 0.78, w * 0.77)
	var hero_ratio := _hero.texture.get_size().aspect()
	_hero.size.y = minf(figure_height * 0.91, w * 0.40 / hero_ratio)
	_hero.size.x = _hero.size.y * hero_ratio
	_hero_home = Vector2(w * 0.27 - _hero.size.x * 0.5, floor_y - _hero.size.y * 0.985)
	_hero.position = _hero_home
	_hero.pivot_offset = Vector2(_hero.size.x * 0.5, _hero.size.y * 0.9)
	_professor.size = Vector2(minf(w * 0.57, figure_height * 0.85), figure_height)
	_professor.position = Vector2(w * 0.70 - _professor.size.x * 0.5, floor_y - figure_height * 0.98)
	_player_shadow.position = Vector2(w * 0.27, floor_y)
	_prof_shadow.position = Vector2(w * 0.70, floor_y)
	_effect.size = Vector2(w * 0.46, 35)


static func _shadow() -> Polygon2D:
	var result := Polygon2D.new()
	var shape := PackedVector2Array()
	for i in range(24):
		var angle := TAU * float(i) / 24
		shape.append(Vector2(cos(angle) * 29.0, sin(angle) * 6.0))
	result.polygon = shape
	result.color = Color(0.02, 0.025, 0.03, 0.48)
	return result


func _fighter(parent: HBoxContainer, title: String, accent: Color) -> Dictionary:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _panel(Color("#191d25"), Color("#564737"), 6))
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(frame)
	var stack := DungeonStyle.column(2)
	frame.add_child(stack)
	var display_name := DungeonStyle.label(title, 14, PAPER, true)
	display_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(display_name)
	var hp := DungeonStyle.bar(accent, 7)
	stack.add_child(hp)
	var meters := DungeonStyle.label("", 11, MUTED)
	stack.add_child(meters)
	return {"hp": hp, "meters": meters}


func _add_action(action: int, title: String, hint: String, accent: Color) -> void:
	var button := _button(title, accent)
	button.tooltip_text = hint
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(_action.bind(action))
	_action_grid.add_child(button)
	_buttons[action] = button


static func _panel(fill: Color, border: Color, padding: int) -> StyleBoxFlat:
	var style := DungeonStyle.box(fill, border, padding)
	style.set_corner_radius_all(7)
	return style


static func _pill(message: String, font_size: int, color: Color, border: Color) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override("panel", _panel(Color("#23252b"), border, 3))
	var label := DungeonStyle.label(message, font_size, color, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_child(label)
	return result


static func _button(title: String, accent: Color) -> Button:
	var btn := DungeonStyle.button(title, 42, 13)
	btn.add_theme_stylebox_override("normal", _panel(Color("#202a34"), accent.darkened(0.16), 5))
	btn.add_theme_stylebox_override("hover", _panel(Color("#31404d"), accent, 5))
	btn.add_theme_stylebox_override("pressed", _panel(Color("#172a34"), accent.lightened(0.18), 5))
	btn.add_theme_stylebox_override("disabled", _panel(Color("#191d25"), Color("#363843"), 5))
	btn.add_theme_color_override("font_disabled_color", Color("#918b82"))
	return btn


static func _load_art(path: String, fallback: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else load(fallback) as Texture2D


func present(duel: ProfessorDuel) -> void:
	_session += 1
	_playing = false
	_duel = duel
	_answer.clear()
	_effect.hide()
	_held = &""
	show()
	_update()
	_telegraph()


func _update() -> void:
	var choosing := _duel.phase == ProfessorDuel.Phase.CHOOSE and not _playing
	var question := _duel.phase == ProfessorDuel.Phase.QUESTION and not _playing
	var ended := _is_finished() and not _playing
	if not _playing:
		_round.text = "ХОД %02d" % _duel.round_number
		_set_fighter(_left, _duel.player_hp, _duel.player_hp_max, _duel.player_stamina, _duel.player_calc)
		_set_fighter(_right, _duel.professor_hp, _duel.professor_hp_max, _duel.professor_stamina, _duel.professor_calc)
		_result.text = OPENING if _duel.round_number == 1 and _duel.phase == ProfessorDuel.Phase.CHOOSE else _duel.last_message
	_status.text = _status_text()
	_status.add_theme_color_override("font_color", BLUE if question or _duel.intent in [ProfessorDuel.Intent.FORCE, ProfessorDuel.Intent.WEAK_FORCE] and not ended else GOLD)
	_action_grid.visible = not question and not ended
	for action: int in _buttons:
		_buttons[action].disabled = not choosing or not _duel.can_choose(action)
	var cast: Button = _buttons[ProfessorDuel.Action.CAST]
	cast.text = "Без заряда" if _duel.player_calc <= 0 else "Исчисление"
	var dodge: Button = _buttons[ProfessorDuel.Action.DODGE]
	dodge.text = "Уворот 2,5%" if _duel.intent == ProfessorDuel.Intent.FORCE and not _playing else "Уворот"
	dodge.tooltip_text = "Текущий шанс уворота: %.1f%%" % (_duel.dodge_chance() * 100.0)
	_question_box.visible = question
	if question:
		_question.text = _duel.question_prompt
		for option in _answer_options.get_children():
			_answer_options.remove_child(option)
			option.queue_free()
		for value: String in _duel.question_options:
			var option := _button(value, BLUE)
			option.size_flags_horizontal = SIZE_EXPAND_FILL
			option.pressed.connect(_send_answer.bind(value))
			_answer_options.add_child(option)
		_answer_options.visible = not _duel.question_options.is_empty()
	_exit.text = "Вернуться к заставе" if ended else "Остановить спарринг"
	_exit.disabled = _playing


func _set_fighter(cursor: Dictionary, health: int, max_health: int, stamina: int, calc: int) -> void:
	var hp: ProgressBar = cursor["hp"]
	hp.max_value = max_health
	hp.value = health
	var detail: Label = cursor["meters"]
	detail.text = "%d/%d ЗД  ·  %d ВЫН  ·  %d ÷" % [health, max_health, stamina, calc]
	detail.tooltip_text = "%d здоровья · %d выносливости · %d Исчисления" % [health, stamina, calc]


func _status_text() -> String:
	if _playing:
		return "Обмен приёмами"
	if _duel.phase == ProfessorDuel.Phase.VICTORY:
		return "Спарринг выигран"
	if _duel.phase == ProfessorDuel.Phase.DEFEAT:
		return "Профессор остановил бой"
	if _duel.phase == ProfessorDuel.Phase.QUESTION:
		return "Математика · выбери или введи ответ"
	match _duel.intent:
		ProfessorDuel.Intent.BOOK:
			return "Поднимает книгу · физический удар"
		ProfessorDuel.Intent.FORCE:
			return "Читает формулу · силовой толчок"
		ProfessorDuel.Intent.WEAK_FORCE:
			return "Кристаллы погасли · слабый толчок"
		_:
			return "Переводит дух"


func _is_finished() -> bool:
	return _duel.phase in [ProfessorDuel.Phase.VICTORY, ProfessorDuel.Phase.DEFEAT]


func _action(action: int) -> void:
	if _duel == null or _playing or not _duel.choose(action):
		return
	if _duel.phase == ProfessorDuel.Phase.QUESTION:
		_answer.clear()
		_update()
	else:
		_play_exchange()


func _send_answer(value: String) -> void:
	if _duel == null or _playing or _duel.phase != ProfessorDuel.Phase.QUESTION:
		return
	if not _duel.answer(value):
		_result.text = "Введи целое число."
		return
	_answer.release_focus()
	_play_exchange()


func _telegraph() -> void:
	if _duel == null or _is_finished():
		_held = &""
		_professor.play(&"idle")
		return
	var state := _state_for_intent()
	_held = state
	_professor.play(state, state != &"idle")


func _state_for_intent() -> StringName:
	match _duel.intent:
		ProfessorDuel.Intent.BOOK:
			return &"book"
		ProfessorDuel.Intent.FORCE:
			return &"cast"
		ProfessorDuel.Intent.WEAK_FORCE:
			return &"weak_cast"
	return &"idle"


func _play_exchange() -> void:
	_playing = true
	_update()
	var token := _session
	var held_played := false
	for event: Dictionary in _duel.last_exchange:
		if token != _session or not is_inside_tree():
			return
		var kind: String = event.get("kind", "")
		var actor: String = event.get("actor", "")
		if actor == "professor" and kind in ["book", "force", "weak_force"]:
			var state := &"book" if kind == "book" else (&"cast" if kind == "force" else &"weak_cast")
			_hero_response(event)
			if _held == state:
				_professor.resume()
			else:
				_professor.play(state)
			held_played = true
			_held = &""
			await _professor.finished
		elif actor == "player" and kind in ["strike", "force", "weak_force"]:
			_player_motion(kind, event.get("damage", 0))
			await _stage.get_tree().create_timer(0.40).timeout
	if token != _session:
		return
	if not held_played and _held != &"idle":
		_professor.play(&"idle")
	_playing = false
	_update()
	_telegraph()


func _hero_response(event: Dictionary) -> void:
	var kind: String = event.get("kind", "")
	var damage: int = event.get("damage", 0)
	var outcome := "Разложено" if event.get("countered", false) else ("Блок" if event.get("blocked", false) else ("Мимо" if damage == 0 else ""))
	# Defer the reaction to the animator's contact event, not the action tap.
	_stage.set_meta(&"hero_reaction", {"outcome": outcome, "damage": damage, "force": kind != "book"})


func _professor_impact(_state: StringName) -> void:
	if not _playing or not _stage.has_meta(&"hero_reaction"):
		return
	var response: Dictionary = _stage.get_meta(&"hero_reaction")
	_stage.remove_meta(&"hero_reaction")
	var damage: int = response["damage"]
	var shift := -19.0 if response["force"] else -12.0
	var outcome: String = response["outcome"]
	if outcome in ["Разложено", "Блок"]:
		_combat_fx.fire(&"ward" if outcome == "Разложено" else &"shield", Vector2(0.38, 0.57), Vector2(0.38, 0.57))
	_flash(outcome if not outcome.is_empty() else "−%d" % damage, 0.27, Color("#f3af8c") if damage > 0 else BLUE)
	var motion := create_tween().set_trans(Tween.TRANS_QUAD)
	motion.tween_property(_hero, "position:x", _hero_home.x + shift, 0.075).set_ease(Tween.EASE_OUT)
	motion.tween_property(_hero, "position:x", _hero_home.x, 0.18).set_ease(Tween.EASE_IN_OUT)


func _player_motion(kind: String, damage: int) -> void:
	var motion := create_tween().set_trans(Tween.TRANS_QUAD)
	var lunge := minf(52.0, _stage.size.x * 0.17) if kind == "strike" else 6.0
	var old_modulate := _hero.modulate
	if kind != "strike":
		_hero.modulate = Color("#aee7ff")
	motion.tween_property(_hero, "position:x", _hero_home.x + lunge, 0.12).set_ease(Tween.EASE_IN)
	motion.tween_callback(func() -> void:
		if kind != "strike":
			_combat_fx.fire(&"weak" if kind == "weak_force" else &"force", Vector2(0.40, 0.56), Vector2(0.68, 0.53))
		else:
			_combat_fx.fire(&"slash", Vector2(0.47, 0.57), Vector2(0.64, 0.53))
		if damage > 0:
			_professor.play(&"hurt")
			_held = &""
		_flash("−%d" % damage if damage > 0 else "Мимо", 0.70, GOLD if kind == "strike" else BLUE)
	)
	motion.tween_property(_hero, "position:x", _hero_home.x, 0.19).set_ease(Tween.EASE_OUT)
	motion.tween_callback(func() -> void: _hero.modulate = old_modulate)


func _flash(text: String, anchor: float, color: Color) -> void:
	_effect.text = text
	_effect.modulate = color
	_effect.position = Vector2(_stage.size.x * anchor - _effect.size.x * 0.5, _stage.size.y * 0.22)
	_effect.show()
	var fade := create_tween().set_parallel(true)
	fade.tween_property(_effect, "modulate:a", 0.0, 0.35)
	fade.tween_property(_effect, "position:y", _stage.size.y * 0.16, 0.35)


func _leave() -> void:
	if _playing:
		return
	_session += 1
	_duel = null
	_held = &""
	_professor.play(&"idle")
	hide()
	closed.emit()
