class_name KnowledgePractice
extends Control

signal closed
signal saved

const Engraving = preload("res://game/ui/engraved_arena_style.gd")

class PracticeDial extends Control:
	var fraction := 0.0
	var caption := ""
	var tone := EngravedArenaStyle.CYAN

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.42
		draw_arc(center, radius, 0, TAU, 64, Color("#4b462b"), 5.0, true)
		if fraction > 0.001:
			draw_arc(center, radius, -PI * 0.5, TAU * fraction - PI * 0.5, 64, tone, 5.0, true)
		draw_arc(center, radius + 6.0, 0, TAU, 64, Color(EngravedArenaStyle.GOLD, 0.18), 1.0, true)
		var font := EngravedArenaStyle.SERIF
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		draw_string(font, center + Vector2(-width * 0.5, 7.0), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 21, tone)

var _player: PlayerState
var _studying := false
var _questions: Array[StudyProblem] = []
var _index := 0
var _correct := 0
var _revealed := false
var _body: VBoxContainer
var _masthead: Label
var _energy: HealthMeter
var _focus: Label
var _clock: PracticeDial
var _exercise_label: Label
var _settings: HBoxContainer
var _deadline_ms := 0
var _question_ms := 0
var _scroll: ScrollContainer
var _title: Label
var _mode: Label
var _track: Label
var _prompt: Label
var _feedback: Label
var _answers: VBoxContainer
var _input: LineEdit
var _action: Button
var _difficulty: OptionButton

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = DungeonStyle.make_theme()
	var background := DungeonStyle.shade(Engraving.INK)
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_scroll = ScrollContainer.new()
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	resized.connect(_fit)
	_fit()

	var margins := MarginContainer.new()
	margins.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["top", "bottom", "left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	_scroll.add_child(margins)
	_body = DungeonStyle.column(10)
	margins.add_child(_body)

	var heading := HBoxContainer.new()
	_body.add_child(heading)
	var titles := DungeonStyle.column(2)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(titles)
	_masthead = Engraving.label("ИСЧИСЛЕНИЕ  /  МАТЕМАТИКА", 11, Engraving.GOLD)
	titles.add_child(_masthead)
	_title = Engraving.label("", 29)
	titles.add_child(_title)
	var close_top := _button("×", 44, 24)
	close_top.custom_minimum_size.x = 46.0
	close_top.tooltip_text = "Вернуться на карту"
	close_top.pressed.connect(close)
	heading.add_child(close_top)

	var rule := ColorRect.new()
	rule.color = Color(Engraving.GOLD, 0.48)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	_body.add_child(rule)

	var record := PanelContainer.new()
	record.add_theme_stylebox_override("panel", Engraving.skin("panel", 13))
	_body.add_child(record)
	var readouts := DungeonStyle.column(4)
	record.add_child(readouts)
	_focus = Engraving.label("", 13, Engraving.GOLD)
	_focus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readouts.add_child(_focus)
	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 14)
	readouts.add_child(amount_row)
	_track = DungeonStyle.label("", 13, Engraving.CYAN, true)
	_track.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_track.size_flags_horizontal = SIZE_EXPAND_FILL
	amount_row.add_child(_track)
	_energy = HealthMeter.make(Engraving.CYAN, 7, true)
	_energy.size_flags_horizontal = SIZE_EXPAND_FILL
	_energy.size_flags_vertical = SIZE_SHRINK_CENTER
	amount_row.add_child(_energy)

	_mode = DungeonStyle.label("", 15, Engraving.IVORY)
	_mode.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_mode)
	_settings = HBoxContainer.new()
	_settings.add_theme_constant_override("separation", 9)
	var settings_label := DungeonStyle.label("Сложность", 14, Engraving.MUTED)
	settings_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings.add_child(settings_label)
	_difficulty = OptionButton.new()
	_difficulty.custom_minimum_size.y = 44
	_difficulty.size_flags_horizontal = SIZE_EXPAND_FILL
	Engraving.hud_button(_difficulty, false, false, 15)
	for label in ["Мягкая", "Основная", "Средняя", "Высокая", "Экспертная"]:
		_difficulty.add_item(label)
	_settings.add_child(_difficulty)
	_body.add_child(_settings)
	_difficulty.item_selected.connect(func(index: int) -> void:
		if _player != null:
			_player.knowledge.difficulty = index + 1
			saved.emit())

	var slate := PanelContainer.new()
	slate.add_theme_stylebox_override("panel", Engraving.skin("panel", 14))
	_body.add_child(slate)
	var exercise := DungeonStyle.column(6)
	slate.add_child(exercise)
	_exercise_label = Engraving.label("ПРАКТИКА", 12, Engraving.GOLD)
	exercise.add_child(_exercise_label)
	_clock = PracticeDial.new()
	_clock.custom_minimum_size = Vector2(106, 106)
	_clock.mouse_filter = MOUSE_FILTER_IGNORE
	_clock.size_flags_horizontal = SIZE_SHRINK_CENTER
	exercise.add_child(_clock)
	_clock.hide()
	set_process(false)
	_prompt = Engraving.label("", 30)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	exercise.add_child(_prompt)
	_feedback = DungeonStyle.label("", 15, Engraving.IVORY)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	exercise.add_child(_feedback)
	_answers = DungeonStyle.column(5)
	_body.add_child(_answers)
	_input = LineEdit.new()
	_input.max_length = 18
	_input.custom_minimum_size.y = 44
	_input.add_theme_stylebox_override("normal", Engraving.skin("button", 10))
	_input.add_theme_stylebox_override("focus", Engraving.skin("chosen", 10))
	_input.placeholder_text = "Ответ (число или дробь)"
	_input.virtual_keyboard_enabled = false
	_input.text_submitted.connect(func(value: String) -> void: submit(value))
	_answers.add_child(_input)
	var pad := GridContainer.new()
	pad.columns = 4
	pad.add_theme_constant_override("h_separation", 5)
	pad.add_theme_constant_override("v_separation", 5)
	_answers.add_child(pad)
	for mark in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "−", "/", ",", "⌫"]:
		var key := _button("←" if mark == "⌫" else mark, 44, 16)
		key.size_flags_horizontal = SIZE_EXPAND_FILL
		key.focus_mode = Control.FOCUS_NONE
		key.pressed.connect(_key.bind(mark))
		pad.add_child(key)
	_action = _button("Начать", 49, 18, true)
	_action.pressed.connect(_advance)
	_body.add_child(_action)
	var leave := _button("Вернуться", 44, 15)
	leave.pressed.connect(close)
	_body.add_child(leave)
	_fit()
	hide()

