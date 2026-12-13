extends Control

const Engraving = preload("res://game/ui/engraved_arena_style.gd")
const MENU_COVER: Texture2D = preload("res://assets/ui/expedition/threshold.webp")
const MENU_ICON: Texture2D = preload("res://assets/ui/expedition/menu.svg")
const COMBAT_INVENTORY_Z := 32
const TapScroll = preload("res://game/ui/tap_scroll.gd")

const CharacterSheet = preload("res://game/ui/character_sheet.gd")
const InventoryPanel = preload("res://game/ui/inventory_panel.gd")
const BALANCE: GameBalance = preload("res://data/balance.tres")
const DUNGEON: DungeonSettings = preload("res://data/dungeon.tres")
const ARITHMETIC: MathSettings = preload("res://data/arithmetic.tres")
const SKELETON: EnemyProfile = preload("res://data/skeleton.tres")
const ELITE: EnemyProfile = preload("res://data/elite.tres")
# Acceleration/deceleration consume only the ends of the full path.
const ROUTE_CELL_SECONDS := 0.150
const ROUTE_RAMP_FRACTION := 0.34
const REST_STEP_SECONDS := 0.19
const REST_START_SECONDS := FieldFog.TRANSITION_SECONDS + 0.19
const MEDKIT_SFX: AudioStream = preload("res://assets/sfx/medkit-use.wav")
const STOP_ICON: Texture2D = preload("res://assets/ui/field_controls/stop.svg")
const WAIT_ICON: Texture2D = preload("res://assets/ui/field_controls/wait.svg")
const REST_ICON: Texture2D = preload("res://assets/ui/field_controls/rest.svg")
const WAKE_ICON: Texture2D = preload("res://assets/ui/field_controls/wake.svg")
const MEDITATE_ICON: Texture2D = preload("res://assets/ui/field_controls/meditation.svg")
const BAG_ICON: Texture2D = preload("res://assets/ui/field_controls/backpack.svg")
const DIRECTIONS_BY_KEY: Dictionary = {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
	KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
	KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
	KEY_KP_8: Vector2i.UP, KEY_KP_6: Vector2i.RIGHT,
	KEY_KP_2: Vector2i.DOWN, KEY_KP_4: Vector2i.LEFT,
	KEY_KP_7: Vector2i(-1, -1), KEY_KP_9: Vector2i(1, -1),
	KEY_KP_3: Vector2i(1, 1), KEY_KP_1: Vector2i(-1, 1),
}

var _turns: TurnSystem
var _menu: VBoxContainer
var _game: Control
var _hud: Control
var _hud_chip: Button
var _stats_panel: CharacterSheet
var _menu_button: Button
var _wait_button: Button
var _stop_button: Button
var _stop_pointer_held := false
var _meditate_button: Button
var _inventory_button: Button
var _inventory_panel: InventoryPanel
var _combat_inventory_open := false
var _inventory_field_index := -1
var _kit_pickup_button: Button
var _rest_button: Button
var _rest_clock := 0.0
var _medkit_sound: AudioStreamPlayer
var _field_wound: WoundFlash
var _field_footer: Control
var _field_context_layer: VBoxContainer
var _field_action_timer: Timer
var _field_action_held: Button
var _field_action_long: Button
var _context: PanelContainer
var _toast: PanelContainer
var _toast_label: Label
var _toast_timer: Timer
var _battle: BattleView
var _atlas_view: AtlasView
var _atlas_button: Button
var _resume_button: Button
var _new_confirmation: ConfirmationDialog
var _save_timer: Timer
var _save_path := "user://expedition.save"
var _dungeon_view: DungeonView
var _seed_input: LineEdit
var _menu_title: Label
var _menu_cover: TextureRect
var _menu_home: VBoxContainer
var _menu_setup: VBoxContainer
var _menu_cases: VBoxContainer
var _cases_scroll: TapScroll
var _new_menu_run: Button
var _field_stamina_label: Label
var _field_mana_label: Label
var _menu_summary: Label
var _floor_label: Label
var _health_label: Label
var _status: Label
var _health: HealthMeter
var _feedback: String = ""
var _preview_biome := -1
var _path: Array[Vector2i] = []
var _route_attack_target: EnemyState
var _route_resident: EnemyState
var _route_mentor := false
var _route_active := false
var _route_first := true
var _segment_accelerates := false
var _segment_brakes := false
var _segment_elapsed := 0.0
var _segment_duration := 0.0
var _segment_start := Vector2.ZERO
var _segment_end := Vector2.ZERO
var _pending_manual := Vector2i.ZERO
var _room_bar: HBoxContainer
var _room_label: Label
var _focus_room := 0
var _object_button: Button
var _door_actions: HFlowContainer
var _door_main_button: Button
var _door_break_button: Button
var _door_strike_pending := false
var _object_view: ObjectInteraction
var _practice_view: KnowledgePractice
var _professor_dialogue: ProfessorDialogue
var _outpost_dialogue: OutpostDialogue
var _professor_arena: ProfessorArena
var _professor_button: Button
var _resident_menu: ResidentActionMenu
var _resident_menu_cell := ExplorationMap.INVALID
var _npc_join_button: Button
var _npc_side_menu: PopupMenu
var _npc_help_panel: PanelContainer
var _npc_help_text: Label
var _npc_help_yes: Button
var _npc_help_no: Button
var _npc_help_battle: NpcBattle
var _npc_help_rushing := false
var _field_impact_playing := false
var _field_panel: FieldEncounterPanel
var _presented_encounter: FieldEncounter
var _escape_animating := false
var _enable_field_encounters := true


func _ready() -> void:
	get_tree().quit_on_go_back = false
	theme = DungeonStyle.make_theme()
	var backdrop: TextureRect = DungeonStyle.image_rect(DungeonStyle.BACKDROP, true)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade: ColorRect = DungeonStyle.shade(Color(0.039, 0.052, 0.068, 0.53))
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_menu()
	_build_exploration()
	_resident_menu = ResidentActionMenu.new()
	add_child(_resident_menu)
	_resident_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_resident_menu.action_selected.connect(_resident_action)
	_resident_menu.dismissed.connect(_dismiss_resident_menu)
	_inventory_panel = InventoryPanel.new()
	add_child(_inventory_panel)
	_inventory_panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_inventory_panel.closed.connect(_close_inventory)
	_inventory_panel.world_window_changed.connect(_frame_inventory_window)
	_inventory_panel.item_action_requested.connect(_inventory_action)
	_battle = BattleView.new()
	add_child(_battle)
	_battle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_battle.action_chosen.connect(_choose)
	_battle.submitted.connect(_answer)
	_battle.combat_inventory_requested.connect(_open_combat_inventory)
	_object_view = ObjectInteraction.new()
	add_child(_object_view)
	_object_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_object_view.closed.connect(_close_object)
	_object_view.inspected.connect(_queue_save)
	_object_view.practice_requested.connect(_open_knowledge_practice.bind(true))
	_practice_view = KnowledgePractice.new()
	add_child(_practice_view)
	_practice_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_practice_view.saved.connect(_persist_run)
	_practice_view.closed.connect(_close_knowledge_practice)
	_atlas_view = AtlasView.new()
	add_child(_atlas_view)
	_atlas_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_atlas_view.closed.connect(_close_atlas)
	_professor_dialogue = ProfessorDialogue.new()
	add_child(_professor_dialogue)
	_professor_dialogue.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_professor_dialogue.closed.connect(_professor_return)
	_professor_dialogue.sparring_requested.connect(_start_professor_duel)
	_outpost_dialogue = preload("res://game/ui/outpost_dialogue.gd").new()
	add_child(_outpost_dialogue)
	_outpost_dialogue.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_outpost_dialogue.closed.connect(_refresh)
	_professor_arena = ProfessorArena.new()
	add_child(_professor_arena)
	_professor_arena.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_professor_arena.closed.connect(_professor_return)
	_professor_arena.combat_inventory_requested.connect(_open_combat_inventory)
	_professor_arena.hide()
	_medkit_sound = AudioStreamPlayer.new()
	_medkit_sound.stream = MEDKIT_SFX
	_medkit_sound.volume_db = -4.0
	add_child(_medkit_sound)
	_field_wound = WoundFlash.new()
	add_child(_field_wound)
	_field_wound.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.timeout.connect(_persist_run)
	add_child(_save_timer)
	resized.connect(_fit_menu)
	_fit_menu()


func _build_menu() -> void:
	_menu = DungeonStyle.column(8)
	_menu.name = "ExpeditionMenu"
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_menu.offset_top = 18
	_menu.offset_bottom = -13
	var masthead := Engraving.label("ЗНАНИЕ — СИЛА", 12, Engraving.GOLD)
	masthead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(masthead)
	_menu_title = Engraving.label("KRPG", 53)
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(_menu_title)

	_menu_cover = DungeonStyle.image_rect(MENU_COVER, false)
	_menu_cover.size_flags_vertical = SIZE_EXPAND_FILL
	_menu_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_menu_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_menu_cover.clip_contents = true
	_menu_cover.mouse_filter = MOUSE_FILTER_IGNORE
	_menu.add_child(_menu_cover)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Engraving.skin("panel", 13))
	_menu.add_child(frame)
	var entry := DungeonStyle.column(7)
	frame.add_child(entry)
	_menu_summary = Engraving.label("", 14, Engraving.MUTED)
	_menu_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entry.add_child(_menu_summary)
	_menu_home = DungeonStyle.column(7)
	_menu_setup = DungeonStyle.column(7)
	_menu_cases = DungeonStyle.column(6)
	for page in [_menu_home, _menu_setup, _menu_cases]:
		entry.add_child(page)

	_resume_button = _overlay_button("Продолжить экспедицию", 52, 18, true)
	_resume_button.pressed.connect(_resume_run)
	_menu_home.add_child(_resume_button)
	_new_menu_run = _overlay_button("Новая экспедиция", 49, 18)
	_new_menu_run.pressed.connect(_show_menu_page.bind(1))
	_menu_home.add_child(_new_menu_run)
	var showcase := _overlay_button("Витрины биомов", 48, 16)
	showcase.pressed.connect(_show_menu_page.bind(2))
	_menu_home.add_child(showcase)

	_seed_input = LineEdit.new()
	_seed_input.name = "DungeonSeed"
	_seed_input.placeholder_text = "Код подземелья (необязательно)"
	_seed_input.max_length = 11
	_seed_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_seed_input.custom_minimum_size.y = 48
	_seed_input.add_theme_stylebox_override("normal", Engraving.skin("button", 10))
	_seed_input.add_theme_stylebox_override("focus", Engraving.skin("chosen", 10))
	_seed_input.add_theme_color_override("font_color", Engraving.IVORY)
	_seed_input.text_submitted.connect(func(_value: String) -> void: _request_start())
	_menu_setup.add_child(_seed_input)
	var start := _overlay_button("Начать экспедицию", 54, 18, true)
	start.pressed.connect(_request_start)
	_menu_setup.add_child(start)
	var setup_back := _overlay_button("Назад", 44, 16)
	setup_back.pressed.connect(_show_menu_page.bind(0))
	_menu_setup.add_child(setup_back)

	_cases_scroll = TapScroll.new()
	_cases_scroll.name = "ShowcaseScroller"
	_cases_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cases_scroll.scroll_deadzone = 9
	_menu_cases.add_child(_cases_scroll)
	var biomes := DungeonStyle.column(4)
	biomes.size_flags_horizontal = SIZE_EXPAND_FILL
	biomes.mouse_filter = MOUSE_FILTER_IGNORE
	_cases_scroll.add_child(biomes)
	var biome_keys := ["starter", "salt", "archive", "copper", "spacex", "beaver", "lumber", "outcast"]
	for biome in range(ExplorationMap.NAMES.size()):
		var button := _overlay_button(ExplorationMap.NAMES[biome], 48, 15)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 32)
		var tile := AtlasTexture.new()
		tile.atlas = load("res://assets/rooms/%s-base.png" % biome_keys[biome]) as Texture2D
		tile.region = Rect2(256, 0, 128, 128)
		button.icon = tile
		button.clip_text = true
		button.tooltip_text = "16 комнат · не затрагивает сохранённую экспедицию"
		button.pressed.connect(_start_preview.bind(biome))
		biomes.add_child(button)
		_cases_scroll.register_tap(button)
	var cases_back := _overlay_button("В главное меню", 44, 16)
	cases_back.pressed.connect(_show_menu_page.bind(0))
	_menu_cases.add_child(cases_back)

	var version := Engraving.label("ПРЕВЬЮ  " + str(ProjectSettings.get_setting("application/config/version")), 11, Engraving.MUTED)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(version)
	_new_confirmation = ConfirmationDialog.new()
	_new_confirmation.title = "Начать новую экспедицию?"
	_new_confirmation.dialog_text = "Новый забег заменит сохранение текущей экспедиции."
	_new_confirmation.ok_button_text = "Начать заново"
	_new_confirmation.cancel_button_text = "Отмена"
	_new_confirmation.confirmed.connect(_start)
	_new_confirmation.add_theme_stylebox_override("embedded_border", Engraving.skin("panel", 10))
	add_child(_new_confirmation)
	_show_menu_page(0)


