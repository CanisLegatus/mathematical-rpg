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
const PLAYER_X := 0.185
const PROFESSOR_X := 0.815
const FEEDBACK_LIFETIME := 1.75
const STAMINA_COLOR := Color("#b5ce83")
const MAGIC_COLOR := Color("#78bdf5")
const URGENT := Color("#ff775c")
const FAST_FLIGHT := 0.19
const SLOW_IN := 0.16
const ZOOM_OUT := 0.39
const SHATTER_HOLD := 0.22
const DAMAGE_LENS: Shader = preload("res://game/ui/professor_damage_lens.gdshader")
enum Shot { NONE, WINDUP, SLOW, FINISH, RECOVER }
enum Beat { NONE, CHARGE, TRAVEL, HIT, FIZZLE, EVADE }
const BOLT_TRAVEL := 0.33
const EVADE_BEAT := 0.39

var _duel: ProfessorDuel
var _root: VBoxContainer
var _stage: Control
var _scene: Control
var _projectile: ProfessorProjectile
var _zoom_veil: ColorRect
var _vision: ColorRect
var _accents: ProfessorCombatImpact
var _angle_age := 10.0
var _kick_power := 0.0
var _kick_direction := Vector2.RIGHT
var _vision_age := 10.0
var _vision_power := 0.0
var _vision_direction := Vector2.LEFT
var _focus_strength := 0.0
var _beat := Beat.NONE
var _beat_age := 0.0
var _beat_progress := 0.0
var _beat_weak := false
var _beat_hit_strength := 0.50
var _evade_from := Vector2.ZERO
var _focus_point := Vector2.ZERO
var _shot := Shot.NONE
var _shot_age := 0.0
var _shot_progress := 0.0
var _shot_result := false
var _shot_start := 0.0
var _shot_end := 1.0
var _arrival := false
var _normal_flight := -1.0
var _normal_strength := 1.0
var _question_action := -1
var _deadline_ms := -1
var _clock_bar: ProgressBar
var _clock_readout: Label
var _clock_fill: StyleBoxFlat
var _send: Button
var _keypad_grid: GridContainer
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
var _answer: LineEdit
var _result: Label
var _exit: Button
var _professor: ProfessorAnimator
var _hero: TextureRect
var _hero_home: Vector2
var _feedback: Control
var _player_shadow: Polygon2D
var _playing := false
var _session := 0
var _held := &""
var _chrome_scale := 1.0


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
	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 9)
	_question_box.add_child(clock_row)
	_clock_bar = DungeonStyle.bar(MAGIC_COLOR, 9)
	_clock_bar.max_value = 1.0
	_clock_bar.step = 0.0
	_clock_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_clock_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_clock_fill = _clock_bar.get_theme_stylebox("fill") as StyleBoxFlat
	clock_row.add_child(_clock_bar)
	_clock_readout = DungeonStyle.label("", 15, MAGIC_COLOR, true)
	_clock_readout.custom_minimum_size.x = 50
	_clock_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_row.add_child(_clock_readout)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	_question_box.add_child(input_row)
	_answer = LineEdit.new()
	_answer.placeholder_text = "Ответ"
	_answer.virtual_keyboard_enabled = false
	_answer.size_flags_horizontal = SIZE_EXPAND_FILL
	_answer.custom_minimum_size.y = 42
	_answer.max_length = 9
	_answer.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_answer.text_submitted.connect(_send_answer)
	input_row.add_child(_answer)
	_send = _button("Ответить", BLUE)
	_send.pressed.connect(func() -> void: _send_answer(_answer.text))
	input_row.add_child(_send)
	_keypad_grid = GridContainer.new()
	_keypad_grid.columns = 4
	_keypad_grid.add_theme_constant_override("h_separation", 5)
	_keypad_grid.add_theme_constant_override("v_separation", 5)
	_question_box.add_child(_keypad_grid)
	for mark in ["1", "2", "3", "⌫", "4", "5", "6", "−", "7", "8", "9", "0"]:
		var key := _button(mark, BLUE if mark.is_valid_int() else MUTED)
		key.focus_mode = FOCUS_NONE
		key.size_flags_horizontal = SIZE_EXPAND_FILL
		key.pressed.connect(_keypad.bind(mark))
		_keypad_grid.add_child(key)
	_exit = _button("Остановить спарринг", GOLD)
	_exit.pressed.connect(_leave)
	controls.add_child(_exit)
	resized.connect(_responsive.bind(body, stage_panel))
	_responsive(body, stage_panel)