static func _button(text: String, height: int, points: int, primary := false) -> Button:
	var value := DungeonStyle.button(text, height, points)
	Engraving.hud_button(value, false, primary, points)
	return value

func _fit() -> void:
	var inset := maxf(10.0, (size.x - 590.0) * 0.5)
	_scroll.offset_left = inset
	_scroll.offset_right = -inset
	if _body == null or _clock == null or _prompt == null:
		return
	var compact := size.y <= 760.0
	_body.add_theme_constant_override("separation", 8 if compact else 10)
	_clock.custom_minimum_size = Vector2.ONE * (78 if compact else 106)
	_prompt.add_theme_font_size_override("font_size", 25 if size.x < 390.0 else 30)

func present(player: PlayerState, studying: bool, seed_value: int) -> void:
	_player = player
	_studying = studying
	_questions.clear()
	_index = 0
	_correct = 0
	_revealed = false
	_stop_clock()
	set_meta("run_seed", seed_value)
	_scroll.scroll_vertical = 0
	_mode.text = ("Книги развивают мастерство и снимают блокировку запаса. Мана не пополняется." if studying else
		"Три примера на время за 1 концентрацию. Ошибка блокирует 1 ед. Исчисления.")
	_title.text = "Учебный стол" if studying else "Медитация"
	_difficulty.select(player.knowledge.difficulty - 1)
	_difficulty.disabled = false
	_settings.show()
	_mode.show()
	_exercise_label.text = "УЧЁБА" if studying else "ПРАКТИКА"
	_prompt.text = "Знание — сила" if studying else "Сосредоточьтесь"
	_feedback.text = ""
	_answers.hide()
	_action.show()
	_action.text = "Начать практику" if studying else "Начать медитацию"
	_update_track()
	_action.disabled = not studying and player.knowledge.concentration <= 0
	if _action.disabled:
		_prompt.text = "Нужно сосредоточиться"
		_feedback.text = "Ещё %d ходов на карте до следующей медитации." % player.knowledge.concentration_wait()
	show()

func _update_track() -> void:
	var book := _player.knowledge
	var amount := book.energy(Knowledge.MATH, _player.intellect)
	var cap := book.capacity(Knowledge.MATH, _player.intellect)
	var total := book.total_capacity(Knowledge.MATH, _player.intellect)
	_track.text = "Математика %d · Исчисление %s" % [book.rank(Knowledge.MATH), HealthMeter.amount_text(amount, total, cap)]
	_energy.set_health(amount, total, cap)
	_focus.text = "Концентрация %d/%d" % [book.concentration, Knowledge.CONCENTRATION_MAX]
	if book.concentration_wait() > 0:
		_focus.text += " · +1 через %d ходов" % book.concentration_wait()

func _session_size() -> int:
	return Knowledge.STUDY_LENGTH if _studying else Knowledge.MEDITATION_LENGTH