func _show_menu_page(page: int) -> void:
	_menu_home.visible = page == 0
	_menu_setup.visible = page == 1
	_menu_cases.visible = page == 2
	_menu_cover.visible = page != 2
	_menu_title.text = ["KRPG", "Новый забег", "Витрины биомов"][page]
	_menu_summary.text = ["ЭКСПЕДИЦИЯ · СТАРАЯ ЗАСТАВА",
		"Пустой код создаёт новое подземелье. Свой код позволит повторить знакомый маршрут.",
		"Восемь биомов · по 16 комнат · без сохранения"][page]
	if page == 0:
		_resume_button.visible = WorldState.has_saved_expedition(_save_path)
		Engraving.hud_button(_new_menu_run, false, not _resume_button.visible, 18)
	if page != 1:
		_seed_input.release_focus()
	_fit_menu()


func _fit_menu() -> void:
	var side := maxf(17.0, (size.x - 477.0) * 0.5)
	_menu.offset_left = side
	_menu.offset_right = -side
	var short := size.y < 555
	_menu_title.add_theme_font_size_override("font_size", 32 if short or _menu_cases.visible else (53 if _menu_home.visible else 38))
	_cases_scroll.custom_minimum_size.y = minf(415.0, maxf(106.0, size.y - 227.0))


func _build_exploration() -> void:
	_game = Control.new()
	_game.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_game)
	_game.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_game.hide()
	_dungeon_view = DungeonView.new()
	_game.add_child(_dungeon_view)
	_dungeon_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dungeon_view.tile_tapped.connect(_route_to)
	_dungeon_view.camera_manipulated.connect(_cancel_route)
	_dungeon_view.door_strike_finished.connect(_finish_door_strike)
	_dungeon_view.body_impact_landed.connect(_on_field_impact_landed)
	_field_panel = FieldEncounterPanel.new()
	_game.add_child(_field_panel)
	_field_panel.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_field_panel.anchor_left = 0.06
	_field_panel.anchor_right = 0.94
	_field_panel.offset_left = 0
	_field_panel.offset_right = 0
	_field_panel.offset_top = -126
	_field_panel.offset_bottom = -18
	_field_panel.grow_vertical = GROW_DIRECTION_BEGIN
	_field_panel.accepted.connect(_field_accept)
	_field_panel.flee_requested.connect(_field_flee)
	_field_panel.submitted.connect(_field_answer)

	_hud = Control.new()
	_hud.mouse_filter = MOUSE_FILTER_IGNORE
	_game.add_child(_hud)
	_hud.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_game.move_child(_field_panel, -1)

	_hud_chip = _overlay_button("", 72)
	_hud_chip.tooltip_text = "Лист персонажа (C)"
	_hud.add_child(_hud_chip)
	_hud_chip.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_hud_chip.offset_left = 12
	_hud_chip.offset_right = -65
	_hud_chip.offset_top = 12
	_hud_chip.offset_bottom = 84
	_hud_chip.pressed.connect(func() -> void: _set_stats(not _stats_panel.visible))
	var vitals := DungeonStyle.column(3)
	_hud_chip.add_child(vitals)
	vitals.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	vitals.offset_left = 9
	vitals.offset_right = -9
	vitals.offset_top = 6
	vitals.offset_bottom = -6
	vitals.mouse_filter = MOUSE_FILTER_IGNORE
	var identity := HBoxContainer.new()
	identity.mouse_filter = MOUSE_FILTER_IGNORE
	identity.add_theme_constant_override("separation", 6)
	var portrait := Engraving.concept_picture("portrait_hero", Vector2(26, 23))
	identity.add_child(portrait)
	_floor_label = Engraving.label("", 13)
	_floor_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_floor_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_floor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(_floor_label)
	vitals.add_child(identity)
	var values := HBoxContainer.new()
	values.mouse_filter = MOUSE_FILTER_IGNORE
	values.add_theme_constant_override("separation", 4)
	vitals.add_child(values)
	_health_label = _field_resource(values, "heart", Engraving.RED, "Здоровье")
	_field_stamina_label = _field_resource(values, "stamina", Engraving.GREEN, "Выносливость")
	_field_mana_label = _field_resource(values, "mana", Engraving.CYAN, "Исчисление")
	_health = HealthMeter.make(Engraving.RED, 4)
	vitals.add_child(_health)
	_health.mouse_filter = MOUSE_FILTER_IGNORE

	_menu_button = _overlay_button("", 46, 22)
	_menu_button.icon = MENU_ICON
	_menu_button.expand_icon = true
	_menu_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_button.add_theme_constant_override("icon_max_width", 27)
	_menu_button.accessibility_name = "Главное меню"
	_menu_button.tooltip_text = "Вернуться в главное меню"
	_hud.add_child(_menu_button)
	_menu_button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_menu_button.offset_left = -58
	_menu_button.offset_right = -12
	_menu_button.offset_top = 12
	_menu_button.offset_bottom = 58
	_menu_button.pressed.connect(_return_to_menu)

	_atlas_button = _overlay_button("Атлас", 44, 14)
	_atlas_button.tooltip_text = "Атлас экспедиции (M)"
	_hud.add_child(_atlas_button)
	_atlas_button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_atlas_button.offset_left = -102
	_atlas_button.offset_right = -12
	_atlas_button.offset_top = 92
	_atlas_button.offset_bottom = 136
	_atlas_button.pressed.connect(_open_atlas)
	_atlas_button.hide()

	_room_bar = HBoxContainer.new()
	_room_bar.add_theme_constant_override("separation", 6)
	var previous := _overlay_button("‹", 44, 21)
	previous.tooltip_text = "Предыдущая комната витрины"
	previous.pressed.connect(_switch_room.bind(-1))
	_room_bar.add_child(previous)
	var room_badge := PanelContainer.new()
	room_badge.size_flags_horizontal = SIZE_EXPAND_FILL
	room_badge.add_theme_stylebox_override("panel", Engraving.skin("panel", 5))
	_room_bar.add_child(room_badge)
	_room_label = DungeonStyle.label("", 13, DungeonStyle.GOLD, true)
	_room_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_badge.add_child(_room_label)
	var next := _overlay_button("›", 44, 21)
	next.tooltip_text = "Следующая комната витрины"
	next.pressed.connect(_switch_room.bind(1))
	_room_bar.add_child(next)
	_hud.add_child(_room_bar)
	_room_bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_room_bar.offset_left = 12
	_room_bar.offset_right = -12
	_room_bar.offset_top = 92
	_room_bar.offset_bottom = 136

	# The contextual stack is anchored ABOVE the fixed dock. Wrapping or
	# hiding its controls never reflows a single slot in the dock.
	_field_footer = Control.new()
	_field_footer.name = "FieldFooter"
	_field_footer.mouse_filter = MOUSE_FILTER_IGNORE
	_hud.add_child(_field_footer)
	_field_footer.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_field_footer.offset_left = 12
	_field_footer.offset_right = -12
	_field_footer.offset_top = -68
	_field_footer.offset_bottom = -14
	var dock_back := Panel.new()
	dock_back.mouse_filter = MOUSE_FILTER_IGNORE
	dock_back.add_theme_stylebox_override("panel", Engraving.skin("panel", 4))
	_field_footer.add_child(dock_back)
	dock_back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dock := HBoxContainer.new()
	dock.name = "FieldActionDock"
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.mouse_filter = MOUSE_FILTER_IGNORE
	dock.add_theme_constant_override("separation", 6)
	_field_footer.add_child(dock)
	dock.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dock.offset_left = 4
	dock.offset_right = -4
	dock.offset_top = 2
	dock.offset_bottom = 0

	_stop_button = _field_action_button("Stop", STOP_ICON, "Стоп · отменить маршрут", true)
	_stop_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_stop_button.pressed.connect(_stop_button_pressed)
	dock.add_child(_stop_button)
	_wait_button = _field_action_button("Wait", WAIT_ICON, "Ждать · пропустить ход (Пробел)")
	_bind_field_action(_wait_button, _wait_turn)
	dock.add_child(_wait_button)
	_rest_button = _field_action_button("Rest", REST_ICON, "Отдых · восстановить здоровье (R)")
	_bind_field_action(_rest_button, _toggle_rest)
	dock.add_child(_rest_button)
	_meditate_button = _field_action_button("Meditate", MEDITATE_ICON, "Медитация · восполнить Исчисление (T)")
	_bind_field_action(_meditate_button, _open_knowledge_practice.bind(false))
	dock.add_child(_meditate_button)
	_inventory_button = _field_action_button("FieldBackpack", BAG_ICON, "Рюкзак (I)", true)
	_bind_field_action(_inventory_button, _open_inventory)
	dock.add_child(_inventory_button)
	_field_action_timer = Timer.new()
	_field_action_timer.one_shot = true
	_field_action_timer.timeout.connect(_show_field_action_hint)
	_field_footer.add_child(_field_action_timer)

	_field_context_layer = DungeonStyle.column(5)
	_field_context_layer.name = "FieldContextLayer"
	_field_context_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_field_footer.add_child(_field_context_layer)
	_field_context_layer.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_field_context_layer.offset_bottom = -5
	_field_context_layer.grow_vertical = GROW_DIRECTION_BEGIN
	_field_context_layer.minimum_size_changed.connect(_fit_field_footer.call_deferred)
	_build_npc_help_panel()

	_context = PanelContainer.new()
	_context.mouse_filter = MOUSE_FILTER_IGNORE
	_context.size_flags_horizontal = SIZE_SHRINK_CENTER
	_context.custom_minimum_size.x = 220
	_context.add_theme_stylebox_override("panel", Engraving.skin("panel", 6))
	_field_context_layer.add_child(_context)
	_status = DungeonStyle.label("", 13, DungeonStyle.PAPER)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_context.add_child(_status)

	_door_actions = HFlowContainer.new()
	_door_actions.alignment = FlowContainer.ALIGNMENT_CENTER
	_door_actions.last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_CENTER
	_door_actions.mouse_filter = MOUSE_FILTER_IGNORE
	_door_actions.add_theme_constant_override("h_separation", 6)
	_door_actions.add_theme_constant_override("v_separation", 5)
	_field_context_layer.add_child(_door_actions)
	_object_button = _overlay_button("Осмотреть", 48, 14, true)
	_object_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_object_button.pressed.connect(_open_nearby_object)
	_door_actions.add_child(_object_button)
	_kit_pickup_button = _overlay_button("В рюкзак", 48, 14)
	_kit_pickup_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_kit_pickup_button.pressed.connect(_pick_up_kit)
	_door_actions.add_child(_kit_pickup_button)
	_kit_pickup_button.hide()
	_door_main_button = _overlay_button("Открыть", 48, 14, true)
	_door_main_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_door_main_button.pressed.connect(_use_door.bind(false))
	_door_actions.add_child(_door_main_button)
	_door_break_button = _overlay_button("Выломать", 48, 14)
	_door_break_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_door_break_button.pressed.connect(_use_door.bind(true))
	_door_actions.add_child(_door_break_button)
	_professor_button = _overlay_button("Поговорить", 48, 14, true)
	_professor_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_professor_button.pressed.connect(_professor_shortcut)
	_door_actions.add_child(_professor_button)
	_professor_button.hide()
	_npc_join_button = _overlay_button("Вступить в бой", 48, 14, true)
	_npc_join_button.focus_mode = Control.FOCUS_NONE
	_npc_join_button.pressed.connect(_offer_npc_join)
	_door_actions.add_child(_npc_join_button)
	_npc_join_button.hide()
	_npc_side_menu = PopupMenu.new()
	_npc_side_menu.add_theme_stylebox_override("panel", Engraving.skin("panel", 8))
	_npc_side_menu.add_theme_stylebox_override("hover", Engraving.skin("chosen", 5))
	_npc_side_menu.add_theme_font_override("font", Engraving.SERIF)
	_npc_side_menu.add_theme_color_override("font_color", Engraving.IVORY)
	_npc_side_menu.id_pressed.connect(_commit_npc_join)
	add_child(_npc_side_menu)
	_door_actions.hide()
	_context.hide()
	_toast = PanelContainer.new()
	_toast.mouse_filter = MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override("panel", Engraving.skin("panel", 7))
	_hud.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_toast.offset_left = -158
	_toast.offset_right = 158
	_toast.offset_top = 143
	_toast.offset_bottom = 173
	_toast_label = DungeonStyle.label("", 13, DungeonStyle.PAPER)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_child(_toast_label)
	_toast.hide()
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(_toast.hide)
	_hud.add_child(_toast_timer)

	_stats_panel = CharacterSheet.new()
	_stats_panel.name = "CharacterSheet"
	_hud.add_child(_stats_panel)
	_stats_panel.closed.connect(_restore_field_after_stats)

	# The map uses _input for camera gestures; reserve overlay controls before
	# that stage consumes a tap and prevents normal Control handling.
	_dungeon_view.pointer_exclusions.assign([_hud_chip, _menu_button, _atlas_button, _room_bar, _wait_button, _stop_button, _rest_button, _inventory_button, _meditate_button, _context, _object_button, _kit_pickup_button, _door_main_button, _door_break_button, _professor_button, _npc_join_button, _npc_help_panel, _stats_panel])


