class_name FieldEncounterPanel
extends PanelContainer

signal accepted
signal flee_requested
signal submitted(value: String)

const BRICK := Color("#d28171")
const PAPER := Color("#e6d3ac")
var _heading: Label
var _detail: Label
var _choice: HBoxContainer
var _accept: Button
var _flee: Button
var _challenge: VBoxContainer
var _equation: Label
var _bar: ProgressBar
var _clock: Label
var _entry: LineEdit
var _submit: Button
var _trial: MathEngine.Trial
var _ready_to_accept := false


func _ready() -> void:
	add_theme_stylebox_override("panel", DungeonStyle.box(Color("#1b1719f7"), Color("#846249"), 12))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var contents := DungeonStyle.column(7)
	add_child(contents)
	_heading = DungeonStyle.label("СТЫЧКА", 19, PAPER, true)
	contents.add_child(_heading)
	_detail = DungeonStyle.label("", 13, Color("#c1ab90"))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contents.add_child(_detail)
	_choice = HBoxContainer.new()
	_choice.add_theme_constant_override("separation", 6)
	contents.add_child(_choice)
	_accept = DungeonStyle.button("Принять бой", 46, 15)
	_accept.size_flags_horizontal = SIZE_EXPAND_FILL
	_choice.add_child(_accept)
	_accept.pressed.connect(func() -> void:
		if _ready_to_accept:
			_ready_to_accept = false
			accepted.emit())
	_flee = DungeonStyle.button("Сбежать", 46, 15)
	_flee.size_flags_horizontal = SIZE_EXPAND_FILL
	_choice.add_child(_flee)
	_flee.pressed.connect(func() -> void:
		if _ready_to_accept:
			flee_requested.emit())

	_challenge = DungeonStyle.column(5)
	contents.add_child(_challenge)
	_equation = DungeonStyle.label("", 24, PAPER, true)
	_equation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_challenge.add_child(_equation)
	var timing := HBoxContainer.new()
	_challenge.add_child(timing)
	_bar = DungeonStyle.bar(BRICK, 6)
	_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	timing.add_child(_bar)
	_clock = DungeonStyle.label("", 13, BRICK)
	timing.add_child(_clock)

	var input_row := HBoxContainer.new()
	_challenge.add_child(input_row)
	_entry = LineEdit.new()
	_entry.placeholder_text = "Ответ"
	_entry.max_length = 9
	_entry.virtual_keyboard_enabled = false
	_entry.size_flags_horizontal = SIZE_EXPAND_FILL
	input_row.add_child(_entry)
	_submit = DungeonStyle.button("Ответить", 36, 14)
	input_row.add_child(_submit)
	_submit.pressed.connect(_answer)
	_entry.text_submitted.connect(func(_value: String) -> void: _answer())
	var keys := GridContainer.new()
	keys.columns = 6
	_challenge.add_child(keys)
	for label: String in ["1", "2", "3", "4", "5", "⌫", "6", "7", "8", "9", "0"]:
		var key := DungeonStyle.button(label, 36, 15)
		key.size_flags_horizontal = SIZE_EXPAND_FILL
		keys.add_child(key)
		key.pressed.connect(_key.bind(label))
	hide()
	set_process(false)


func present(encounter: FieldEncounter) -> void:
	_trial = null
	_ready_to_accept = false
	_heading.text = "ВЫ НАПАЛИ" if encounter.player_initiated else "НА ВАС НАПАЛИ"
	_detail.text = "%d в бою · выносливость %d/%d" % [encounter.roster.size(), encounter.stamina_left(),
		encounter._world.player.field_stamina_max()]
	_choice.visible = not encounter.player_initiated
	_challenge.hide()
	_accept.disabled = true
	_flee.disabled = true
	show()


func enable_choices(encounter: FieldEncounter) -> void:
	_ready_to_accept = true
	_accept.disabled = false
	_flee.disabled = not encounter.can_flee()
	var remaining := encounter.stamina_left()
	if remaining == 0:
		_detail.text += " · нет сил для побега"
	elif _flee.disabled:
		_detail.text += " · отступать некуда"
	else:
		_detail.text += " · побег: −%d выносливости" % mini(FieldEncounter.FLEE_COST, remaining)


func present_trial(encounter: FieldEncounter) -> void:
	_trial = encounter.trial
	_heading.text = "ВЫРВАТЬСЯ ИЗ БОЯ"
	_detail.text = "Попытка уже потратила силы. Осталось %d/%d." % [encounter.stamina_left(),
		encounter._world.player.field_stamina_max()]
	_choice.hide()
	_equation.text = _trial.problem.expression() + " = ?"
	_entry.clear()
	_bar.max_value = _trial.duration_ms
	_bar.value = _bar.max_value
	_challenge.show()
	_process(0.0)
	set_process(true)
	if not OS.has_feature("mobile"):
		_entry.grab_focus()


func dismiss() -> void:
	_trial = null
	_ready_to_accept = false
	set_process(false)
	_entry.release_focus()
	hide()


func _key(mark: String) -> void:
	if _trial == null:
		return
	if mark == "⌫":
		_entry.text = _entry.text.left(maxi(0, _entry.text.length() - 1))
	elif _entry.text.length() < _entry.max_length:
		_entry.text += mark


func _answer() -> void:
	if _trial != null and _entry.text.strip_edges().is_valid_int():
		_send(_entry.text)


func _process(_delta: float) -> void:
	if _trial == null:
		return
	var time := _trial.remaining(Time.get_ticks_msec())
	_bar.value = time
	_clock.text = "%.1f с" % (time / 1000.0)
	if time == 0:
		_send("")


func _send(value: String) -> void:
	_trial = null
	set_process(false)
	submitted.emit(value)
