class_name BattleView
extends Control

const Engraving = preload("res://game/ui/engraved_arena_style.gd")

signal action_chosen(action: CombatSystem.Action)
signal submitted(answer: String)
signal combat_inventory_requested

const PORTRAIT: Texture2D = preload("res://assets/portrait.png")
const ELITE_PORTRAIT: Texture2D = preload("res://assets/portrait_elite.png")
const ACTIONS: Array[CombatSystem.Action] = [
	CombatSystem.Action.ATTACK, CombatSystem.Action.POWER, CombatSystem.Action.GUARD
]

var _combat: CombatSystem
var _input_text: String = ""
var _backdrop: TextureRect
var _header: VBoxContainer
var _portrait: TextureRect
var _panel: PanelContainer
var _actions: HBoxContainer
var _prompt: Label
var _hint: Label
var _clock: Label
var _timer: ProgressBar
var _enemy_name: Label
var _player_hp: Label
var _enemy_hp: Label
var _player_bar: HealthMeter
var _enemy_bar: ProgressBar
var _keypad: GridContainer
var _confirm: Button
var _combat_backpack: Button


func _ready() -> void:
	hide()
	set_process(false)
	_backdrop = DungeonStyle.image_rect(DungeonStyle.BACKDROP, true)
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := DungeonStyle.shade(Color(0.025, 0.029, 0.038, 0.48))
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var content := DungeonStyle.column(8)
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 18
	content.offset_right = -18
	content.offset_top = 16
	content.offset_bottom = -16
	content.mouse_filter = MOUSE_FILTER_IGNORE

	_header = DungeonStyle.column(6)
	content.add_child(_header)
	var title := HBoxContainer.new()
	_header.add_child(title)
	_enemy_name = Engraving.label("", 28)
	_enemy_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_enemy_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_child(_enemy_name)
	_combat_backpack = DungeonStyle.button("", 46, 15)
	Engraving.hud_button(_combat_backpack, false, false, 15)
	_combat_backpack.name = "CombatBackpack"
	_combat_backpack.custom_minimum_size.x = 48
	_combat_backpack.icon = preload("res://assets/ui/inventory/backpack.png")
	_combat_backpack.expand_icon = true
	_combat_backpack.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_backpack.add_theme_constant_override("icon_max_width", 26)
	_combat_backpack.tooltip_text = "Боевой рюкзак (I)"
	_combat_backpack.focus_mode = Control.FOCUS_NONE
	_combat_backpack.pressed.connect(func() -> void: combat_inventory_requested.emit())
	title.add_child(_combat_backpack)
	var fighters := HBoxContainer.new()
	fighters.add_theme_constant_override("separation", 12)
	_header.add_child(fighters)
	var player_column := DungeonStyle.column(4)
	player_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fighters.add_child(player_column)
	_player_hp = DungeonStyle.label("", 14)
	player_column.add_child(_player_hp)
	_player_bar = HealthMeter.make(DungeonStyle.STEEL, 8)
	player_column.add_child(_player_bar)
	var enemy_column := DungeonStyle.column(4)
	enemy_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fighters.add_child(enemy_column)
	_enemy_hp = DungeonStyle.label("", 14)
	_enemy_hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemy_column.add_child(_enemy_hp)
	_enemy_bar = DungeonStyle.bar(DungeonStyle.RED, 6)
	enemy_column.add_child(_enemy_bar)

	var tableau := Control.new()
	tableau.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tableau.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(tableau)
	_portrait = DungeonStyle.image_rect(PORTRAIT, false)
	tableau.add_child(_portrait)
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Engraving.skin("panel", 10))
	content.add_child(_panel)
	var controls := DungeonStyle.column(8)
	_panel.add_child(controls)
	var hint_row := HBoxContainer.new()
	controls.add_child(hint_row)
	_hint = Engraving.label("", 14, Engraving.GOLD)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_row.add_child(_hint)
	_clock = Engraving.label("", 14, Engraving.GOLD)
	hint_row.add_child(_clock)

	_prompt = Engraving.label("", 34)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.custom_minimum_size.y = 52
	controls.add_child(_prompt)
	_timer = DungeonStyle.bar(DungeonStyle.GOLD, 5)
	controls.add_child(_timer)

	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 5)
	controls.add_child(_actions)
	var captions: PackedStringArray = ["Атака", "Заклинание", "Защита"]
	var tooltips: PackedStringArray = ["Обычная атака", "Заклинание Исчисления — решить задачу", "Защитная стойка вместо атаки · до +5 выносливости"]
	for i in range(ACTIONS.size()):
		var option: Button = DungeonStyle.button(captions[i], 45, 15)
		Engraving.hud_button(option, false, false, 15)
		option.tooltip_text = tooltips[i]
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.pressed.connect(action_chosen.emit.bind(ACTIONS[i]))
		_actions.add_child(option)

	_keypad = GridContainer.new()
	_keypad.columns = 4
	_keypad.add_theme_constant_override("h_separation", 6)
	_keypad.add_theme_constant_override("v_separation", 6)
	controls.add_child(_keypad)
	for digit in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "−", "↵"]:
		var key: Button = DungeonStyle.button(digit, 48, 21)
		Engraving.hud_button(key, false, digit == "↵", 21)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_keypad.add_child(key)
		match digit:
			"⌫":
				key.tooltip_text = "Стереть цифру"
				key.pressed.connect(erase)
			"↵":
				_confirm = key
				key.tooltip_text = "Подтвердить ответ"
				key.pressed.connect(confirm)
			_:
				key.pressed.connect(append_digit.bind(digit))