func _build_npc_help_panel() -> void:
	_npc_help_panel = PanelContainer.new()
	_npc_help_panel.mouse_filter = MOUSE_FILTER_STOP
	_npc_help_panel.add_theme_stylebox_override("panel", Engraving.skin("panel", 8))
	_field_context_layer.add_child(_npc_help_panel)
	var content := DungeonStyle.column(5)
	_npc_help_panel.add_child(content)
	_npc_help_text = DungeonStyle.label("", 14, DungeonStyle.PAPER, true)
	_npc_help_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_npc_help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_npc_help_text)
	var choices := HBoxContainer.new()
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	choices.add_theme_constant_override("separation", 6)
	content.add_child(choices)
	_npc_help_yes = _overlay_button("Помочь", 46, 14, true)
	_npc_help_yes.size_flags_horizontal = SIZE_EXPAND_FILL
	_npc_help_yes.pressed.connect(_accept_npc_help)
	choices.add_child(_npc_help_yes)
	_npc_help_no = _overlay_button("Не вмешиваться", 46, 14)
	_npc_help_no.size_flags_horizontal = SIZE_EXPAND_FILL
	_npc_help_no.pressed.connect(_decline_npc_help)
	choices.add_child(_npc_help_no)
	_npc_help_panel.hide()


func _dismiss_npc_help() -> void:
	_npc_help_panel.hide()
	_npc_help_battle = null


func _decline_npc_help() -> void:
	_dismiss_npc_help()
	_refresh()


func _sync_npc_help() -> void:
	if _npc_help_rushing or _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _stats_panel.visible or _inventory_panel.is_open() or _turns.resting:
		_dismiss_npc_help()
		return
	var battle := _turns.world.map.npc_battle
	if battle == null or (battle.help_request_seen and battle != _npc_help_battle):
		_dismiss_npc_help()
		return
	var offer := _turns.npc_help_offer()
	if offer.is_empty():
		_dismiss_npc_help()
		return
	if _npc_help_battle == battle:
		return
	battle.help_request_seen = true
	_npc_help_battle = battle
	_npc_help_text.text = "%s: «Путник, помоги!»" % str(offer["caller"]).trim_prefix("Профессор ")
	_npc_help_panel.show()
	_cancel_route()
	_queue_save()


func _accept_npc_help() -> void:
	if _npc_help_rushing or _turns == null or _npc_help_battle == null:
		return
	var battle := _npc_help_battle
	var offer := _turns.npc_help_offer()
	_dismiss_npc_help()
	if offer.is_empty():
		return
	var path: Array[Vector2i] = offer["path"]
	_stop_rest()
	_reset_route_motion()
	if not path.is_empty():
		_npc_help_rushing = true
		_escape_animating = true
		_hud.hide()
		_dungeon_view.set_input_enabled(false)
		_dungeon_view.focus_on(_turns.world.player.cell)
		await _dungeon_view.animate_field_escape(path)
		_escape_animating = false
		_npc_help_rushing = false
	if _turns.accept_npc_help(Time.get_ticks_msec(), battle):
		_toast.hide()
	_dungeon_view.focus_on(_turns.world.player.cell)
	_refresh()


func _fit_field_footer() -> void:
	_field_context_layer.offset_top = _field_context_layer.offset_bottom - _field_context_layer.get_combined_minimum_size().y


func _bind_field_action(button: Button, activate: Callable) -> void:
	button.button_down.connect(func() -> void:
		_field_action_long = null
		_field_action_held = button
		_field_action_timer.start(0.55))
	button.button_up.connect(func() -> void:
		if _field_action_held == button:
			_field_action_timer.stop()
			_field_action_held = null)
	button.pressed.connect(func() -> void:
		if _field_action_long == button:
			_field_action_long = null
		else:
			activate.call())


func _show_field_action_hint() -> void:
	if not is_instance_valid(_field_action_held) or not _field_action_held.is_visible_in_tree() \
			or _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	_field_action_long = _field_action_held
	_show_toast(_field_action_held.tooltip_text)


func _show_toast(message: String) -> void:
	if message.is_empty() or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	_toast_label.text = message
	_toast.offset_top = 144 if _preview_biome >= 0 else 92
	_toast.offset_bottom = _toast.offset_top + 32
	_toast.show()
	_toast_timer.start(3.0)


func _set_stats(open: bool) -> void:
	if not open:
		_stats_panel.dismiss()
		return
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _door_strike_pending \
			or _escape_animating or _npc_help_rushing or not _hud.is_visible_in_tree() \
			or _atlas_view.visible or _inventory_panel.is_open() or _resident_menu.visible \
			or _object_view.object != null or _npc_side_menu.visible:
		return
	_stop_rest()
	_stop_walking()
	_cancel_route()
	var world := _turns.world
	var expedition := "Код экспедиции %d" % world.seed_value if _preview_biome < 0 else ""
	if world.global_map != null:
		expedition += "  ·  X%d Y%d Z%d" % [world.coordinates.x, world.coordinates.y, world.coordinates.z]
	_stats_panel.present(world.player, expedition)
	_dungeon_view.set_input_enabled(false)
	_refresh_walk_buttons()
	_field_footer.hide()
	_context.hide()


func _restore_field_after_stats() -> void:
	if _turns == null:
		return
	var ready := _hud.is_visible_in_tree() and _turns.phase == TurnSystem.Phase.PLAYER
	var can_move := ready and not _inventory_panel.is_open() and not _door_strike_pending
	_dungeon_view.set_input_enabled(can_move)
	_refresh_walk_buttons()
	_field_footer.visible = ready and not _inventory_panel.is_open()
	_context.visible = ready and not _npc_help_panel.visible and (_door_actions.visible or _npc_join_button.visible)
	_queue_save()


static func _overlay_button(caption: String, height: int, font_size: int = 15, accent: bool = false) -> Button:
	var button := DungeonStyle.button(caption, height, font_size)
	button.custom_minimum_size.x = 44
	Engraving.hud_button(button, false, accent, font_size)
	return button