func _advance() -> void:
	if _player == null or _action.disabled or (not _questions.is_empty() and _index >= _questions.size()):
		return
	if _questions.is_empty():
		_build_session()
	elif not _revealed:
		submit(_input.text)
	else:
		_index += 1
		if _index >= _questions.size():
			_finish()
		else:
			_show_question()

func _build_session() -> void:
	var book := _player.knowledge
	if not _studying and not book.spend_concentration():
		return
	book.practice_serial += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([get_meta("run_seed"), book.practice_serial, _studying])
	var known := {}
	while _questions.size() < _session_size():
		var task := StudyProblem.generate(rng, book.difficulty + (2 if _studying else 0), true)
		if not known.has(task.prompt):
			known[task.prompt] = true
			_questions.append(task)
	_update_track()
	saved.emit()
	_difficulty.disabled = true
	_settings.hide()
	_mode.hide()
	_show_question()

func _show_question() -> void:
	_revealed = false
	_prompt.text = _questions[_index].prompt
	_exercise_label.text = "ЗАДАЧА %d ИЗ %d" % [_index + 1, _session_size()]
	_feedback.text = "Верных ответов: %d" % _correct
	_input.clear()
	_answers.show()
	_action.text = "Ответить"

	if not _studying:
		_question_ms = Knowledge.meditation_seconds(_player.knowledge.difficulty) * 1000
		_deadline_ms = Time.get_ticks_msec() + _question_ms
		_clock.show()
		_draw_clock(_question_ms)
		set_process(true)

func _process(_delta: float) -> void:
	var remaining := maxi(0, _deadline_ms - Time.get_ticks_msec())
	if remaining == 0:
		_resolve(false, true)
	else:
		_draw_clock(remaining)

func _draw_clock(ms: int) -> void:
	_clock.fraction = clampf(float(ms) / maxf(1.0, _question_ms), 0.0, 1.0)
	_clock.caption = "%d с" % ceili(ms / 1000.0)
	_clock.tone = Engraving.RED if ms < 5000 else Engraving.CYAN
	_clock.queue_redraw()

func _stop_clock() -> void:
	_deadline_ms = 0
	set_process(false)
	_clock.hide()

func submit(value: String) -> void:
	if _index >= _questions.size() or _revealed:
		return
	if _deadline_ms > 0 and Time.get_ticks_msec() >= _deadline_ms:
		_resolve(false, true)
	elif not value.strip_edges().is_empty():
		_resolve(_questions[_index].accepts(value), false)

func _resolve(accepted: bool, timed_out: bool) -> void:
	if _player == null or _revealed or _index >= _questions.size():
		return
	var task := _questions[_index]
	_revealed = true
	_stop_clock()
	var result := "Верно."
	if accepted:
		_correct += 1
	else:
		result = "%s Ответ: %s." % ["Время вышло." if timed_out else "Неверно.", task.answer()]
		if not _studying:
			var loss := _player.knowledge.lock_mana(Knowledge.MATH, _player.intellect)
			result += " Заблокировано Исчисления: +%d." % loss if loss > 0 else " Блокировка уже на пределе."
			_update_track()
			saved.emit()
	_feedback.text = "%s %s" % [result, task.explanation]
	_answers.hide()
	_action.text = "Итог" if _index + 1 == _questions.size() else "Следующая задача"

func _finish() -> void:
	var book := _player.knowledge
	var restored := 0
	var unlocked := 0
	if _studying:
		unlocked = book.unlock_study(Knowledge.MATH, _correct, _player.intellect)
		book.learn(Knowledge.MATH, _correct * 2, _player.intellect)
		if _correct >= 12 and not book.library_bonuses.has(Knowledge.MATH):
			var old := book.energy(Knowledge.MATH, _player.intellect)
			book.library_bonuses[Knowledge.MATH] = 2
			book.set_energy(Knowledge.MATH, old, _player.intellect)
	else:
		restored = book.recover(Knowledge.MATH, _correct, _player.intellect)
		book.learn(Knowledge.MATH, floori(_correct / 3.0), _player.intellect)
	_exercise_label.text = "ИТОГ"
	_prompt.text = "%d / %d" % [_correct, _session_size()]
	_feedback.text = ("Мастерство +%d. Разблокировано Исчисления: %d. Мана не пополнялась." % [_correct * 2, unlocked] if _studying else
		"Восстановлено Исчисления: +%d." % restored)
	_answers.hide()
	_action.hide()
	_update_track()
	saved.emit()

func _key(mark: String) -> void:
	if mark == "⌫":
		_input.text = _input.text.left(maxi(0, _input.text.length() - 1))
	elif _input.text.length() < _input.max_length:
		_input.text += mark
	_input.caret_column = _input.text.length()

func close() -> void:
	if visible:
		if _deadline_ms > 0 and Time.get_ticks_msec() >= _deadline_ms:
			_resolve(false, true)
		_stop_clock()
		hide()
		_player = null
		closed.emit()
