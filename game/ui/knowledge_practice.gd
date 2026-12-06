class_name KnowledgePractice
extends Control

signal closed
signal saved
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
var _clock_line: HBoxContainer
var _clock_text: Label
var _clock: ProgressBar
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
	var background := ColorRect.new()
	background.color = Color("#111015")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_scroll = ScrollContainer.new()
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 10)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	resized.connect(_fit)
	_fit()
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["top", "bottom", "left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 18)
	_scroll.add_child(margins)
	_body = DungeonStyle.column(10)
	margins.add_child(_body)
	_masthead = DungeonStyle.label("ПУТЬ ЗНАНИЯ  /  ИСЧИСЛЕНИЕ", 12, Color("#91b9ed"))
	_body.add_child(_masthead)
	_title = DungeonStyle.label("ИСЧИСЛЕНИЕ", 27, DungeonStyle.GOLD, true)
	_body.add_child(_title)
	_mode = DungeonStyle.label("", 15, DungeonStyle.PAPER)
	_mode.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_mode)
	var settings := HBoxContainer.new()
	settings.add_child(DungeonStyle.label("Сложность", 15))
	_difficulty = OptionButton.new()
	_difficulty.size_flags_horizontal = SIZE_EXPAND_FILL
	for label in ["Мягкая", "Основная", "Средняя", "Высокая", "Экспертная"]:
		_difficulty.add_item(label)
	settings.add_child(_difficulty)
	_body.add_child(settings)
	_difficulty.item_selected.connect(func(index: int) -> void:
		if _player != null:
			_player.knowledge.difficulty = index + 1
			saved.emit())
	_track = DungeonStyle.label("", 15, DungeonStyle.GOLD)
	_body.add_child(_track)
	_energy = HealthMeter.make(Color("#79b7f4"), 7, true)
	_body.add_child(_energy)
	_focus = DungeonStyle.label("", 13, DungeonStyle.MUTED)
	_focus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_focus)
	var slate := PanelContainer.new()
	var slate_edge := DungeonStyle.box(Color("#241f2b"), Color("#946b43"), 13)
	slate_edge.set_corner_radius_all(8)
	slate.add_theme_stylebox_override("panel", slate_edge)
	_body.add_child(slate)
	var exercise := DungeonStyle.column(8)
	slate.add_child(exercise)
	_clock_line = HBoxContainer.new()
	_clock_line.add_theme_constant_override("separation", 10)
	exercise.add_child(_clock_line)
	_clock = DungeonStyle.bar(DungeonStyle.GOLD, 7)
	_clock.size_flags_horizontal = SIZE_EXPAND_FILL
	_clock.size_flags_vertical = SIZE_SHRINK_CENTER
	_clock_line.add_child(_clock)
	_clock_text = DungeonStyle.label("", 14, DungeonStyle.GOLD, true)
	_clock_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_text.custom_minimum_size.x = 53
	_clock_line.add_child(_clock_text)
	_clock_line.hide()
	set_process(false)
	_prompt = DungeonStyle.label("", 30, DungeonStyle.PAPER, true)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	exercise.add_child(_prompt)
	_feedback = DungeonStyle.label("", 15, DungeonStyle.PAPER)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	exercise.add_child(_feedback)
	_answers = DungeonStyle.column(5)
	_body.add_child(_answers)
	_input = LineEdit.new()
	_input.max_length = 18
	_input.custom_minimum_size.y = 42
	_input.placeholder_text = "Ответ (число или дробь)"
	_input.virtual_keyboard_enabled = false
	_input.text_submitted.connect(func(value: String) -> void: submit(value))
	_answers.add_child(_input)
	var pad := GridContainer.new()
	pad.columns = 7
	_answers.add_child(pad)
	for mark in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "−", "/", ",", "⌫"]:
		var key := DungeonStyle.button(mark, 40, 16)
		key.size_flags_horizontal = SIZE_EXPAND_FILL
		key.focus_mode = Control.FOCUS_NONE
		key.pressed.connect(_key.bind(mark))
		pad.add_child(key)
	_action = DungeonStyle.button("Начать", 46, 16)
	_action.pressed.connect(_advance)
	_body.add_child(_action)
	var leave := DungeonStyle.button("Вернуться", 44, 16)
	leave.pressed.connect(close)
	_body.add_child(leave)
	hide()

func _fit() -> void:
	var inset := maxf(10.0, (size.x - 590.0) * 0.5)
	_scroll.offset_left = inset
	_scroll.offset_right = -inset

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
	_show_question()

func _show_question() -> void:
	_revealed = false
	_prompt.text = _questions[_index].prompt
	_feedback.text = "%d из %d · верных: %d" % [_index + 1, _session_size(), _correct]
	_input.clear()
	_answers.show()
	_action.text = "Ответить"

	if not _studying:
		_question_ms = Knowledge.meditation_seconds(_player.knowledge.difficulty) * 1000
		_deadline_ms = Time.get_ticks_msec() + _question_ms
		_clock.max_value = _question_ms
		_clock_line.show()
		_draw_clock(_question_ms)
		set_process(true)

func _process(_delta: float) -> void:
	var remaining := maxi(0, _deadline_ms - Time.get_ticks_msec())
	if remaining == 0:
		_resolve(false, true)
	else:
		_draw_clock(remaining)

func _draw_clock(ms: int) -> void:
	_clock.value = ms
	_clock_text.text = "%d с" % ceili(ms / 1000.0)
	_clock_text.add_theme_color_override("font_color", DungeonStyle.RED if ms < 5000 else DungeonStyle.GOLD)

func _stop_clock() -> void:
	_deadline_ms = 0
	set_process(false)
	_clock_line.hide()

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