static func _field_resource(row: HBoxContainer, id: String, tone: Color, hint: String) -> Label:
	var unit := HBoxContainer.new()
	unit.mouse_filter = MOUSE_FILTER_IGNORE
	unit.add_theme_constant_override("separation", 3)
	unit.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(unit)
	var pic := Engraving.concept_picture(id, Vector2(13, 13))
	pic.size_flags_vertical = SIZE_SHRINK_CENTER
	unit.add_child(pic)
	var result := Engraving.label("", 11, tone)
	result.tooltip_text = hint
	unit.add_child(result)
	return result


static func _field_action_button(id: String, icon: Texture2D, caption: String, accent := false) -> Button:
	var button := _overlay_button("", 48, 15, accent)
	button.name = id
	button.custom_minimum_size.x = 44
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.icon = icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 22)
	button.add_theme_color_override("icon_disabled_color", Color("#ffffff72"))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var panel := button.get_theme_stylebox(state).duplicate() as StyleBox
		panel.set_content_margin(SIDE_BOTTOM, 17)
		panel.set_content_margin(SIDE_TOP, 3)
		button.add_theme_stylebox_override(state, panel)
	var legend := Engraving.label({"Stop": "Стоп", "Wait": "Ждать", "Rest": "Отдых",
		"Meditate": "Медитация", "FieldBackpack": "Рюкзак"}.get(id, ""), 9, Engraving.MUTED)
	legend.name = "Legend"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_child(legend)
	legend.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	legend.offset_top = -17
	legend.offset_bottom = -3
	button.tooltip_text = caption
	button.accessibility_name = caption
	return button


func _start_preview(biome: int) -> void:
	_set_stats(false)
	_toast.hide()
	_reset_route_motion()
	_preview_biome = biome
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
	_reset_route_motion()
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


func _nearby_door() -> DungeonDoor:
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _object_view.object != null or _atlas_view.visible:
		return null
	var world := _turns.world
	var open_door: DungeonDoor
	for facing: Vector2i in DungeonMap.DIRECTIONS:
		var candidate: DungeonDoor = world.map.doors.get(world.player.cell + facing)
		if candidate == null or candidate.state == DungeonDoor.State.BROKEN:
			continue
		if not candidate.passable():
			return candidate
		if open_door == null:
			open_door = candidate
	return open_door


func _use_door(break_it: bool) -> void:
	if _door_strike_pending or _turns == null:
		return
	if not break_it and _turns.can_cross_broken_gateway():
		_cross_current_gate()
		return
	var door := _nearby_door()
	if door == null or (door.state == DungeonDoor.State.LOCKED and not break_it):
		return
	var action := DungeonDoor.Action.BREAK if break_it else (
		DungeonDoor.Action.OPEN if door.state == DungeonDoor.State.CLOSED else DungeonDoor.Action.CLOSE)
	var approach := _turns.world.player.cell
	if break_it:
		_reset_route_motion()
	else:
		_cancel_route()
	if not _turns.act_on_door(door.cell, action, Time.get_ticks_msec()):
		_show_toast("Проём занят." if action == DungeonDoor.Action.CLOSE else "Не удалось изменить дверь.")
		return
	var notes := {DungeonDoor.Action.OPEN: "Дверь открыта.", DungeonDoor.Action.CLOSE: "Дверь закрыта.",
		DungeonDoor.Action.BREAK: "Дверь выломана. Закрыть её больше нельзя."}
	_feedback = notes[action]
	_door_strike_pending = break_it and _dungeon_view.can_animate_door_strike(_turns.world.map, door.cell)
	_refresh(approach if _door_strike_pending else ExplorationMap.INVALID)
	_show_toast(_feedback)
	_queue_save()


func _finish_door_strike() -> void:
	if not _door_strike_pending:
		return
	_door_strike_pending = false
	if _turns != null and _turns.phase == TurnSystem.Phase.COMBAT and _turns.combat != null and _turns.combat.quick \
			and _turns.combat.trial != null:
		# The timer must not count the charge while the keypad is hidden.
		_turns.combat.trial.started_ms = Time.get_ticks_msec()
	_refresh()


func _cross_current_gate() -> void:
	if _turns == null or _door_strike_pending or _atlas_view.visible or _object_view.object != null:
		return
	var origin := _turns.world.coordinates
	_cancel_route()
	if _turns.cross_broken_gateway():
		_feedback = _arrival_text(origin)
		_refresh()
		_show_toast(_feedback)
		_queue_save()


func _toggle_rest() -> void:
	if _turns == null or _escape_animating or _door_strike_pending or _preview_biome >= 0 \
			or _menu.visible or not _rest_button.is_visible_in_tree():
		return
	if _turns.resting:
		_stop_rest()
		return
	_cancel_route()
	match _turns.begin_rest():
		TurnSystem.Rest.CONTINUES:
			# Let the smaller lit circle settle, even if a single turn heals the deficit.
			_rest_clock = REST_START_SECONDS
			_refresh()
			_show_toast("Отдых · обзор ограничен")
		TurnSystem.Rest.DANGER:
			_show_toast("Не до отдыха: рядом враг.")
		TurnSystem.Rest.SAFE_LIMIT:
			if _turns.world.player.wound_hp > 0:
				_show_toast("Больше отдых не вылечит. Нужна аптечка.")
			else:
				_show_toast("Здоровье уже полное. Отдых не начался.")


func _stop_rest() -> void:
	if _turns != null and _turns.resting:
		_turns.stop_rest()
		_rest_clock = 0.0
		_refresh()
		_show_toast("")


func _rest_feedback() -> void:
	_show_toast("Восстановлено всё доступное здоровье. Нужна аптечка." if _turns.world.player.wound_hp > 0 else "Здоровье полностью восстановлено.")


func _advance_rest(delta: float) -> void:
	_rest_clock -= delta
	if _rest_clock > 0.0:
		return
	_rest_clock = REST_STEP_SECONDS
	var result := _turns.rest_turn(Time.get_ticks_msec())
	_refresh()
	if result == TurnSystem.Rest.DANGER:
		_show_toast("Отдых прерван: рядом враг.")
	elif result == TurnSystem.Rest.SAFE_LIMIT:
		_rest_feedback()
	_queue_save()


func _pick_up_kit() -> void:
	if _turns == null or _preview_biome >= 0 or _door_strike_pending or _escape_animating:
		return
	var world := _turns.world
	var cell := world.map.nearby_medkit(world.player.cell)
	if cell == WorldState.NO_EXIT:
		return
	if not world.player.inventory.can_add("medkit"):
		_show_toast("В рюкзаке нет места для аптечки.")
		return
	_stop_walking()
	if _turns.collect_medkit(cell, Time.get_ticks_msec()):
		_refresh()
		_show_toast("Аптечка убрана в рюкзак.")
		_queue_save()


func _inventory_item(id: String, count: int, put_on: bool = false) -> Dictionary:
	var item: Dictionary = FieldInventory.CATALOG[id].duplicate()
	item["id"] = id
	item["count"] = count
	item["enabled"] = true
	if id == "medkit":
		var player := _turns.world.player
		var restore := player.max_hp - player.hp
		item["description"] = "Восстанавливает %d ОЗ и снимает все тяжёлые ранения." % restore \
			if restore > 0 else "Здоровье полное. Аптечка снимает тяжёлые ранения и восстанавливает все ОЗ."
		item["action"] = "use"
		item["action_label"] = "Использовать"
		item["enabled"] = restore > 0 or player.wound_hp > 0
	else:
		item["action"] = "unequip" if put_on else "equip"
		item["action_label"] = "Снять" if put_on else "Надеть"
	return item


func _inventory_rows() -> Array:
	var result := []
	for id: String in _turns.world.player.inventory.bag:
		result.append(_inventory_item(id, _turns.world.player.inventory.bag[id]))
	return result


func _inventory_equipped() -> Dictionary:
	var result := {}
	var equipped := _turns.world.player.inventory.equipped
	for slot: String in equipped:
		result[slot] = _inventory_item(equipped[slot], 1, true)
	return result


func _open_inventory() -> void:
	if _turns == null or _preview_biome >= 0 or _turns.phase != TurnSystem.Phase.PLAYER \
			or _door_strike_pending or _escape_animating or _menu.visible or not _game.visible \
			or _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible or _object_view.object != null \
			or _atlas_view.visible or _inventory_panel.is_open():
		return
	_stop_rest()
	_stop_walking()
	_set_stats(false)
	_dungeon_view.set_input_enabled(false)
	_toast.hide()
	_inventory_panel.present(_inventory_rows(), _inventory_equipped())
	_field_footer.hide()


func _frame_inventory_window(top: float) -> void:
	if not _combat_inventory_open:
		_dungeon_view.frame_inventory_window(top)


func _open_combat_inventory() -> void:
	if _turns == null or _inventory_panel.is_open() or _door_strike_pending:
		return
	if _professor_arena.visible:
		if not _professor_arena.pause_for_combat_inventory():
			return
	elif not _battle.visible or _turns.combat == null or not _turns.combat.can_open_combat_inventory():
		return
	_combat_inventory_open = true
	_inventory_field_index = _inventory_panel.get_index()
	move_child(_inventory_panel, -1) # Last for pointer input; explicit canvas order for arena rigs.
	_inventory_panel.z_index = COMBAT_INVENTORY_Z
	_inventory_panel.present(_combat_inventory_rows(), {}, "bag", true)


func _combat_inventory_rows() -> Array:
	var result := _inventory_rows()
	var duel := _professor_arena._duel if _professor_arena.visible else null
	var player := _turns.world.player
	var restore := duel.player_hp_max - duel.player_hp if duel != null else player.max_hp - player.hp
	var ready := duel.can_use_combat_medkit() if duel != null else _turns.combat.can_use_combat_medkit()
	for item: Dictionary in result:
		if item["id"] == "medkit":
			item["enabled"] = ready
			item["description"] = "Лечит %d ОЗ и снимает тяжёлые раны. Тратит ход." % restore \
				if item["enabled"] else "Здоровье полное. Аптечка сейчас не нужна."
		else:
			item["enabled"] = false
			item.erase("action")
			item["description"] = "Снаряжение можно менять только вне боя."
	return result


func _close_inventory() -> void:
	if _inventory_panel.is_open():
		_inventory_panel.dismiss() # The closed signal finishes teardown once.
		return
	if _combat_inventory_open:
		_combat_inventory_open = false
		move_child(_inventory_panel, _inventory_field_index)
		_inventory_panel.z_index = 0
		_professor_arena.resume_from_combat_inventory()
		return
	_dungeon_view.frame_inventory_window(0.0)
	_refresh()


