extends Control

const BALANCE: GameBalance = preload("res://data/balance.tres")
const DUNGEON: DungeonSettings = preload("res://data/dungeon.tres")
const ARITHMETIC: MathSettings = preload("res://data/arithmetic.tres")
const SKELETON: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")
const DIRECTIONS_BY_KEY: Dictionary = {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
	KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
	KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
}

var _turns: TurnSystem
var _menu: VBoxContainer
var _game: VBoxContainer
var _battle: BattleView
var _dungeon_view: DungeonView
var _seed_input: LineEdit
var _menu_title: Label
var _menu_summary: Label
var _floor_label: Label
var _floor_seed: Label
var _health_label: Label
var _experience_label: Label
var _stats: Label
var _status: Label
var _health: ProgressBar
var _experience: ProgressBar
var _feedback: String = ""
var _preview_biome := -1
var _path: Array[Vector2i] = []
var _stepper := Timer.new()
var _preview_steps := 0
var _room_bar: HBoxContainer
var _room_label: Label
var _focus_room := 0
var _object_button: Button
var _object_view: ObjectInteraction


func _ready() -> void:
	theme = DungeonStyle.make_theme()
	var backdrop: TextureRect = DungeonStyle.image_rect(DungeonStyle.BACKDROP, true)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade: ColorRect = DungeonStyle.shade(Color(0.039, 0.052, 0.068, 0.53))
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_menu()
	_build_exploration()
	_battle = BattleView.new()
	add_child(_battle)
	_battle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_battle.action_chosen.connect(_choose)
	_battle.submitted.connect(_answer)
	_object_view = ObjectInteraction.new()
	add_child(_object_view)
	_object_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_object_view.closed.connect(_close_object)
	_stepper.wait_time = 0.142
	_stepper.timeout.connect(_step_route)
	add_child(_stepper)


func _build_menu() -> void:
	_menu = DungeonStyle.column(12)
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_menu.offset_left = 30
	_menu.offset_right = -30
	_menu.offset_top = 34
	_menu.offset_bottom = -36
	var brand: Label = DungeonStyle.label("MATHEMATICAL RPG   /   %s" % ProjectSettings.get_setting("application/config/version"), 14, DungeonStyle.GOLD)
	_menu.add_child(brand)
	_menu_title = DungeonStyle.label("Первое\nподземелье", 44, DungeonStyle.PAPER, true)
	_menu_title.add_theme_constant_override("line_spacing", -8)
	_menu.add_child(_menu_title)
	var illustration: TextureRect = DungeonStyle.image_rect(BattleView.ELITE_PORTRAIT, false)
	illustration.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu.add_child(illustration)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", DungeonStyle.art_panel())
	_menu.add_child(frame)
	var entry: VBoxContainer = DungeonStyle.column(12)
	frame.add_child(entry)
	_menu_summary = DungeonStyle.label("Решайте задачи в бою и ищите лестницу на следующий этаж.", 16, DungeonStyle.PAPER)
	_menu_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entry.add_child(_menu_summary)
	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "Код подземелья (необязательно)"
	_seed_input.max_length = 11
	_seed_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_seed_input.custom_minimum_size.y = 48
	_seed_input.text_submitted.connect(func(_value: String) -> void: _start())
	entry.add_child(_seed_input)
	var start: Button = DungeonStyle.button("Начать забег", 56, 20)
	start.add_theme_stylebox_override("normal", DungeonStyle.box(Color("#4b3224"), DungeonStyle.GOLD))
	start.pressed.connect(_start)
	entry.add_child(start)
	entry.add_child(DungeonStyle.label("ВИТРИНЫ · ПО 16 КОМНАТ", 12, DungeonStyle.GOLD))
	var biomes := GridContainer.new()
	biomes.columns = 2
	biomes.add_theme_constant_override("h_separation", 6)
	biomes.add_theme_constant_override("v_separation", 6)
	entry.add_child(biomes)
	for biome in range(ExplorationMap.NAMES.size()):
		var button := DungeonStyle.button(ExplorationMap.NAMES[biome], 46, 13)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(_start_preview.bind(biome))
		if biome == RoomCatalog.Biome.SPACEX:
			entry.add_child(button)
		else:
			biomes.add_child(button)
	var keys: Label = DungeonStyle.label("Тап по клетке · свайп и щипок для камеры", 13, DungeonStyle.MUTED)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(keys)