func _build_stage() -> void:
	_scene = Control.new()
	_scene.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_scene)
	_artwork = DungeonStyle.image_rect(_load_art(BG, "res://assets/backdrop.png"), false)
	_artwork.stretch_mode = TextureRect.STRETCH_SCALE
	_scene.add_child(_artwork)
	var shade := DungeonStyle.shade(Color(0.06, 0.09, 0.12, 0.14))
	_scene.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_player_shadow = _shadow()
	_scene.add_child(_player_shadow)
	_hero = DungeonStyle.image_rect(_load_art(HERO, "res://assets/hero.png"), false)
	_scene.add_child(_hero)
	_professor = ProfessorAnimator.new()
	_professor.mouse_filter = MOUSE_FILTER_IGNORE
	_scene.add_child(_professor)
	_professor.impact.connect(_professor_impact)
	_professor.force_released.connect(_force_released)
	_combat_fx = ProfessorArenaFX.new()
	_scene.add_child(_combat_fx)
	_combat_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_projectile = ProfessorProjectile.new()
	_scene.add_child(_projectile)
	_projectile.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_accents = ProfessorCombatImpact.new()
	_scene.add_child(_accents)
	_accents.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_feedback = Control.new()
	_feedback.mouse_filter = MOUSE_FILTER_IGNORE
	_scene.add_child(_feedback)
	_feedback.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_zoom_veil = DungeonStyle.shade(Color.WHITE)
	_stage.add_child(_zoom_veil)
	_zoom_veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var veil_shader := Shader.new()
	veil_shader.code = """
shader_type canvas_item;
uniform float tension : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.48, 0.52)) * vec2(1.0, 0.84);
	float edge = smoothstep(0.28, 0.68, length(p));
	float bars = max(1.0 - smoothstep(0.014, 0.043, UV.y), smoothstep(0.957, 0.986, UV.y));
	COLOR = vec4(vec3(0.027, 0.048, 0.082), max(edge * 0.87, bars * 0.62) * tension);
}
"""
	var veil_material := ShaderMaterial.new()
	veil_material.shader = veil_shader
	_zoom_veil.material = veil_material
	_vision = DungeonStyle.shade(Color.WHITE)
	_stage.add_child(_vision)
	_vision.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var vision_material := ShaderMaterial.new()
	vision_material.shader = DAMAGE_LENS
	_vision.material = vision_material
	_vision.hide()
	_stage.resized.connect(_layout_stage)
	_layout_stage()


func _responsive(body: HBoxContainer, stage_panel: PanelContainer) -> void:
	var landscape := size.x > size.y * 1.16 and size.x >= 620.0
	if landscape and _actions_panel.get_parent() != body:
		_actions_panel.reparent(body, false)
		_actions_panel.custom_minimum_size.x = 375.0
		_actions_panel.size_flags_horizontal = SIZE_FILL
		stage_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	elif not landscape and _actions_panel.get_parent() != _root:
		_actions_panel.reparent(_root, false)
		_actions_panel.custom_minimum_size.x = 0.0
		_actions_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var scale_now := 1.45 if landscape else 1.0
	if not is_equal_approx(scale_now, _chrome_scale):
		_chrome_scale = scale_now
		_scale_chrome(_root, scale_now)


func _scale_chrome(node: Node, factor: float) -> void:
	if node == _stage:
		return
	if node is Label or node is Button or node is LineEdit or node is ProgressBar:
		var control := node as Control
		if not control.has_meta(&"portrait_min"):
			control.set_meta(&"portrait_min", control.custom_minimum_size)
			control.set_meta(&"portrait_font", control.get_theme_font_size("font_size"))
		var portrait_min: Vector2 = control.get_meta(&"portrait_min")
		var portrait_font: int = control.get_meta(&"portrait_font")
		control.custom_minimum_size = portrait_min * factor
		control.add_theme_font_size_override("font_size", roundi(portrait_font * factor))
	for child: Node in node.get_children():
		_scale_chrome(child, factor)