func _inventory_action(id: String, action: String) -> void:
	if not _inventory_panel.is_open() or _turns == null:
		return
	if _combat_inventory_open:
		if id != "medkit" or action != "use":
			return
		if _professor_arena.visible:
			if _professor_arena.confirm_combat_medkit():
				_medkit_sound.play()
				_close_inventory()
		else:
			var round_result := _turns.use_numeric_combat_medkit()
			if round_result != null:
				_medkit_sound.play()
				_close_inventory()
				_feedback = _round_description(round_result)
				if round_result.wound_added > 0:
					_field_wound.play()
				_refresh()
		return
	if _turns.phase != TurnSystem.Phase.PLAYER:
		return
	var changed := false
	var now := Time.get_ticks_msec()
	if action == "use" and id == "medkit":
		changed = _turns.use_carried_medkit(now)
		if changed:
			_medkit_sound.play()
	elif action in ["equip", "unequip"]:
		changed = _turns.change_equipment(id, action == "equip", now)
	if not changed:
		return
	if _turns.phase != TurnSystem.Phase.PLAYER:
		_inventory_panel.dismiss()
		_dungeon_view.frame_inventory_window(0.0)
	else:
		_inventory_panel.update_state(_inventory_rows(), _inventory_equipped())
	_refresh()
	_queue_save()


func _use_field_medkit(cell: Vector2i) -> void:
	if _turns == null or _preview_biome >= 0 or _door_strike_pending or _escape_animating:
		return
	_cancel_route()
	_stop_rest()
	if _turns.use_medkit(cell, Time.get_ticks_msec()):
		_medkit_sound.play()
		_refresh()
		_show_toast("Аптечка: здоровье восстановлено, ранения зажили.")
		_queue_save()
	elif _turns.world.player.hp >= _turns.world.player.max_hp:
		_show_toast("Здоровье полное. Аптечка осталась на месте.")


func _wait_turn() -> void:
	if _escape_animating:
		return
	if _door_strike_pending or _turns == null or _preview_biome >= 0 or _menu.visible \
			or not _wait_button.is_visible_in_tree() or _stop_pointer_held:
		return
	_stop_rest()
	_cancel_route()
	if _turns.wait_turn(Time.get_ticks_msec()):
		_feedback = ""
		_refresh()
		_queue_save()


func _open_nearby_object() -> void:
	if _door_strike_pending or _turns == null:
		return
	_stop_rest()
	var kit := _turns.world.map.nearby_medkit(_turns.world.player.cell)
	if kit != WorldState.NO_EXIT and _preview_biome < 0:
		_use_field_medkit(kit)
		return
	var target := _nearby_object()
	if target == null:
		return
	_cancel_route()
	_dungeon_view.set_input_enabled(false)
	_object_view.present(target, _dungeon_view.object_texture(target))
	_game.hide()


func _open_knowledge_practice(studying: bool) -> void:
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or _practice_view.visible:
		return
	if studying and (_object_view.object == null or _object_view.object.kind not in [FieldObject.HOME_BOOKSHELF, FieldObject.HOME_DESK]):
		return
	if not studying and (not _meditate_button.is_visible_in_tree() or _meditate_button.disabled or _stats_panel.visible or _inventory_panel.is_open()):
		return
	var world := _turns.world
	if world.meditation_blocked():
		if studying:
			_object_view._description.text = "Сначала оторвитесь от противников."
		else:
			_show_toast("Слишком близко враги. Найдите тихое место.")
		return
	_stop_rest()
	_stop_walking()
	_cancel_route()
	_dungeon_view.set_input_enabled(false)
	_object_view.hide()
	_game.hide()
	_practice_view.present(world.player, studying, world.seed_value)


func _close_knowledge_practice() -> void:
	if _object_view.object != null:
		_object_view.show()
	else:
		_refresh()


func _close_object() -> void:
	if _object_view.object == null:
		return
	_object_view.dismiss()
	_refresh()


func _offer_npc_join() -> void:
	if _turns == null or _inventory_panel.is_open() or _stats_panel.visible or _door_strike_pending:
		return
	if not _turns.can_join_npc_battle():
		return
	var battle: NpcBattle = _turns.world.map.npc_battle
	var sides: Array[int] = battle.joinable_sides()
	if sides.is_empty():
		return
	_stop_rest()
	_cancel_route()
	if sides.size() == 1:
		_commit_npc_join(sides[0])
		return
	_npc_side_menu.clear()
	for side in sides:
		_npc_side_menu.add_item(battle.side_label(side), side)
	var anchor := _npc_join_button.get_screen_position()
	# PopupMenu occupies only this short choice; the battle clock uses turns.
	_npc_side_menu.popup(Rect2i(Vector2i(anchor) - Vector2i(0, 94), Vector2i(maxi(184, int(_npc_join_button.size.x)), 85)))


func _commit_npc_join(side: int) -> void:
	if _turns == null or not _turns.join_npc_battle(Time.get_ticks_msec(), side):
		return
	_dismiss_npc_help()
	_npc_side_menu.hide()
	_set_stats(false)
	_reset_route_motion()
	_dungeon_view.focus_on(_turns.world.player.cell)
	_refresh()


func _mentor_in_npc_battle() -> bool:
	if _turns == null:
		return false
	var map := _turns.world.map
	var battle: NpcBattle = map.npc_battle
	if battle == null or not battle.is_active():
		return false
	for ally in battle.allies:
		if ally.hp > 0 and ally.cell == map.mentor_cell:
			return true
	return false


func _professor_shortcut() -> void:
	if _turns != null and _turns.world.map.mentor_hostile:
		_show_resident_menu(_turns.world.map.mentor_cell)
	else:
		_open_professor()


func _show_resident_menu(cell: Vector2i) -> void:
	if _turns == null or _door_strike_pending or _escape_animating or _field_impact_playing \
			or _atlas_view.visible or _object_view.object != null or _inventory_panel.is_open():
		return
	var actions := _turns.resident_context(cell)
	if actions.is_empty():
		return
	_stop_rest()
	_stop_walking()
	_reset_route_motion()
	_set_stats(false)
	_field_footer.hide()
	_dungeon_view.set_input_enabled(false)
	_resident_menu_cell = cell
	_resident_menu.show_context(actions["title"], actions["hostile"], actions["can_swap"])


func _dismiss_resident_menu() -> void:
	_resident_menu_cell = ExplorationMap.INVALID
	_resident_menu.hide()
	_refresh()


func _resident_action(kind: StringName) -> void:
	if not _resident_menu.visible or _turns == null:
		return
	var cell := _resident_menu_cell
	_resident_menu_cell = ExplorationMap.INVALID
	_resident_menu.hide()
	var context := _turns.resident_context(cell)
	if context.is_empty():
		_refresh()
		return
	match kind:
		&"talk":
			if context.has("role"):
				_game.hide()
				_outpost_dialogue.present(context["role"], context["variant"], context["title"])
			else:
				_open_professor()
		&"swap":
			if _turns.swap_resident(cell, Time.get_ticks_msec()):
				_refresh()
				_queue_save()
			else:
				_refresh()
				_show_toast("Здесь нельзя поменяться местами.")
		&"attack":
			if _turns.attack_resident(cell):
				# Combat resumes from the field if Android closes the app
				# mid-duel, but a confirmed betrayal is not rolled back.
				_persist_run(true)
			_refresh()


func _open_professor() -> void:
	if _turns == null or _turns.world.map.mentor_hostile \
			or _turns.resident_context(_turns.world.map.mentor_cell).is_empty() \
			or _door_strike_pending or _atlas_view.visible or _object_view.object != null:
		return
	_stop_rest()
	_reset_route_motion()
	_dungeon_view.focus_on(_turns.world.player.cell)
	_dungeon_view.set_input_enabled(false)
	_game.hide()
	_professor_dialogue.present()


func _start_professor_duel() -> void:
	if not _professor_dialogue.visible or _turns == null:
		return
	_professor_dialogue.hide()
	var mentor := FieldEncounter.mentor_snapshot(_turns.world.map, true)
	var duel := ProfessorDuel.new(_turns.world.player, _turns.world.seed_value ^ 0x4ab6081, 1, 2, 1, mentor)
	_professor_arena.present(duel)


func _close_professor_overlay() -> void:
	if _professor_arena.visible:
		_professor_arena._leave()
	elif _outpost_dialogue.visible:
		_outpost_dialogue.dismiss()
	elif _professor_dialogue.visible:
		_professor_dialogue.dismiss()


func _professor_return() -> void:
	_professor_arena.hide()
	_professor_dialogue.hide()
	if _turns != null and _turns.resident_duel != null:
		_turns.finish_resident_duel(Time.get_ticks_msec())
		_refresh()
		_queue_save()
		return
	if _turns != null and _turns.skeleton_duel != null:
		var group := _turns.skeleton_duel.is_group()
		var gained := _turns.finish_skeleton_duel(Time.get_ticks_msec())
		_feedback = (("Противники повержены" if group else "Противник повержен") + " · +%d опыта" % gained) if gained > 0 else ""
		_refresh()
		_show_toast(_feedback)
		_queue_save()
		return
	_refresh()


func _open_atlas() -> void:
	if _field_impact_playing:
		return
	if _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible or _door_strike_pending or _turns == null or _turns.world.global_map == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	if _object_view.object != null or _atlas_view.visible:
		return
	_stop_rest()
	var was_moving := _route_active or _dungeon_view.hero_is_tweening()
	_reset_route_motion()
	if was_moving:
		_dungeon_view.focus_on(_turns.world.player.cell)
	_dungeon_view.set_input_enabled(false)
	_atlas_view.present(_turns.world)
	_game.hide()


func _close_atlas() -> void:
	_atlas_view.dismiss()
	_refresh()


func _return_to_menu() -> void:
	var from_showcase := _preview_biome >= 0
	_restore_wait_after_stop()
	_inventory_panel.dismiss()
	_dungeon_view.frame_inventory_window(0.0)
	_stop_rest()
	_persist_run()
	_save_timer.stop()
	_atlas_view.dismiss()
	_set_stats(false)
	_toast.hide()
	_reset_route_motion()
	_object_view.dismiss()
	_practice_view.close()
	_resident_menu.hide()
	_resident_menu_cell = ExplorationMap.INVALID
	_professor_dialogue.hide()
	_outpost_dialogue.hide()
	_professor_arena.hide()
	_dungeon_view.set_input_enabled(false)
	_battle.dismiss()
	_game.hide()
	_turns = null
	_show_menu_page(2 if from_showcase else 0)
	_menu.show()


func _cancel_route() -> void:
	# The current logical turn is already committed. Let that sprite reach its
	# tile, but never execute any more queued steps after an interruption.
	_path.clear()
	_route_attack_target = null
	_route_resident = null
	_route_mentor = false
	_pending_manual = Vector2i.ZERO
	_dungeon_view.mark_destination(ExplorationMap.INVALID)