func _build_exploration() -> void:
	_game = DungeonStyle.column(12)
	add_child(_game)
	_game.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_game.offset_left = 18
	_game.offset_right = -18
	_game.offset_top = 13
	_game.offset_bottom = -15
	_game.hide()

	var banner := HBoxContainer.new()
	banner.alignment = BoxContainer.ALIGNMENT_BEGIN
	_game.add_child(banner)
	_floor_label = DungeonStyle.label("", 29, DungeonStyle.PAPER, true)
	_floor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	banner.add_child(_floor_label)
	_floor_seed = DungeonStyle.label("", 13, DungeonStyle.GOLD)
	_floor_seed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_child(_floor_seed)
	var leave := DungeonStyle.button("Меню", 40, 13)
	leave.pressed.connect(_return_to_menu)
	banner.add_child(leave)

	var status_frame := PanelContainer.new()
	status_frame.add_theme_stylebox_override("panel", DungeonStyle.box(DungeonStyle.PANEL, DungeonStyle.LINE, 10))
	_game.add_child(status_frame)
	var status_layout: VBoxContainer = DungeonStyle.column(7)
	status_frame.add_child(status_layout)
	var meters := HBoxContainer.new()
	meters.add_theme_constant_override("separation", 12)
	status_layout.add_child(meters)
	var health_column: VBoxContainer = DungeonStyle.column(4)
	health_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meters.add_child(health_column)
	_health_label = DungeonStyle.label("", 14)
	health_column.add_child(_health_label)
	_health = DungeonStyle.bar(DungeonStyle.RED, 6)
	health_column.add_child(_health)
	var experience_column: VBoxContainer = DungeonStyle.column(4)
	experience_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meters.add_child(experience_column)
	_experience_label = DungeonStyle.label("", 14)
	experience_column.add_child(_experience_label)
	_experience = DungeonStyle.bar(DungeonStyle.GOLD, 6)
	experience_column.add_child(_experience)
	_stats = DungeonStyle.label("", 13, DungeonStyle.MUTED)
	status_layout.add_child(_stats)

	_room_bar = HBoxContainer.new()
	_room_bar.add_theme_constant_override("separation", 6)
	var previous := DungeonStyle.button("‹", 38, 21)
	previous.tooltip_text = "Предыдущая комната витрины"
	previous.pressed.connect(_switch_room.bind(-1))
	_room_bar.add_child(previous)
	_room_label = DungeonStyle.label("", 14, DungeonStyle.GOLD, true)
	_room_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_room_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_bar.add_child(_room_label)
	var next := DungeonStyle.button("›", 38, 21)
	next.tooltip_text = "Следующая комната витрины"
	next.pressed.connect(_switch_room.bind(1))
	_room_bar.add_child(next)
	_game.add_child(_room_bar)

	_dungeon_view = DungeonView.new()
	_game.add_child(_dungeon_view)
	_dungeon_view.tile_tapped.connect(_route_to)
	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 48
	footer.add_theme_constant_override("separation", 6)
	_game.add_child(footer)
	_status = DungeonStyle.label("", 14, DungeonStyle.GOLD)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	_object_button = DungeonStyle.button("Взаимодействовать", 46, 14)
	_object_button.pressed.connect(_open_nearby_object)
	footer.add_child(_object_button)
	_object_button.hide()


func _start_preview(biome: int) -> void:
	_cancel_route()
	_preview_biome = biome
	_preview_steps = 0
	_focus_room = 0
	var world := WorldState.new(0, BALANCE, DUNGEON, SKELETON, ELITE)
	world.map = RoomDungeon.generate(biome, 1, 20261204, true)
	world.player.cell = world.map.start
	world.enemies.clear()
	_turns = TurnSystem.new(world, ARITHMETIC)
	_feedback = "‹ › — комнаты · тап — идти · свайп и щипок — камера"
	_seed_input.release_focus()
	_menu.hide()
	_refresh()


func _switch_room(direction: int) -> void:
	if _turns == null or _preview_biome < 0:
		return
	var count := _turns.world.map.room_types.size()
	if count == 0:
		return
	_select_showcase_room(posmod(_focus_room + direction, count))


func _select_showcase_room(index: int) -> void:
	if _turns == null or _preview_biome < 0:
		return
	var world := _turns.world
	var map := world.map
	if index < 0 or index >= map.room_bounds.size():
		return
	var rect := map.room_bounds[index]
	var center := rect.get_center()
	var dest := world.player.cell
	var distance := 9999
	var kind := map.room_types[index]
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not map.is_floor(cell) or map.room_at.get(cell, -1) != kind:
				continue
			var d: int = (cell - center).abs().x + (cell - center).abs().y
			if d < distance:
				distance = d
				dest = cell
	_cancel_route()
	_focus_room = index
	world.player.cell = dest
	_dungeon_view.focus_on(dest)
	_feedback = "Витрина: " + RoomCatalog.title(_preview_biome, kind)
	_refresh()