func _layout_stage() -> void:
	if _hero == null:
		return
	var w := _stage.size.x
	var h := _stage.size.y
	_scene.size = _stage.size
	var floor_y := h * 0.88
	var art_size := _artwork.texture.get_size()
	_artwork.size = art_size * maxf(w / art_size.x, h / art_size.y)
	_artwork.position = Vector2((w - _artwork.size.x) * 0.055, (h - _artwork.size.y) * 0.75)
	var figure_height := minf(h * 0.77, w * 0.62)
	var hero_ratio := _hero.texture.get_size().aspect()
	_hero.size.y = minf(figure_height * 0.91, w * 0.35 / hero_ratio)
	_hero.size.x = _hero.size.y * hero_ratio
	var player_x := w * PLAYER_X
	var professor_x := w * PROFESSOR_X
	_hero_home = Vector2(player_x - _hero.size.x * 0.5, floor_y - _hero.size.y * 0.985)
	_hero.position = _hero_home
	_hero.pivot_offset = Vector2(_hero.size.x * 0.5, _hero.size.y * 0.9)
	_professor.size = Vector2(minf(w * 0.49, figure_height * 0.85), figure_height)
	_professor.position = Vector2(professor_x - _professor.size.x * 0.54, floor_y - figure_height * 0.965)
	_player_shadow.position = Vector2(player_x, floor_y)
	var target := _hero_contact()
	_professor.book_advance = maxf(0.0, professor_x - target.x - 247.0 * _professor.pose_unit())


func _hero_contact() -> Vector2:
	# Pixel-space anchors follow the painted hand/torso at any viewport aspect.
	return _hero_home + _hero.size * Vector2(0.76, 0.32)


func _professor_contact() -> Vector2:
	return _professor.position + _professor.pose_origin() + Vector2(-72.0, -241.0) * _professor.pose_unit()


func _stage_uv(point: Vector2) -> Vector2:
	return point / _stage.size.max(Vector2.ONE)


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
	return {
		"hp": _meter(stack, "Здоровье", accent),
		"stamina": _meter(stack, "Выносл.", STAMINA_COLOR),
		"calc": _meter(stack, "÷ Матем.", MAGIC_COLOR),
	}


func _meter(parent: VBoxContainer, title: String, tint: Color) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var caption := DungeonStyle.label(title, 10, tint)
	caption.custom_minimum_size.x = 46.0
	row.add_child(caption)
	var bar := DungeonStyle.bar(tint, 8)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(bar)
	var amount := DungeonStyle.label("", 10, PAPER)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.custom_minimum_size.x = 30.0
	row.add_child(amount)
	return {"bar": bar, "amount": amount}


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
	_clear_feedback()
	_reset_shot()
	_reset_impact()
	_held = &""
	show()
	_update()
	_telegraph()


func _update() -> void:
	var choosing := _duel.phase == ProfessorDuel.Phase.CHOOSE and not _playing
	var question := _duel.phase == ProfessorDuel.Phase.QUESTION and not _playing
	var ended := _is_finished() and not _playing
	var winding := _playing and _beat in [Beat.CHARGE, Beat.TRAVEL, Beat.HIT, Beat.FIZZLE]
	var composing := question or _shot in [Shot.FINISH, Shot.RECOVER] or winding
	var accepting := question and _deadline_ms >= 0
	if not _playing:
		_round.text = "ХОД %02d" % _duel.round_number
		_set_meter(_left["hp"], _duel.player_hp, _duel.player_hp_max)
		_sync_resources(true)
		_set_meter(_right["hp"], _duel.professor_hp, _duel.professor_hp_max)
		_sync_resources(false)
		_result.text = OPENING if _duel.round_number == 1 and _duel.phase == ProfessorDuel.Phase.CHOOSE else _duel.last_message
	_status.text = _status_text()
	_status.add_theme_color_override("font_color", BLUE if question or _duel.intent in [ProfessorDuel.Intent.FORCE, ProfessorDuel.Intent.WEAK_FORCE] and not ended else GOLD)
	_action_grid.visible = not composing and not ended
	for action: int in _buttons:
		_buttons[action].disabled = not choosing or not _duel.can_choose(action)
	var cast: Button = _buttons[ProfessorDuel.Action.CAST]
	cast.text = "Без заряда" if _duel.player_calc <= 0 else "Исчисление"
	var dodge: Button = _buttons[ProfessorDuel.Action.DODGE]
	dodge.text = "Уворот 2,5%" if _duel.intent == ProfessorDuel.Intent.FORCE and not _playing else "Уворот"
	dodge.tooltip_text = "Текущий шанс уворота: %.1f%%" % (_duel.dodge_chance() * 100.0)
	_question_box.visible = composing
	_question_box.modulate.a = 0.0 if _shot == Shot.WINDUP else 1.0
	_answer.editable = accepting
	_send.disabled = not accepting
	for key: Button in _keypad_grid.get_children():
		key.disabled = not accepting
	_result.visible = not composing
	if question:
		_question.text = _duel.question_prompt
	_exit.text = "Вернуться к заставе" if ended else "Остановить спарринг"
	_exit.disabled = _playing
	_exit.visible = not composing