func _refresh_walk_buttons() -> void:
	var field_ready := _turns != null and _turns.phase == TurnSystem.Phase.PLAYER \
		and not _stats_panel.visible and not _door_strike_pending and not _escape_animating
	var expedition_ready := field_ready and _preview_biome < 0
	var moving := _route_active or not _path.is_empty() or _tracking_resident()
	_stop_button.disabled = not field_ready or not moving
	_wait_button.disabled = not expedition_ready or moving or _stop_pointer_held
	_rest_button.disabled = not expedition_ready
	_inventory_button.disabled = not expedition_ready
	_meditate_button.disabled = not expedition_ready or (_turns != null and _turns.resting)
	var rest_icon := WAKE_ICON if _turns != null and _turns.resting else REST_ICON
	if _rest_button.icon != rest_icon:
		_rest_button.icon = rest_icon
		(_rest_button.get_node("Legend") as Label).text = "Проснуться" if rest_icon == WAKE_ICON else "Отдых"
		_rest_button.tooltip_text = "Прервать отдых (R)" if rest_icon == WAKE_ICON else "Отдых · восстановить здоровье (R)"
		_rest_button.accessibility_name = _rest_button.tooltip_text


func _stop_button_pressed() -> void:
	# Keep Wait disabled through release even when touch is mirrored as mouse
	# input. The Stop slot also stays registered with the map's exclusion list.
	_stop_pointer_held = true
	_wait_button.disabled = true
	_field_action_long = null
	_field_action_held = _stop_button
	_field_action_timer.start(0.55)
	_stop_walking()


func _input(event: InputEvent) -> void:
	if not _stop_pointer_held:
		return
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) \
			or (event is InputEventScreenTouch and not event.pressed):
		_restore_wait_after_stop.call_deferred()


func _restore_wait_after_stop() -> void:
	_stop_pointer_held = false
	if _field_action_held == _stop_button:
		_field_action_timer.stop()
		_field_action_held = null
	_refresh_walk_buttons()


func _stop_walking() -> void:
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER or (not _route_active and _path.is_empty() and not _tracking_resident()):
		return
	_cancel_route()
	if _route_active:
		# The tile and its world turn are already committed. Align the sprite
		# to that tile immediately, without advancing another world turn.
		_dungeon_view.render_hero_route(_segment_end)
		_route_active = false
		_dungeon_view.set_hero_route_rendering(false)
	_refresh_walk_buttons()


func _reset_route_motion() -> void:
	_cancel_route()
	_door_strike_pending = false
	_route_active = false
	_dungeon_view.set_hero_route_rendering(false)


func _route_to(cell: Vector2i) -> void:
	if _escape_animating or _resident_menu.visible:
		return
	if _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible or _door_strike_pending or _atlas_view.visible or _object_view.object != null or _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	var world := _turns.world
	if world.global_map != null and not world.explored_cells().has(cell):
		return
	_stop_rest()
	_cancel_route()
	var active_battle: NpcBattle = world.map.npc_battle
	var occupant := world.enemy_at(cell)
	var seen_battle := active_battle != null and active_battle.is_active() and _route_can_see(world, cell)
	if seen_battle:
		var combatant := (occupant != null and active_battle.locks(occupant)) or (
			cell == world.map.mentor_cell and _mentor_in_npc_battle())
		if combatant and _turns.can_join_npc_battle():
			_offer_npc_join()
			return
		elif combatant:
			_show_toast("Здесь идёт бой. Подойдите ближе.")
			return
	if world.map.medkits.has(cell) and (world.player.cell == cell or DungeonMap.DIRECTIONS.has(cell - world.player.cell)):
		_use_field_medkit(cell)
		return
	if cell == world.player.cell and _turns.can_cross_broken_gateway():
		_cross_current_gate()
		return
	var door: DungeonDoor = world.map.doors.get(cell)
	if cell == world.map.mentor_cell or (occupant != null and not occupant.outpost_role.is_empty()):
		if not _route_can_see(world, cell):
			return
		if not _turns.resident_context(cell).is_empty():
			_show_resident_menu(cell)
			return
		var mentor := cell == world.map.mentor_cell
		_path = ExplorationMap.resident_route(world, cell, mentor)
		if not _path.is_empty():
			if mentor and not world.map.mentor_hostile:
				_route_mentor = true
			elif occupant != null and occupant.neutral:
				_route_resident = occupant
	elif door != null and not door.passable():
		if (world.player.cell - cell).abs().x + (world.player.cell - cell).abs().y == 1:
			return
		for side: Vector2i in DungeonMap.DIRECTIONS:
			var candidate := cell + side
			# Do not route into another district while approaching a closed gate.
			if world.map.portals.has(candidate):
				continue
			var approach := ExplorationMap.charted_route(world, candidate)
			if not approach.is_empty() and (_path.is_empty() or approach.size() < _path.size()):
				_path = approach
	else:
		_path = ExplorationMap.charted_route(world, cell)
		if _route_can_see(world, cell):
			_route_attack_target = world.enemy_at(cell)
	if _path.is_empty():
		return
	_dungeon_view.mark_destination(_path.back())
	_route_first = not _route_active or _segment_brakes
	if not _route_active and not _dungeon_view.hero_is_tweening():
		_step_route()
	_refresh_walk_buttons()


func _tracking_resident() -> bool:
	return _route_mentor or _route_resident != null


func _refresh_resident_route() -> bool:
	var world := _turns.world
	var cell := ExplorationMap.INVALID
	if _route_mentor and world.map.mentor_battle_hp != 0 and not world.map.mentor_hostile \
			and not _mentor_in_npc_battle():
		cell = world.map.mentor_cell
	elif _route_resident != null and _route_resident.hp > 0 and _route_resident.neutral \
			and world.enemies.has(_route_resident) \
			and (world.map.npc_battle == null or not world.map.npc_battle.locks(_route_resident)):
		cell = _route_resident.cell
	if cell == ExplorationMap.INVALID or not _route_can_see(world, cell):
		_cancel_route()
		_show_toast("Путник потерял собеседника из виду.")
		return false
	if not _turns.resident_context(cell).is_empty():
		_show_resident_menu(cell)
		return false
	_path = ExplorationMap.resident_route(world, cell, _route_mentor)
	if _path.is_empty():
		_cancel_route()
		_show_toast("Не получается подойти к собеседнику.")
		return false
	_dungeon_view.mark_destination(_path.back())
	return true


func _step_route() -> void:
	if _route_active or _dungeon_view.hero_is_tweening():
		return
	if _object_view.object != null or _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		_cancel_route()
		return
	if _tracking_resident() and not _refresh_resident_route():
		return
	if _path.is_empty():
		_cancel_route()
		return
	var world := _turns.world
	var map := world.map
	var target: Vector2i = _path.pop_front()
	var direction := target - world.player.cell
	var blocker := world.enemy_at(target)
	if blocker != null and (not _path.is_empty() or blocker != _route_attack_target or not _route_can_see(world, target)):
		_cancel_route()
		if _route_can_see(world, target):
			_show_toast("Проход занят." if blocker.neutral else "Враг впереди. Путник остановился.")
		return
	if not map.can_step(world.player.cell, target, world.traversal_occupancy(), true):
		_cancel_route()
		return
	var watch_for_ambush := not _path.is_empty() or _tracking_resident()
	var before := _route_visible_enemies(world) if watch_for_ambush else {}
	_segment_start = _dungeon_view.hero_visual_position()
	_segment_accelerates = _route_first
	_route_first = false
	_dungeon_view.set_hero_route_rendering(true)
	_move(direction)
	if _field_impact_playing:
		return
	if world.map != map or world.player.cell != target:
		# A combat action may start without moving, or stairs rebuild the view.
		_reset_route_motion()
		return
	if _turns.phase != TurnSystem.Phase.PLAYER:
		_cancel_route()
	elif watch_for_ambush:
		for threat: Variant in _route_visible_enemies(world, true):
			if not before.has(threat):
				_cancel_route()
				_show_toast("Враг впереди. Путник остановился.")
				break
	_segment_end = _dungeon_view._tile_position(target)
	_segment_brakes = _path.is_empty()
	_segment_duration = ROUTE_CELL_SECONDS * Vector2(direction).length() / _route_speed_area(_segment_accelerates, _segment_brakes)
	_segment_elapsed = 0.0
	_route_active = true


func _route_can_see(world: WorldState, cell: Vector2i) -> bool:
	return world.global_map == null or world.visible_cells().has(cell)


func _route_visible_enemies(world: WorldState, include_steps := false) -> Dictionary:
	var spotted := {}
	if world.map.mentor_hostile and world.map.mentor_battle_hp != 0 and world.map.is_floor(world.map.mentor_cell):
		if _route_can_see(world, world.map.mentor_cell) or (include_steps and world.map.mentor_step_path.any(
				func(step: Vector2i) -> bool: return _route_can_see(world, step))):
			spotted[&"hostile_resident"] = true
	for enemy: EnemyState in world.enemies:
		if enemy.hp <= 0 or enemy.neutral:
			continue
		for tile in enemy.occupied_cells():
			if _route_can_see(world, tile):
				spotted[enemy] = true
				break
		if include_steps and not spotted.has(enemy):
			for step: Vector2i in enemy.field_step_path:
				for tile in enemy.occupied_cells(step):
					if _route_can_see(world, tile):
						spotted[enemy] = true
						break
				if spotted.has(enemy):
					break
	return spotted


func _process(delta: float) -> void:
	if _practice_view != null and _practice_view.visible:
		return
	if _inventory_panel != null and _inventory_panel.is_open():
		return
	if _turns != null and _turns.resting:
		_advance_rest(delta)
		return
	if not _escape_animating and (_turns == null or _turns.phase != TurnSystem.Phase.STANDOFF):
		_advance_route(delta)
		_refresh_walk_buttons()


func _advance_route(delta: float) -> void:
	var remaining := delta
	while true:
		if not _route_active:
			if _dungeon_view.hero_is_tweening():
				return
			if _path.is_empty() and not _tracking_resident():
				if _pending_manual != Vector2i.ZERO:
					var direction := _pending_manual
					_pending_manual = Vector2i.ZERO
					_move(direction)
				return
			_step_route()
			if not _route_active:
				return
		var used := minf(remaining, _segment_duration - _segment_elapsed)
		_segment_elapsed += used
		remaining -= used
		var progress := _route_progress(_segment_elapsed / _segment_duration, _segment_accelerates, _segment_brakes)
		_dungeon_view.render_hero_route(_segment_start.lerp(_segment_end, progress))
		if _segment_elapsed < _segment_duration - 0.000001:
			return
		_dungeon_view.render_hero_route(_segment_end)
		_route_active = false
		_dungeon_view.set_hero_route_rendering(false)
		if _path.is_empty():
			_dungeon_view.mark_destination(ExplorationMap.INVALID)
		# Keep leftover frame time at a tile boundary instead of inserting a
		# pause. Corners go through the tile center without slowing down.


static func _route_speed_area(accelerate: bool, brake: bool) -> float:
	return 1.0 - 0.5 * ROUTE_RAMP_FRACTION * (float(accelerate) + float(brake))