func _nearby_object() -> FieldObject:
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _object_view.object != null:
		return null
	var world := _turns.world
	return world.map.adjacent_object(world.player.cell)


func _open_nearby_object() -> void:
	var target := _nearby_object()
	if target == null:
		return
	_cancel_route()
	_dungeon_view.set_input_enabled(false)
	_object_view.present(target, _dungeon_view.object_texture(target))
	_game.hide()


func _close_object() -> void:
	if _object_view.object == null:
		return
	_object_view.dismiss()
	_refresh()


func _return_to_menu() -> void:
	_cancel_route()
	_object_view.dismiss()
	_dungeon_view.set_input_enabled(false)
	_battle.dismiss()
	_game.hide()
	_turns = null
	_menu_title.text = "Первое\nподземелье"
	_menu_summary.text = "Решайте задачи в бою и ищите лестницу на следующий этаж."
	_menu.show()


func _cancel_route() -> void:
	_path.clear()
	_stepper.stop()
	_dungeon_view.mark_destination(ExplorationMap.INVALID)


func _route_to(cell: Vector2i) -> void:
	if _object_view.object != null:
		return
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	_cancel_route()
	_path = ExplorationMap.route(_turns.world, cell)
	if _path.is_empty():
		return
	_dungeon_view.mark_destination(cell)
	_step_route()
	if not _path.is_empty():
		_stepper.start()


func _step_route() -> void:
	if _object_view.object != null:
		return
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _path.is_empty():
		_cancel_route()
		return
	var world := _turns.world
	var map := world.map
	var target: Vector2i = _path.pop_front()
	var direction := target - world.player.cell
	if not DungeonMap.DIRECTIONS.has(direction) or not map.is_floor(target):
		_cancel_route()
		return
	_move(direction)
	if _path.is_empty() or _turns.phase != TurnSystem.Phase.PLAYER or world.map != map:
		_cancel_route()


func _start() -> void:
	var code: String = _seed_input.text.strip_edges()
	if not code.is_empty() and (not code.is_valid_int() or code.to_int() < -2147483648 or code.to_int() > 2147483647):
		_menu_summary.text = "Введите целое число от −2 147 483 648 до 2 147 483 647."
		return
	_cancel_route()
	_preview_biome = -1
	_seed_input.release_focus()
	_seed_input.text = ""
	var run_seed: int = randi_range(0, 2147483647) if code.is_empty() else code.to_int()
	var world := WorldState.new(run_seed, BALANCE, DUNGEON, SKELETON, ELITE, true)
	_turns = TurnSystem.new(world, ARITHMETIC)
	_feedback = "Найдите лестницу в глубину."
	_menu.hide()
	_refresh()


func _move(direction: Vector2i) -> void:
	if _object_view.object != null:
		return
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	if _preview_biome >= 0:
		var target := _turns.world.player.cell + direction
		if _turns.world.map.is_floor(target):
			_turns.world.player.cell = target
			_preview_steps += 1
			_feedback = "Лестница · выход отключён в режиме осмотра" if target == _turns.world.map.exit else ""
			_refresh()
		return
	var previous_floor: int = _turns.world.floor_number
	if _turns.move(direction, Time.get_ticks_msec()):
		_feedback = ""
		if _turns.world.floor_number != previous_floor:
			_feedback = "Вы спустились глубже и перевели дух."
		_refresh()


func _choose(action: CombatSystem.Action) -> void:
	if _turns != null and _turns.phase == TurnSystem.Phase.COMBAT and _turns.combat.choose(action, Time.get_ticks_msec()):
		var labels: PackedStringArray = ["Обычная атака", "Мощная атака", "Защита"]
		_battle.present(_turns.combat, _turns.world.player, labels[action])


func _answer(input: String) -> void:
	var previous_floor: int = _turns.world.floor_number
	var result: CombatSystem.Round = _turns.answer(input, Time.get_ticks_msec())
	if result == null:
		return
	_feedback = _round_description(result)
	if _turns.world.floor_number != previous_floor:
		_feedback += " Новый этаж."
	_refresh()