func _sync_resources(player: bool) -> void:
	if player:
		_set_meter(_left["stamina"], _duel.player_stamina, _duel.player_stamina_max)
		_set_meter(_left["calc"], _duel.player_calc, _duel.player_calc_max)
	else:
		_set_meter(_right["stamina"], _duel.professor_stamina, _duel.professor_stamina_max)
		_set_meter(_right["calc"], _duel.professor_calc, _duel.professor_calc_max)


func _set_meter(meter: Dictionary, amount: int, maximum: int) -> void:
	var bar: ProgressBar = meter["bar"]
	bar.max_value = maximum
	bar.value = amount
	var detail: Label = meter["amount"]
	detail.text = "%d/%d" % [amount, maximum]


func _status_text() -> String:
	if _playing:
		return "Обмен приёмами"
	if _duel.phase == ProfessorDuel.Phase.VICTORY:
		return "Спарринг выигран"
	if _duel.phase == ProfessorDuel.Phase.DEFEAT:
		return "Профессор остановил бой"
	if _duel.phase == ProfessorDuel.Phase.QUESTION:
		if _question_action == ProfessorDuel.Action.COUNTER:
			return "Формула летит" if _shot == Shot.WINDUP else "КОНТРПРИЁМ"
		return "ИСЧИСЛЕНИЕ"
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
	# A small anticipatory jolt on each accepted move; contact adds its own directional recoil.
	var anticipation := Vector2.RIGHT if action in [ProfessorDuel.Action.STRIKE, ProfessorDuel.Action.CAST] else Vector2.LEFT
	_kick(anticipation, 0.17)
	if _duel.phase != ProfessorDuel.Phase.QUESTION:
		_play_exchange()
		return
	_question_action = action
	_answer.clear()
	if action == ProfessorDuel.Action.COUNTER:
		_shot = Shot.WINDUP
		_shot_age = 0.0
		_professor.manual_force_impact = true
		if _held == &"cast":
			_professor.resume()
		else:
			_professor.play(&"cast")
	else:
		_beat = Beat.CHARGE
		_beat_age = 0.0
		_beat_weak = _duel.player_calc <= 0
		_begin_deadline()
	_update()
	_focus_answer()


func _focus_answer() -> void:
	if _deadline_ms >= 0 and not OS.has_feature("mobile"):
		_answer.grab_focus()


func _keypad(mark: String) -> void:
	if _deadline_ms < 0:
		return
	if mark == "⌫":
		_answer.text = _answer.text.left(_answer.text.length() - 1) if not _answer.text.is_empty() else ""
	elif mark == "−":
		if _answer.text.begins_with("-") or _answer.text.begins_with("−"):
			_answer.text = _answer.text.substr(1)
		else:
			_answer.text = "-" + _answer.text
	elif _answer.text.length() < _answer.max_length:
		_answer.text += mark
	_answer.caret_column = _answer.text.length()
	_answer.remove_theme_color_override("font_color")


func _begin_deadline() -> void:
	_deadline_ms = Time.get_ticks_msec() + _duel.question_duration_ms
	_answer.remove_theme_color_override("font_color")
	_update_clock(_duel.question_duration_ms)


func _update_clock(remaining_ms: int) -> void:
	var ratio := clampf(float(remaining_ms) / maxf(1.0, _duel.question_duration_ms), 0.0, 1.0)
	var tone := MAGIC_COLOR.lerp(URGENT, smoothstep(0.0, 0.83, 1.0 - ratio))
	_clock_bar.value = ratio
	_clock_fill.bg_color = tone
	_clock_readout.text = "%.1f с" % (ceilf(float(maxi(0, remaining_ms)) / 100.0) / 10.0)
	_clock_readout.add_theme_color_override("font_color", tone)


func _send_answer(value: String) -> void:
	if _duel == null or _playing or _duel.phase != ProfessorDuel.Phase.QUESTION or _deadline_ms < 0:
		return
	if Time.get_ticks_msec() >= _deadline_ms:
		if _duel.expire_question():
			_finish_question()
		return
	if not _duel.answer(value):
		_answer.add_theme_color_override("font_color", URGENT)
		return
	_finish_question()