static func _route_progress(time: float, accelerate: bool, brake: bool) -> float:
	var t := clampf(time, 0.0, 1.0)
	var distance := t
	if accelerate:
		var ramp := minf(t, ROUTE_RAMP_FRACTION)
		distance -= ramp - ramp * ramp / (2.0 * ROUTE_RAMP_FRACTION)
	if brake and t > 1.0 - ROUTE_RAMP_FRACTION:
		var ramp := t - (1.0 - ROUTE_RAMP_FRACTION)
		distance -= ramp * ramp / (2.0 * ROUTE_RAMP_FRACTION)
	return clampf(distance / _route_speed_area(accelerate, brake), 0.0, 1.0)


func _request_start() -> void:
	if WorldState.has_saved_expedition(_save_path):
		_new_confirmation.popup_centered()
	else:
		_start()


func _start(global_expedition := true) -> void:
	_set_stats(false)
	_toast.hide()
	var code: String = _seed_input.text.strip_edges()
	if not code.is_empty() and (not code.is_valid_int() or code.to_int() < -2147483648 or code.to_int() > 2147483647):
		_menu_summary.text = "Введите целое число от −2 147 483 648 до 2 147 483 647."
		return
	var run_seed: int = randi_range(0, 2147483647) if code.is_empty() else code.to_int()
	var world := WorldState.new(run_seed, BALANCE, DUNGEON, SKELETON, ELITE, true, global_expedition)
	_begin_world(world, 0)
	if global_expedition:
		_persist_run()


func _resume_run() -> void:
	var data := WorldState.load_expedition(BALANCE, DUNGEON, SKELETON, ELITE, _save_path)
	if data.is_empty():
		_menu_summary.text = "Не удалось прочитать сохранение экспедиции."
		return
	_begin_world(data["world"], int(data["turn_count"]))


func _begin_world(world: WorldState, count: int) -> void:
	_dismiss_npc_help()
	_set_stats(false)
	_toast.hide()
	_reset_route_motion()
	_preview_biome = -1
	_seed_input.release_focus()
	_seed_input.text = ""
	_turns = TurnSystem.new(world, ARITHMETIC, true, _enable_field_encounters)
	_turns.turn_count = count
	_feedback = ""
	_menu.hide()
	_refresh()


func _queue_save() -> void:
	if _turns != null and _turns.world.global_map != null and _turns.phase == TurnSystem.Phase.PLAYER:
		_save_timer.start(0.9)


func _persist_run(confirmed_resident_attack := false) -> void:
	if _turns == null or _turns.world.global_map == null:
		return
	var outpost_standoff := _turns.field_encounter != null and _turns.field_encounter.player_initiated \
		and not _turns.field_encounter.leader.outpost_role.is_empty()
	var outpost_duel := _turns.skeleton_duel != null and not _turns.skeleton_duel.enemy_state.outpost_role.is_empty()
	if _turns.phase != TurnSystem.Phase.PLAYER and not (confirmed_resident_attack \
			and (_turns.resident_duel != null or outpost_standoff or outpost_duel)):
		return
	var result := _turns.world.save_expedition(_turns.turn_count, _save_path)
	if result != OK:
		push_warning("Expedition save failed: %s" % error_string(result))
		if _game.visible:
			_show_toast("Не удалось сохранить экспедицию.")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		if is_node_ready():
			_stop_rest()
		_persist_run()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if _npc_help_rushing:
			return
		if _stats_panel.visible:
			_set_stats(false)
		elif _npc_help_panel.visible and _npc_help_panel.is_visible_in_tree():
			_decline_npc_help()
		elif _resident_menu.visible:
			_resident_menu.go_back()
		elif _inventory_panel.is_open():
			_close_inventory()
		elif _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible:
			_close_professor_overlay()
		elif _atlas_view.visible:
			_close_atlas()
		elif _practice_view.visible:
			_practice_view.close()
		elif _object_view.object != null:
			_close_object()
		elif _menu.visible:
			if not _menu_home.visible:
				_show_menu_page(0)
			else:
				get_tree().quit()
		elif _turns != null and _turns.phase == TurnSystem.Phase.PLAYER:
			_return_to_menu()


func _move(direction: Vector2i) -> void:
	if _escape_animating:
		return
	if _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible or _door_strike_pending or _object_view.object != null or _atlas_view.visible:
		return
	if _turns == null or _turns.phase != TurnSystem.Phase.PLAYER:
		return
	if _preview_biome >= 0:
		var target := _turns.world.player.cell + direction
		if _turns.world.map.can_step(_turns.world.player.cell, target):
			_turns.world.player.cell = target
			_feedback = "Лестница · выход отключён в режиме осмотра" if target == _turns.world.map.exit else ""
			_refresh()
			_show_toast(_feedback)
		return
	_stop_rest()
	var previous_floor: int = _turns.world.floor_number
	var previous_sector: Vector3i = _turns.world.coordinates
	if _turns.move(direction, Time.get_ticks_msec()):
		_feedback = ""
		if _turns.world.global_map != null and _turns.world.coordinates != previous_sector:
			_feedback = _arrival_text(previous_sector)
		elif _turns.world.floor_number != previous_floor:
			_feedback = "Вы спустились глубже и перевели дух."
		_refresh()
		_show_toast(_feedback)
		_queue_save()


func _choose(action: CombatSystem.Action) -> void:
	if _combat_inventory_open:
		return
	if _turns != null and _turns.phase == TurnSystem.Phase.COMBAT and _turns.combat != null and _turns.combat.choose(action, Time.get_ticks_msec()):
		if _turns.combat.immediate_action_pending():
			_answer("")
			return
		var labels: PackedStringArray = ["Обычная атака", "Мощная атака", "Защита"]
		_battle.present(_turns.combat, _turns.world.player, labels[action])


func _answer(input: String) -> void:
	if _door_strike_pending:
		return
	var previous_floor: int = _turns.world.floor_number
	var previous_sector: Vector3i = _turns.world.coordinates
	var result: CombatSystem.Round = _turns.answer(input, Time.get_ticks_msec())
	if result == null:
		return
	_feedback = _round_description(result)
	if result.wound_added > 0:
		_field_wound.play()
	if _turns.world.global_map != null and _turns.world.coordinates != previous_sector:
		_feedback += " " + _arrival_text(previous_sector)
	elif _turns.world.floor_number != previous_floor:
		_feedback += " Новый этаж."
	_refresh()
	_show_toast(_feedback)
	_queue_save()


func _arrival_text(from: Vector3i) -> String:
	var world := _turns.world
	var title: String = world.atlas_sector(world.coordinates).get("title", "")
	if world.coordinates.z > from.z:
		return "Спуск · " + title
	if world.coordinates.z < from.z:
		return "Подъём · " + title
	return "Вы вошли: " + title


func _round_description(result: CombatSystem.Round) -> String:
	var parts := PackedStringArray()
	match result.answer:
		MathEngine.Outcome.CORRECT:
			if result.medkit_restored > 0 or result.medkit_cured > 0:
				parts.append("Аптечка: +%d здоровья" % result.medkit_restored)
			elif result.damage_dealt > 0:
				parts.append("Урон врагу %d" % result.damage_dealt)
			elif result.attack_missed:
				parts.append("Вы промахнулись")
			else:
				parts.append("Вы защитились")
		MathEngine.Outcome.WRONG:
			parts.append("Неверный ответ")
		MathEngine.Outcome.TIMEOUT:
			parts.append("Время вышло")
	if result.damage_received > 0:
		parts.append("−%d здоровья" % result.damage_received)
	elif result.enemy_missed:
		parts.append("Вы увернулись")
	if result.stamina_restored > 0:
		parts.append("+%d выносливости" % result.stamina_restored)
	if result.wound_added > 0:
		parts.append("Тяжёлое ранение")
	if result.experience > 0:
		parts.append("+%d опыта" % result.experience)
	if result.levels > 0:
		parts.append("Новый уровень!")
	return " · ".join(parts)


func _show_field_standoff(encounter: FieldEncounter) -> void:
	if _presented_encounter == encounter:
		return
	_presented_encounter = encounter
	_reset_route_motion()
	_set_stats(false)
	_hud.hide()
	_toast.hide()
	_battle.dismiss()
	_game.show()
	_dungeon_view.set_input_enabled(false)
	_dungeon_view.draw_state(_turns.world, _turns.world.map.biome)
	_field_panel.present(encounter)
	await _dungeon_view.animate_field_encounter(encounter, _turns.world)
	if _turns == null or _turns.field_encounter != encounter:
		return
	if encounter.player_initiated:
		_field_accept()
	else:
		_field_panel.enable_choices(encounter)


func _finish_field_standoff(animated: bool) -> void:
	_presented_encounter = null
	_field_panel.dismiss()
	_dungeon_view.close_field_encounter(_turns.world.player.cell, animated)


func _field_accept() -> void:
	if _turns == null or not _turns.accept_field_combat():
		return
	_finish_field_standoff(false)
	_refresh()


func _field_flee() -> void:
	if _turns != null and _turns.begin_field_flee(Time.get_ticks_msec()):
		_field_panel.present_trial(_turns.field_encounter)


func _field_answer(input: String) -> void:
	if _turns == null:
		return
	var outcome := _turns.resolve_field_flee(input, Time.get_ticks_msec())
	if outcome < 0:
		return
	if outcome == 0:
		_finish_field_standoff(false)
		_refresh()
		return
	_escape_animating = true
	_finish_field_standoff(true)
	await _dungeon_view.animate_field_escape(_turns.escape_arrival)
	if _turns == null:
		_escape_animating = false
		return
	_turns.escape_arrival.clear()
	_escape_animating = false
	_feedback = "Вы вырвались. Выносливость %d/%d." % [_turns.world.player.field_stamina(), _turns.world.player.field_stamina_max()]
	_refresh()
	_show_toast(_feedback)
	_queue_save()


func _on_field_impact_landed(event: Dictionary) -> void:
	if _turns == null or event.get("victim", &"") != &"player":
		return
	var player := _turns.world.player
	var hp := int(event.get("hp_after", player.hp))
	_health_label.text = " " + HealthMeter.amount_text(hp, player.max_hp, player.recoverable_hp())
	_health.set_health(hp, player.max_hp, player.recoverable_hp())


func _animate_field_impacts(impacts: Array[Dictionary], world: WorldState) -> void:
	_field_impact_playing = true
	_escape_animating = true
	_reset_route_motion()
	_turns.stop_rest()
	_game.show()
	_dungeon_view.set_input_enabled(false)
	_dungeon_view.set_hero_route_rendering(true)
	_dungeon_view.draw_state(world, world.map.biome)
	for event in impacts:
		await _dungeon_view.play_body_impact(event)
	_dungeon_view.set_hero_route_rendering(false)
	_field_impact_playing = false
	_escape_animating = false
	_refresh()
	_queue_save()