func _round_description(result: CombatSystem.Round) -> String:
	var parts := PackedStringArray()
	match result.answer:
		MathEngine.Outcome.CORRECT:
			if result.damage_dealt > 0:
				parts.append("Урон врагу %d" % result.damage_dealt)
			else:
				parts.append("Вы защитились")
		MathEngine.Outcome.WRONG:
			parts.append("Неверный ответ")
		MathEngine.Outcome.TIMEOUT:
			parts.append("Время вышло")
	if result.damage_received > 0:
		parts.append("−%d здоровья" % result.damage_received)
	if result.experience > 0:
		parts.append("+%d опыта" % result.experience)
	if result.levels > 0:
		parts.append("Новый уровень!")
	return " · ".join(parts)


func _refresh() -> void:
	if _object_view.object != null:
		return
	var world: WorldState = _turns.world
	var player: PlayerState = world.player
	if _turns.phase == TurnSystem.Phase.FINISHED:
		_dungeon_view.set_input_enabled(false)
		_battle.dismiss()
		_game.hide()
		_menu_title.text = "Забег\nокончен"
		_menu_summary.text = "Этаж %d · Уровень %d · Ходов %d\nКод подземелья %d" % [
			world.floor_number, player.level, _turns.turn_count, world.seed_value
		]
		_menu.show()
		return
	var full_combat: bool = _turns.phase == TurnSystem.Phase.COMBAT and not _turns.combat.quick
	_game.visible = not full_combat
	_dungeon_view.set_input_enabled(_turns.phase == TurnSystem.Phase.PLAYER)
	if not full_combat:
		var shown_biome := maxi(world.map.biome, 0)
		_floor_label.text = ExplorationMap.NAMES[_preview_biome] if _preview_biome >= 0 else "Этаж %d · %s" % [world.floor_number, ExplorationMap.NAMES[shown_biome]]
		_room_bar.visible = _preview_biome >= 0
		if _preview_biome >= 0:
			var current_type: int = world.map.room_at.get(player.cell, -1)
			if current_type >= 0:
				# Every kind occurs exactly once in a showcase.
				_focus_room = world.map.room_types.find(current_type)
			var title := RoomCatalog.title(shown_biome, current_type)
			_room_label.text = "%02d/16  %s" % [_focus_room + 1, title if not title.is_empty() else "Коридор"]
		_floor_label.add_theme_font_size_override("font_size", 21 if _preview_biome >= 0 else 19)
		_floor_seed.text = "" if _preview_biome >= 0 else "Код %d" % world.seed_value
		_health_label.text = "Здоровье  %d/%d" % [player.hp, player.max_hp]
		_experience_label.text = "Ур. %d    Опыт %d/%d" % [player.level, player.experience, player.experience_target]
		_stats.text = "Сила %d     Защита %d     Ловкость %d     Интеллект %d" % [player.strength, player.defense, player.agility, player.intellect]
		_health.max_value = player.max_hp
		_health.value = player.hp
		_experience.max_value = player.experience_target
		_experience.value = player.experience
		_status.text = _feedback if not _feedback.is_empty() else "Шагов %d" % (_preview_steps if _preview_biome >= 0 else _turns.turn_count)
		_dungeon_view.draw_state(world, shown_biome)
		var adjacent := _nearby_object()
		_object_button.visible = adjacent != null
		if adjacent != null:
			_status.text = "Рядом: " + adjacent.display_name()
			_object_button.tooltip_text = adjacent.display_name()
	if _turns.phase == TurnSystem.Phase.COMBAT:
		_battle.present(_turns.combat, player, _feedback)
	else:
		_battle.dismiss()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed:
		return
	if _object_view.object != null:
		if key.keycode == KEY_ESCAPE:
			_close_object()
		get_viewport().set_input_as_handled()
		return
	if _menu.visible:
		if key.keycode in [KEY_ENTER, KEY_KP_ENTER] and not key.echo:
			_start()
			get_viewport().set_input_as_handled()
		return
	if _turns.phase == TurnSystem.Phase.COMBAT:
		_combat_key(key)
	elif DIRECTIONS_BY_KEY.has(key.physical_keycode):
		_cancel_route()
		_move(DIRECTIONS_BY_KEY[key.physical_keycode])
		get_viewport().set_input_as_handled()


func _combat_key(key: InputEventKey) -> void:
	if key.echo:
		return
	var digit: int = -1
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		digit = key.keycode - KEY_0
	elif key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9:
		digit = key.keycode - KEY_KP_0
	if digit >= 0:
		if _turns.combat.trial != null:
			_battle.append_digit(str(digit))
		elif digit in [1, 2, 3]:
			_choose(BattleView.ACTIONS[digit - 1])
	elif key.keycode == KEY_BACKSPACE:
		_battle.erase()
	elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_battle.confirm()
	get_viewport().set_input_as_handled()