func _finish_question() -> void:
	_deadline_ms = -1
	_answer.release_focus()
	if _shot != Shot.SLOW:
		_play_exchange()
		return
	_shot_result = false
	for event: Dictionary in _duel.last_exchange:
		if event.get("actor", "") == "professor":
			_shot_result = bool(event.get("countered", false))
			_hero_response(event)
			break
	_playing = true
	_shot_age = 0.0
	_shot_start = _shot_progress
	_shot_end = maxf(0.78, _shot_start + 0.09) if _shot_result else 1.0
	_shot = Shot.FINISH
	_update()


func _force_released(state: StringName) -> void:
	_accent(_muzzle(), Vector2.LEFT, &"cast", 0.53 if state == &"weak_cast" else 0.75)
	_kick(Vector2.LEFT, 0.27)
	if _shot == Shot.WINDUP:
		_shot = Shot.SLOW
		_shot_age = 0.0
		_shot_progress = 0.08
		_render_shot(0.0)
		_begin_deadline()
		_update()
		_focus_answer()
	elif _playing:
		_normal_flight = 0.0
		_normal_strength = 0.58 if state == &"weak_cast" else 1.0
		_projectile.appear(_muzzle(), _muzzle(), _normal_strength)


func _muzzle() -> Vector2:
	return _professor.position + _professor.pose_origin() + Vector2(-175.0, -297.0) * _professor.pose_unit()


func _process(delta: float) -> void:
	if _duel == null or not is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if _deadline_ms >= 0:
		var remaining := _deadline_ms - now
		_update_clock(remaining)
		if remaining <= 0 and _duel.expire_question():
			_finish_question()
	if _normal_flight >= 0.0:
		_normal_flight += delta
		var point := _muzzle().lerp(_hero_contact(), clampf(_normal_flight / ProfessorAnimator.FORCE_FLIGHT, 0.0, 1.0))
		_projectile.appear(_muzzle(), point, _normal_strength)
	_shot_age += delta
	match _shot:
		Shot.SLOW:
			var real_fraction := clampf(1.0 - float(_deadline_ms - now) / maxf(1.0, _duel.question_duration_ms), 0.0, 1.0)
			_shot_progress = lerpf(0.08, 0.31, smoothstep(0.0, 1.0, _shot_age / SLOW_IN)) + 0.43 * real_fraction
			_render_shot(smoothstep(0.0, 1.0, _shot_age / SLOW_IN))
		Shot.FINISH:
			var duration := FAST_FLIGHT if _shot_result else 0.14
			var speed := clampf(_shot_age / duration, 0.0, 1.0)
			_shot_progress = lerpf(_shot_start, _shot_end, speed * speed)
			_render_shot(1.0)
			if speed >= 1.0:
				_arrival = true
				_professor.manual_impact()
				_arrival = false
				_projectile.burst(_muzzle().lerp(_hero_contact(), _shot_progress), _shot_result, SHATTER_HOLD if _shot_result else 0.0)
				_shot_age = 0.0
				_shot = Shot.RECOVER
				_status.text = "ФОРМУЛА РАЗБИТА" if _shot_result else "СНАРЯД ПОПАЛ"
				_status.add_theme_color_override("font_color", BLUE if _shot_result else URGENT)
		Shot.RECOVER:
			var hold := SHATTER_HOLD if _shot_result else 0.0
			# Keep the point of interception close until the first shards are readable.
			var pull_back := maxf(0.0, _shot_age - hold)
			var decay := 1.0 - smoothstep(0.0, 1.0, pull_back / ZOOM_OUT)
			_render_shot(decay, false)
			if pull_back >= ZOOM_OUT:
				_reset_shot(false)
				_playing = false
				_held = &""
				_update()
				_telegraph()
	_update_beat(delta)
	_apply_camera(delta)