func _refresh(striker_origin := ExplorationMap.INVALID) -> void:
	if _field_impact_playing or _turns == null or _practice_view.visible or _object_view.object != null or _atlas_view.visible \
			or _professor_dialogue.visible or _outpost_dialogue.visible or _professor_arena.visible or _resident_menu.visible:
		return
	var world: WorldState = _turns.world
	var player: PlayerState = world.player
	var impacts := _turns.take_field_impacts()
	if not impacts.is_empty():
		_animate_field_impacts(impacts, world)
		return
	if _turns.phase == TurnSystem.Phase.STANDOFF and not _door_strike_pending:
		_show_field_standoff(_turns.field_encounter)
		return
	if _turns.phase == TurnSystem.Phase.FINISHED:
		_save_timer.stop()
		if world.global_map != null:
			WorldState.clear_saved_expedition(_save_path)
			_resume_button.hide()
		_dungeon_view.set_input_enabled(false)
		_battle.dismiss()
		_game.hide()
		_show_menu_page(0)
		_menu_title.text = "Забег окончен"
		_menu_summary.text = "Этаж %d · Уровень %d · Ходов %d\nКод подземелья %d" % [
			world.floor_number, player.level, _turns.turn_count, world.seed_value
		]
		_menu.show()
		return
	if _turns.resident_duel != null:
		_battle.dismiss()
		if not _door_strike_pending:
			_reset_route_motion()
			_dungeon_view.set_input_enabled(false)
			_game.hide()
			_professor_arena.present(_turns.resident_duel,
				ProfessorArena.skeleton_backdrop(world.map, world.map.mentor_cell))
		return
	if _turns.skeleton_duel != null:
		_battle.dismiss()
		if not _door_strike_pending:
			_reset_route_motion()
			_dungeon_view.set_input_enabled(false)
			_game.hide()
			var encounter := _turns.skeleton_duel
			_professor_arena.present(encounter,
				ProfessorArena.skeleton_backdrop(world.map, encounter.enemy_state.cell))
		return
	var full_combat: bool = not _door_strike_pending and _turns.phase == TurnSystem.Phase.COMBAT and not _turns.combat.quick
	_game.visible = not full_combat
	_hud.visible = _turns.phase == TurnSystem.Phase.PLAYER
	if not _hud.visible:
		_set_stats(false)
	_dungeon_view.set_input_enabled(_turns.phase == TurnSystem.Phase.PLAYER and not _door_strike_pending and not _inventory_panel.is_open() and not _stats_panel.visible)
	if not full_combat:
		var shown_biome := maxi(world.map.biome, 0)
		_floor_label.text = ExplorationMap.NAMES[_preview_biome] if _preview_biome >= 0 else "Этаж %d · %s" % [world.floor_number, ExplorationMap.NAMES[shown_biome]]
		if world.global_map != null:
			_floor_label.text = "%s · глубина %d" % [ExplorationMap.NAMES[shown_biome], world.coordinates.z]
			_floor_label.tooltip_text = "X %d · Y %d · Z %d" % [world.coordinates.x, world.coordinates.y, world.coordinates.z]
			var district := str(OutpostDistricts.NAMES.get(world.map.district_at.get(player.cell, ""), ""))
			if not district.is_empty():
				_floor_label.text = district
				_floor_label.tooltip_text += "\n%s · %s" % [world.global_map.province_at(world.coordinates),
					OutpostDistricts.TYPES.get(world.map.district_type, "")]
		else:
			_floor_label.tooltip_text = ""
		_atlas_button.visible = world.global_map != null
		_room_bar.visible = _preview_biome >= 0
		_refresh_walk_buttons()
		if _preview_biome >= 0:
			var current_type: int = world.map.room_at.get(player.cell, -1)
			if current_type >= 0:
				# Every kind occurs exactly once in a showcase.
				_focus_room = world.map.room_types.find(current_type)
			var title := RoomCatalog.title(shown_biome, current_type)
			_room_label.text = "%02d/16  %s" % [_focus_room + 1, title if not title.is_empty() else "Коридор"]
		_health_label.text = HealthMeter.amount_text(player.hp, player.max_hp, player.recoverable_hp())
		_field_stamina_label.text = "%d/%d" % [player.field_stamina(), player.field_stamina_max()]
		_field_mana_label.text = "%d/%d" % [player.knowledge.energy(Knowledge.MATH, player.intellect), player.knowledge.capacity(Knowledge.MATH, player.intellect)]
		_health_label.tooltip_text = "Тяжёлые ранения: −%d к максимуму. Устраняет аптечка." % player.wound_hp if player.wound_hp > 0 else "Здоровье"
		_health.set_health(player.hp, player.max_hp, player.recoverable_hp())
		if _stats_panel.visible:
			_stats_panel.reload()
		_dungeon_view.draw_state(world, shown_biome, striker_origin)
		var adjacent := _nearby_object() if not _door_strike_pending else null
		var door := _nearby_door() if not _door_strike_pending else null
		var crossing := not _door_strike_pending and _turns.can_cross_broken_gateway()
		var kit := not _door_strike_pending and _preview_biome < 0 and world.map.nearby_medkit(player.cell) != WorldState.NO_EXIT
		_object_button.visible = (kit or adjacent != null) and not crossing and not _turns.resting
		_kit_pickup_button.visible = kit and not crossing and not _turns.resting
		_object_button.text = "Аптечка" if kit else "Осмотреть"
		_object_button.tooltip_text = "Использовать аптечку" if kit else adjacent.display_name() if adjacent != null else ""
		var mentor := _turns.phase == TurnSystem.Phase.PLAYER and world.near_mentor() and not _door_strike_pending and not _mentor_in_npc_battle()
		var joins_battle: bool = not _door_strike_pending and not _turns.resting and _turns.can_join_npc_battle()
		_sync_npc_help()
		_npc_join_button.visible = joins_battle and not _npc_help_panel.visible
		_professor_button.visible = mentor and not crossing and not joins_battle
		_professor_button.text = "В бой" if world.map.mentor_hostile else "Поговорить"
		_door_actions.visible = ((door != null or adjacent != null or crossing or (mentor and not joins_battle) or kit) and not _turns.resting) or _npc_join_button.visible
		_context.visible = (_door_actions.visible or joins_battle) and not _stats_panel.visible and not _npc_help_panel.visible
		_field_footer.visible = not _stats_panel.visible and not _inventory_panel.is_open()
		if crossing:
			_status.text = "Открытый проход в соседний сектор"
			_door_main_button.show()
			_door_main_button.text = "Пройти"
			_door_break_button.hide()
		elif door != null:
			var shut := not door.passable()
			var locked := door.state == DungeonDoor.State.LOCKED
			_status.text = "Дверь в соседний сектор" if world.map.portals.has(door.cell) else "Дверь"
			if locked:
				_status.text = "Дверь заперта"
			_door_main_button.visible = not locked
			_door_main_button.text = "Открыть" if shut else "Закрыть"
			_door_break_button.visible = shut
		else:
			_door_main_button.hide()
			_door_break_button.hide()
			var resident_label := "Жульбэн · враждебен" if world.map.mentor_hostile else "Профессор Жульбэн"
			_status.text = resident_label if mentor else "Полевая аптечка" if kit else adjacent.display_name() if adjacent != null else ""
		if joins_battle:
			_status.text = "Стычка рядом · ход %d" % maxi(1, world.map.npc_battle.elapsed_turns)
	if _turns.phase == TurnSystem.Phase.COMBAT and not _door_strike_pending:
		_battle.present(_turns.combat, player, _feedback)
	else:
		_battle.dismiss()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed:
		return
	if _resident_menu.visible:
		if key.keycode == KEY_ESCAPE:
			_resident_menu.go_back()
		get_viewport().set_input_as_handled()
		return
	if _inventory_panel.is_open():
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_I:
			_close_inventory()
		get_viewport().set_input_as_handled()
		return
	if _door_strike_pending or _escape_animating or (_turns != null and _turns.phase == TurnSystem.Phase.STANDOFF):
		get_viewport().set_input_as_handled()
		return
	if _professor_arena.visible or _professor_dialogue.visible or _outpost_dialogue.visible:
		if key.keycode == KEY_ESCAPE:
			_close_professor_overlay()
		elif _professor_arena.visible and key.physical_keycode == KEY_I and not key.echo:
			_open_combat_inventory()
		get_viewport().set_input_as_handled()
		return
	if _atlas_view.visible:
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_M:
			_close_atlas()
		get_viewport().set_input_as_handled()
		return
	if _practice_view.visible:
		if key.keycode == KEY_ESCAPE:
			_practice_view.close()
		get_viewport().set_input_as_handled()
		return
	if _object_view.object != null:
		if key.keycode == KEY_ESCAPE:
			_close_object()
		get_viewport().set_input_as_handled()
		return
	if _stats_panel.visible:
		if key.keycode == KEY_ESCAPE or (key.physical_keycode == KEY_C and not key.echo):
			_set_stats(false)
		get_viewport().set_input_as_handled()
		return
	if _menu.visible:
		if key.keycode == KEY_ESCAPE and not _menu_home.visible:
			_show_menu_page(0)
			get_viewport().set_input_as_handled()
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER] and not key.echo and not _menu_cases.visible:
			if _menu_setup.visible:
				_request_start()
			else:
				_show_menu_page(1)
			get_viewport().set_input_as_handled()
		return
	if _turns.phase == TurnSystem.Phase.COMBAT:
		if key.physical_keycode == KEY_I and not key.echo:
			_open_combat_inventory()
		else:
			_combat_key(key)
	elif key.physical_keycode == KEY_SPACE and not key.echo:
		_wait_turn()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_R and not key.echo:
		_toggle_rest()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and _turns.resting:
		_stop_rest()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_E and not key.echo and _npc_join_button.visible:
		_offer_npc_join()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_E and not key.echo and _turns.world.map.nearby_medkit(_turns.world.player.cell) != WorldState.NO_EXIT:
		_open_nearby_object()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_E and not key.echo and _turns.world.near_mentor():
		_show_resident_menu(_turns.world.map.mentor_cell)
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_E and not key.echo and (_nearby_door() != null or _turns.can_cross_broken_gateway()):
		_use_door(false)
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_I and not key.echo:
		_open_inventory()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_M and not key.echo:
		_open_atlas()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_T and not key.echo:
		_open_knowledge_practice(false)
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_C and not key.echo:
		_set_stats(true)
		get_viewport().set_input_as_handled()
	elif DIRECTIONS_BY_KEY.has(key.physical_keycode):
		_cancel_route()
		var direction: Vector2i = DIRECTIONS_BY_KEY[key.physical_keycode]
		if _route_active or _dungeon_view.hero_is_tweening():
			_pending_manual = direction
		else:
			_move(direction)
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
		if _turns.combat != null and _turns.combat.trial != null:
			_battle.append_digit(str(digit))
		elif digit in [1, 2, 3]:
			_choose(BattleView.ACTIONS[digit - 1])
	elif key.keycode == KEY_BACKSPACE:
		_battle.erase()
	elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_battle.confirm()
	get_viewport().set_input_as_handled()