func present(combat: CombatSystem, player: PlayerState, feedback: String) -> void:
	_combat = combat
	_input_text = ""
	_backdrop.visible = not combat.quick
	_header.visible = not combat.quick
	_portrait.visible = not combat.quick
	_actions.visible = not combat.quick
	_portrait.texture = ELITE_PORTRAIT if combat.enemy.elite else PORTRAIT
	_enemy_name.text = "%s · ур. %d" % [combat.enemy.profile.title, combat.enemy.level]
	_player_hp.text = "Вы  " + HealthMeter.amount_text(player.hp, player.max_hp, player.recoverable_hp()) + " · " + combat.mana_caption()
	_enemy_hp.text = "Враг  %d / %d" % [combat.enemy.hp, combat.enemy.max_hp]
	_player_bar.set_health(player.hp, player.max_hp, player.recoverable_hp())
	_enemy_bar.max_value = combat.enemy.max_hp
	_enemy_bar.value = combat.enemy.hp
	_hint.text = feedback
	if combat.quick:
		_hint.text = "Быстрый бой · %s" % combat.enemy.profile.title
	elif feedback.is_empty():
		_hint.text = "Выберите действие"
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	show()
	_refresh_trial()


func dismiss() -> void:
	_combat = null
	set_process(false)
	hide()


func _process(_delta: float) -> void:
	var remaining_ms: int = _combat.trial.remaining(Time.get_ticks_msec())
	_timer.value = remaining_ms
	_update_clock(remaining_ms)
	if remaining_ms == 0:
		set_process(false)
		submitted.emit("")


func _refresh_trial() -> void:
	var active: bool = _combat.trial != null
	_combat_backpack.visible = _combat.can_open_combat_inventory()
	_keypad.visible = active
	_timer.visible = active
	for child in _actions.get_children():
		(child as Button).disabled = active
	if _actions.get_child_count() >= 2:
		(_actions.get_child(1) as Button).disabled = active or not _combat.can_cast()
	for child in _keypad.get_children():
		(child as Button).disabled = not active
	_timer.max_value = _combat.trial.duration_ms if active else 1
	_timer.value = _timer.max_value if active else 0
	_clock.text = ""
	if active:
		var remaining_ms: int = _combat.trial.remaining(Time.get_ticks_msec())
		_timer.value = remaining_ms
		_update_clock(remaining_ms)
	set_process(active)
	_update_expression()


func _update_clock(remaining_ms: int) -> void:
	var caption: String = "%.1f с" % (ceilf(remaining_ms / 100.0) / 10.0)
	if _clock.text != caption:
		_clock.text = caption


func _update_expression() -> void:
	if _combat.trial == null:
		_prompt.text = "Ваш ход"
		_confirm.disabled = true
		return
	_prompt.text = "%s = %s" % [_combat.trial.problem.expression(), _input_text if not _input_text.is_empty() else "…"]
	var font: Font = _prompt.get_theme_font("font")
	var width: float = font.get_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	_prompt.add_theme_font_size_override("font_size", mini(34, floori(34.0 * 350.0 / maxf(1.0, width))))
	_confirm.disabled = _input_text.is_empty()


func append_digit(digit: String) -> void:
	if _combat != null and _combat.trial != null and _input_text.length() < 6:
		if digit == "−":
			_input_text = _input_text.substr(1) if _input_text.begins_with("-") else "-" + _input_text
		else:
			_input_text += digit
		_update_expression()


func erase() -> void:
	if _combat != null and _combat.trial != null:
		_input_text = _input_text.left(-1)
		_update_expression()


func confirm() -> void:
	if _combat != null and _combat.trial != null and not _input_text.is_empty():
		submitted.emit(_input_text)