func _update_beat(delta: float) -> void:
	if _beat == Beat.NONE:
		return
	_beat_age += delta
	var hero := _hero_contact()
	var target := _professor_contact()
	var tension := 0.0
	var focus := hero
	var professor_opacity := 1.0
	match _beat:
		Beat.CHARGE:
			tension = smoothstep(0.0, 0.27, _beat_age) * 0.77
			professor_opacity = 1.0 - smoothstep(0.05, 0.65, tension)
			_projectile.gather(hero, 0.35 + smoothstep(0.0, 0.84, _beat_age) * 0.65)
		Beat.TRAVEL:
			var bolt := hero.lerp(target, _beat_progress)
			focus = hero.lerp(target, smoothstep(0.0, 0.91, _beat_progress))
			tension = lerpf(0.77, 0.50, smoothstep(0.0, 1.0, _beat_progress))
			professor_opacity = smoothstep(0.04, 0.44, _beat_progress)
			_projectile.appear(hero, bolt, 0.71 if _beat_weak else 1.0)
		Beat.HIT:
			focus = target
			tension = lerpf(0.50, _beat_hit_strength, smoothstep(0.0, 0.10, _beat_age))
			tension *= 1.0 - smoothstep(0.14, 0.43, _beat_age)
			if _beat_age >= 0.43:
				_beat = Beat.NONE
		Beat.FIZZLE:
			tension = 0.70 * (1.0 - smoothstep(0.0, 0.30, _beat_age))
			professor_opacity = smoothstep(0.03, 0.30, _beat_age)
			if _beat_age >= 0.30:
				_beat = Beat.NONE
		Beat.EVADE:
			var progress := clampf(_beat_age / EVADE_BEAT, 0.0, 1.0)
			var origin := _muzzle()
			var end := hero + Vector2(-72.0, -6.0)
			var bolt := _evade_from.lerp(end, 1.0 - (1.0 - progress) * (1.0 - progress))
			focus = hero.lerp(bolt, 0.26)
			tension = 0.39 * sin(PI * progress)
			if progress >= 1.0:
				_projectile.clear()
				_beat = Beat.NONE
			else:
				_projectile.appear(origin, bolt)
	if _shot == Shot.NONE:
		_focus_strength = tension
		_focus_point = focus
		_professor.modulate.a = professor_opacity
		var veil := _zoom_veil.material as ShaderMaterial
		veil.set_shader_parameter("tension", tension * 0.72)


func _render_shot(tension: float, show_projectile := true) -> void:
	var hero_point := _hero_contact()
	var bolt := _muzzle().lerp(hero_point, _shot_progress)
	if show_projectile:
		_projectile.appear(_muzzle(), bolt)
	_focus_strength = tension
	_focus_point = hero_point.lerp(bolt, 0.43)
	_professor.modulate.a = 1.0 - smoothstep(0.16, 0.82, tension)
	(_zoom_veil.material as ShaderMaterial).set_shader_parameter("tension", tension)


func _accent(point: Vector2, incoming: Vector2, kind: StringName, strength: float = 1.0) -> void:
	_accents.strike(point, incoming, kind, strength)


func _kick(direction: Vector2, strength: float, damage_vision: float = 0.0) -> void:
	var residual := _kick_power * exp(-13.0 * _angle_age)
	_kick_power = clampf(maxf(strength, residual * 0.85), 0.0, 1.0)
	_kick_direction = direction.normalized()
	_angle_age = 0.0
	if damage_vision > 0.0:
		_vision_power = maxf(damage_vision, _vision_power * exp(-8.0 * _vision_age) * 0.5)
		_vision_direction = _kick_direction
		_vision_age = 0.0


func _apply_camera(delta: float) -> void:
	_angle_age += delta
	_vision_age += delta
	var kick := _kick_power * exp(-14.0 * _angle_age) if _angle_age < 0.55 else 0.0
	var recoil := 25.0 * kick * (0.28 + cos(_angle_age * 53.0) * 0.72)
	var drift := _kick_direction * recoil + _kick_direction.orthogonal() * sin(_angle_age * 66.0) * kick * 8.0
	var follow := Vector2(0.47, 0.48)
	var focus := _stage.size * follow if _focus_strength <= 0.001 else _focus_point
	# A short punch zoom also gives the moving scene a little crop buffer.
	var zoom := 1.0 + _focus_strength * (0.50 if _stage.size.x < 450.0 else 0.62) + kick * 0.10
	var aim := _stage.size * follow - focus * zoom
	var target := aim.clamp(_stage.size * (1.0 - zoom), Vector2.ZERO)
	_scene.scale = Vector2.ONE * zoom
	_scene.position = target + drift
	var sight := _vision_power * exp(-5.3 * _vision_age) * smoothstep(0.0, 0.034, _vision_age)
	_vision.visible = sight > 0.009
	if _vision.visible:
		var material := _vision.material as ShaderMaterial
		material.set_shader_parameter("trauma", sight)
		material.set_shader_parameter("direction", _vision_direction)


func _reset_impact() -> void:
	_kick_power = 0.0
	_angle_age = 10.0
	_vision_power = 0.0
	_vision_age = 10.0
	_vision.hide()
	_beat = Beat.NONE
	_beat_age = 0.0
	_beat_progress = 0.0
	_accents.clear()
	_apply_camera(0.0)


