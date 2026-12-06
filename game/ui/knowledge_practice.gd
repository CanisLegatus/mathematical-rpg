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
var _energy: ProgressBar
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
	_energy = DungeonStyle.bar(Color("#79b7f4"), 7)
	_body.add_child(_energy)
	var slate := PanelContainer.new()
	var slate_edge := DungeonStyle.box(Color("#241f2b"), Color("#946b43"), 13)
	slate_edge.set_corner_radius_all(8)
	slate.add_theme_stylebox_override("panel", slate_edge)
	_body.add_child(slate)
	var exercise := DungeonStyle.column(8)
	slate.add_child(exercise)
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
	set_meta("run_seed", seed_value)
	_scroll.scroll_vertical = 0
	_mode.text = ("За верные решения вы получите больше мастерства, но не восстановите ману." if studying else
		"Три примера без таймера. Каждый верный ответ возвращает треть недостающего Исчисления.")
	_title.text = "Учебный стол" if studying else "Медитация"
	_difficulty.select(player.knowledge.difficulty - 1)
	_difficulty.disabled = false
	_prompt.text = "Знание — сила" if studying else "Сосредоточьтесь"
	_feedback.text = ""
	_answers.hide()
	_action.show()
	_action.text = "Начать практику" if studying else "Начать медитацию"
	_update_track()
	show()

func _update_track() -> void:
	var book := _player.knowledge
	_track.text = "Математика %d · Исчисление %d/%d" % [book.rank(Knowledge.MATH),
		book.energy(Knowledge.MATH, _player.intellect), book.capacity(Knowledge.MATH, _player.intellect)]
	_energy.max_value = book.capacity(Knowledge.MATH, _player.intellect)
	_energy.value = book.energy(Knowledge.MATH, _player.intellect)

func _session_size() -> int:
	return Knowledge.STUDY_LENGTH if _studying else Knowledge.MEDITATION_LENGTH

func _advance() -> void:
	if _player == null:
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
	book.practice_serial += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([get_meta("run_seed"), book.practice_serial, _studying])
	var known := {}
	while _questions.size() < _session_size():
		var task := StudyProblem.generate(rng, book.difficulty + (2 if _studying else 0), true)
		if not known.has(task.prompt):
			known[task.prompt] = true
			_questions.append(task)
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

func submit(value: String) -> void:
	if _index >= _questions.size() or _revealed or value.strip_edges().is_empty():
		return
	var task := _questions[_index]
	_revealed = true
	var accepted := task.accepts(value)
	if accepted:
		_correct += 1
	_feedback.text = "%s  %s" % ["Верно." if accepted else "Ответ: %s." % task.answer(), task.explanation]
	_answers.hide()
	_action.text = "Итог" if _index + 1 == _questions.size() else "Следующая задача"

func _finish() -> void:
	var book := _player.knowledge
	var restored := 0
	if _studying:
		book.learn(Knowledge.MATH, _correct * 2, _player.intellect)
		if _correct >= 12 and not book.library_bonuses.has(Knowledge.MATH):
			var old := book.energy(Knowledge.MATH, _player.intellect)
			book.library_bonuses[Knowledge.MATH] = 2
			book.set_energy(Knowledge.MATH, old, _player.intellect)
	else:
		restored = book.recover(Knowledge.MATH, _correct, _player.intellect)
		book.learn(Knowledge.MATH, floori(_correct / 3.0), _player.intellect)
	_prompt.text = "%d / %d" % [_correct, _session_size()]
	_feedback.text = ("Мастерство +%d. Запас не пополнялся." % (_correct * 2) if _studying else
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
		hide()
		_player = null
		closed.emit()