func _reset_shot(clear_projectile := true) -> void:
	_deadline_ms = -1
	_normal_flight = -1.0
	_shot = Shot.NONE
	_shot_age = 0.0
	_shot_progress = 0.0
	_professor.manual_force_impact = false
	_render_shot(0.0, false)
	if clear_projectile:
		_projectile.clear()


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
	_sync_resources(true)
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
			var motion := _player_motion(kind, event)
			await motion.finished
		elif kind == "rest":
			var by_player := actor == "player"
			_sync_resources(by_player)
			_accent(_hero_contact() if by_player else _professor_contact(), Vector2.UP, &"breath", 0.72)
			_kick(Vector2.UP, 0.19)
			_float_feedback("Передышка", PLAYER_X if by_player else PROFESSOR_X, STAMINA_COLOR)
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
	var outcome := "Разложено" if event.get("countered", false) else ("Блок" if event.get("blocked", false) else ("Уворот" if damage == 0 else ""))
	# Resolve feedback at book contact or when the force reaches the hero.
	_stage.set_meta(&"hero_reaction", {"outcome": outcome, "damage": damage, "force": kind != "book"})


func _professor_impact(state: StringName) -> void:
	if not _playing or not _stage.has_meta(&"hero_reaction"):
		return
	var response: Dictionary = _stage.get_meta(&"hero_reaction")
	_stage.remove_meta(&"hero_reaction")
	var damage: int = response["damage"]
	var shift := -19.0 if response["force"] else -12.0
	var outcome: String = response["outcome"]
	var target := _hero_contact()
	var rare_evade := state == &"cast" and outcome == "Уворот"
	if state != &"book" and not _arrival:
		_normal_flight = -1.0
		if rare_evade:
			_beat = Beat.EVADE
			_beat_age = 0.0
			_evade_from = target + Vector2(6.0, 0.0)
		elif outcome == "Уворот":
			_projectile.clear()
		else:
			_projectile.burst(target, false)
	match outcome:
		"Разложено":
			_accent(_muzzle().lerp(target, _shot_progress), Vector2.LEFT, &"counter")
			_kick(Vector2.RIGHT, 0.71)
		"Блок":
			_accent(target, Vector2.LEFT, &"block")
			_combat_fx.fire(&"shield", _stage_uv(target), _stage_uv(target))
			_kick(Vector2.LEFT, 0.55, 0.27 if damage > 0 else 0.0)
		"Уворот":
			_accent(target + Vector2(-4.0, 14.0), Vector2.LEFT, &"dodge")
			_kick(Vector2.DOWN, 0.31)
		_:
			var magic: bool = response["force"]
			_accent(target, Vector2.LEFT, &"force" if magic else &"book")
			_kick(Vector2(-1, 0.24), 1.0 if magic else 0.82, 1.0 if magic else 0.78)

	if rare_evade:
		outcome = "Уворот · 2,5%"
	var detail := "−%d" % damage if damage > 0 else ""
	var caption := " · ".join(PackedStringArray([outcome, detail])) if not outcome.is_empty() and not detail.is_empty() else outcome + detail
	_float_feedback(caption, PLAYER_X, GOLD if outcome == "Блок" else (Color("#f3af8c") if damage > 0 else BLUE))
	_set_meter(_left["hp"], _duel.player_hp, _duel.player_hp_max)
	_sync_resources(false)
	if damage > 0 or outcome == "Уворот" or rare_evade:
		var motion := create_tween().set_trans(Tween.TRANS_QUAD)
		var dodge_offset := Vector2(-14.0, 47.0) if rare_evade else Vector2(shift, 0.0)
		motion.tween_property(_hero, "position", _hero_home + dodge_offset, 0.075).set_ease(Tween.EASE_OUT)
		if rare_evade:
			motion.tween_interval(0.15)
		motion.tween_property(_hero, "position", _hero_home, 0.18).set_ease(Tween.EASE_IN_OUT)


func _player_motion(kind: String, event: Dictionary) -> Tween:
	var damage: int = event.get("damage", 0)
	var melee := kind == "strike"
	var correct: bool = event.get("correct", true)
	var launch := _hero_contact()
	var target := _professor_contact()
	var motion := create_tween().set_trans(Tween.TRANS_QUAD)
	var lunge := maxf(0.0, target.x - launch.x - 12.0) if melee else 0.0
	var old_modulate := _hero.modulate
	if melee:
		motion.tween_property(_hero, "position:x", _hero_home.x + lunge, 0.18).set_ease(Tween.EASE_IN)
	else:
		_hero.modulate = Color("#aee7ff")
		motion.tween_callback(func() -> void:
			_beat = Beat.TRAVEL if correct else Beat.FIZZLE
			_status.text = "СНАРЯД В ПОЛЁТЕ" if correct else "ЗАРЯД РАССЕЯЛСЯ"
			_beat_age = 0.0
			_beat_progress = 0.0
			_accent(launch, Vector2.RIGHT, &"cast" if correct else &"fizzle", 0.83)
			_kick(Vector2.RIGHT if correct else Vector2.UP, 0.31)
			if not correct:
				_projectile.clear()
		)
		if correct:
			motion.tween_method(func(t: float) -> void: _beat_progress = t, 0.0, 1.0, BOLT_TRAVEL).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		else:
			motion.tween_interval(0.30)

	motion.tween_callback(func() -> void:
		if melee:
			var contact := _stage_uv(target)
			_combat_fx.fire(&"slash", contact - Vector2(0.035, 0.02), contact + Vector2(0.01, 0.0))
		if correct:
			var flavor := (&"blade" if melee else &"force") if damage > 0 else &"miss"
			_accent(target, Vector2.RIGHT, flavor, 0.85 if damage > 0 else 0.65)
			_kick(Vector2.RIGHT, (0.68 if melee else 0.83) if damage > 0 else 0.28)
		if not melee and correct:
			if damage > 0:
				_projectile.burst(target, false)
			else:
				_projectile.clear()
			_beat = Beat.HIT
			_beat_hit_strength = 0.82 if damage >= 9 else 0.26
			_beat_age = 0.0
			_status.text = "ПОПАДАНИЕ" if damage > 0 else "МИМО"
		if damage > 0:
			_set_meter(_right["hp"], _duel.professor_hp, _duel.professor_hp_max)
			_professor.play(&"hurt")
			_held = &""
		var caption := "−%d" % damage if damage > 0 else ("Рассеялось" if not correct else "Мимо")
		_float_feedback(caption, PROFESSOR_X if correct else PLAYER_X, GOLD if melee else BLUE)
	)
	motion.tween_property(_hero, "position:x", _hero_home.x, 0.46 if not melee and correct else 0.20).set_ease(Tween.EASE_OUT)
	motion.tween_callback(func() -> void: _hero.modulate = old_modulate)
	return motion


func _float_feedback(caption: String, anchor: float, color: Color) -> void:
	if caption.is_empty():
		return
	var marker := DungeonStyle.label(caption, roundi(22.0 * _chrome_scale), color, true)
	marker.add_theme_color_override("font_outline_color", Color("#151219"))
	marker.add_theme_constant_override("outline_size", 6)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.mouse_filter = MOUSE_FILTER_IGNORE
	_feedback.add_child(marker)
	marker.size = marker.get_combined_minimum_size()
	var start_x := clampf(_stage.size.x * anchor - marker.size.x * 0.5, 6.0, _stage.size.x - marker.size.x - 6.0)
	var head_y := _hero_home.y + _hero.size.y * 0.05 if anchor == PLAYER_X else _professor.position.y + _professor.pose_origin().y - 385.0 * _professor.pose_unit()
	var start_y := maxf(40.0, head_y - marker.size.y - 8.0)
	# If two events concern the same fighter, stagger them without cancelling either tween.
	for older: Control in _feedback.get_children():
		if older != marker and absf(older.position.x - start_x) < 70.0:
			start_y = maxf(start_y, older.position.y + marker.size.y + 3.0)
	marker.position = Vector2(start_x, start_y)
	var rise := minf(start_y - 4.0, clampf(_stage.size.y * 0.14, 33.0, 76.0))
	var fade := marker.create_tween().set_parallel(true)
	fade.tween_property(marker, "position:y", start_y - rise, FEEDBACK_LIFETIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade.tween_property(marker, "modulate:a", 0.0, FEEDBACK_LIFETIME - 0.45).set_delay(0.45)
	fade.chain().tween_callback(marker.queue_free)


func _clear_feedback() -> void:
	for marker in _feedback.get_children():
		_feedback.remove_child(marker)
		marker.queue_free()


func _leave() -> void:
	if _playing:
		return
	_session += 1
	_duel = null
	_held = &""
	_clear_feedback()
	_reset_shot()
	_reset_impact()
	_professor.play(&"idle")
	hide()
	closed.emit()
