class_name ProfessorArena
extends Control
## Canvas for the voluntary sparring match at the Old Outpost.

signal closed
signal combat_inventory_requested

const PAPER := Color("#ede2cf")
const GOLD := Color("#e5be86")
const MUTED := Color("#c1b6a6")
const BLUE := Color("#99d3f0")
const EDGE := Color("#80613e")
const OPENING := "«Начинайте. Мне любопытно, где вы ошибётесь»."
const Engraving = preload("res://game/ui/engraved_arena_style.gd")
const BG := "res://assets/professor/arena_background.jpg"
enum SkeletonBackdrop { CORRIDOR, HALL, CRYPT }
const SKELETON_BACKDROPS := [
	"res://assets/skeleton_combat/backdrops/corridor.webp",
	"res://assets/skeleton_combat/backdrops/hall.webp",
	"res://assets/skeleton_combat/backdrops/crypt.webp",
]
const PLAYER_X := 0.185
const PROFESSOR_X := 0.815
const FEEDBACK_LIFETIME := 1.75
const STAMINA_COLOR := Color("#b5ce83")
const MAGIC_COLOR := Color("#78bdf5")
const URGENT := Color("#ff775c")
const ABSORB_HOLD := 0.22
const COUNTER_EARLY := Color("#83c2ff")
const COUNTER_LATE := Color("#70dcc1")
const MAX_CROWD := ShieldSkeletonDuel.MAX_OPPONENTS
const SPECTATOR_SHADER: Shader = preload("res://game/ui/combat_spectator.gdshader")
const DAMAGE_LENS: Shader = preload("res://game/ui/professor_damage_lens.gdshader")

var _engraved: EngravedCombatHUD
var _resources: Control
var _telemetry: CombatGroundTelemetry
var _healing_slot := BattleInitiative.PLAYER
var _roster: PopupMenu
var _ground_due := 0.0
var _ground_roster: Array[Dictionary] = []
var _duel: ProfessorDuel
var _root: VBoxContainer
var _stage: Control
var _scene: Control
var _projectile: ProfessorProjectile
var _zoom_veil: ColorRect
var _vision: ColorRect
var _wound_flash: WoundFlash
var _accents: ProfessorCombatImpact
var _angle_age := 10.0
var _kick_power := 0.0
var _kick_direction := Vector2.RIGHT
var _vision_age := 10.0
var _vision_power := 0.0
var _vision_direction := Vector2.LEFT
var _focus_strength := 0.0
var _focus_point := Vector2.ZERO
var _camera_offset := Vector2.ZERO
var _camera_zoom := 1.0
var _incoming: Dictionary = {}
var _bolt := Vector2.ZERO
var _bolt_from := Vector2.ZERO
var _redirect_point := Vector2.ZERO
var _redirect_live := false
var _question_action := -1
var _deadline_ms := -1
var _deadline_total := 1
var _combat_inventory_open := false
var _combat_backpack: Button
var _answer_controls: VBoxContainer
var _rally_readout: Label
var _hud_phase := ""
var _upper_result := ""
var _enemy_book_event: Dictionary = {}
var _cast_camera_started_at := 0
var _shown_events: Array[Dictionary] = []
var _clock_row: HBoxContainer
var _clock_split: ColorRect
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
var _venue: Label
var _nameplate: Label
var _left: Dictionary
var _right: Dictionary
var _buttons: Dictionary = {}
var _action_grid: VBoxContainer
var _physical_actions: HBoxContainer
var _spell_menu: PopupMenu
var _heal_menu: PopupMenu
var _spell_more: Button
var _spell_rows: Array[Dictionary] = []
var _heal_rows: Array[Dictionary] = []
var _knowledge_fx: KnowledgeSpellFX
var _meteor_queue: Array[Dictionary] = []

const HEAL_TINT := Color("#9df8b0")
const METEOR_TINT := Color("#ffc18a")
var _question_box: VBoxContainer
var _question: Label
var _answer: LineEdit
var _result: Label
var _exit: Button
var _outcome_panel: PanelContainer
var _outcome_title: Label
var _outcome_note: Label
var _outcome_resources: Label
var _outcome_exit: Button
var _professor: ProfessorAnimator
var _skeleton: ShieldSkeletonAnimator
var _rigs: Array[ShieldSkeletonAnimator] = []
var _rig_homes: Array[Vector2] = []
var _friendly_rigs: Array[ProfessorAnimator] = []
var _friendly_homes: Array[Vector2] = []
var _friendly_badges: Array[Label] = []
var _friendly_strip: HFlowContainer
var _friendly_summary: Label
var _friendly_life: Array[ProgressBar] = []
var _friendly_hp: Array[int] = []
var _friendly_focus := -1
var _friendly_counter_focus := -1
var _friendly_height := 1.0
var _friendly_in_view: Array[int] = []
var _friendly_cohort_tags: Array[Label] = []
var _friendly_swing: Dictionary = {}
var _npc_rally_id := -1
var _npc_rally_origin := Vector2.ZERO
var _display_slot := 0
var _target_row: HBoxContainer
var _turn_rail: CombatPortraitRail
var _fan_stack := -1
var _active_rig_slot := -1
var _fan_motion: Tween
var _spectator_material: ShaderMaterial
var _stack_markers: Array[Label] = []
var _last_target_tap_at := -1000
var _last_target_tap := Vector2(-100.0, -100.0)
var _target_buttons: Array[Button] = []
var _target_badges: Array[Label] = []
var _slot_hp: Array[int] = []
var _slot_charge: Array[bool] = []
var _slot_guard: Array[bool] = []
var _skeleton_mode := false
var _fallen_arms: Dictionary[int, OutpostArmProp] = {}
var _ram_motion: Tween
var _hero: WoodcutHeroAnimator
var _hero_home: Vector2
var _professor_home: Vector2
var _shadow_home: Vector2
var _body_motions: Dictionary[Control, Tween] = {}
var _heavy_foe_motion: Tween
var _human_impacts: Dictionary[Control, Tween] = {}
var _breaking_foe: ShieldSkeletonAnimator
var _feedback: Control
var _player_shadow: Polygon2D
var _playing := false
var _session := 0


func _ready() -> void:
	hide()
	theme = DungeonStyle.make_theme()
	var base := DungeonStyle.shade(Engraving.INK)
	add_child(base)
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_root = DungeonStyle.column(5)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_root.offset_left = 8
	_root.offset_right = -8
	_root.offset_top = 6
	_root.offset_bottom = -7
	_root.mouse_filter = MOUSE_FILTER_IGNORE

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	_root.add_child(heading)
	_venue = DungeonStyle.label("", 11, MUTED)
	_venue.hide()
	heading.add_child(_venue)
	_nameplate = DungeonStyle.label("", 11, MUTED)
	_nameplate.hide()
	heading.add_child(_nameplate)
	_turn_rail = CombatPortraitRail.new()
	_turn_rail.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(_turn_rail)
	var round_frame := PanelContainer.new()
	round_frame.add_theme_stylebox_override("panel", Engraving.skin("button", 5))
	round_frame.custom_minimum_size = Vector2(76, 52)
	round_frame.size_flags_vertical = SIZE_SHRINK_CENTER
	heading.add_child(round_frame)
	var round_lines := DungeonStyle.column(-4)
	round_frame.add_child(round_lines)
	var round_title := Engraving.label("РАУНД", 12, Engraving.GOLD)
	round_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_lines.add_child(round_title)
	_round = Engraving.label("01", 25, Engraving.GOLD)
	_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	round_lines.add_child(_round)
	_combat_backpack = _button("", GOLD)
	_combat_backpack.name = "CombatBackpack"
	_combat_backpack.custom_minimum_size.x = 48
	_combat_backpack.icon = preload("res://assets/ui/inventory/backpack.png")
	_combat_backpack.expand_icon = true
	_combat_backpack.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_backpack.add_theme_constant_override("icon_max_width", 26)
	_combat_backpack.tooltip_text = "Боевой рюкзак (I)"
	_combat_backpack.focus_mode = Control.FOCUS_NONE
	_combat_backpack.pressed.connect(func() -> void: combat_inventory_requested.emit())
	_combat_backpack.hide()

	var fighters := HBoxContainer.new()
	fighters.add_theme_constant_override("separation", 7)
	_root.add_child(fighters)
	fighters.hide()
	fighters.add_child(_combat_backpack)
	_left = _fighter(fighters, "Путник", Color("#7db7bc"))
	_right = _fighter(fighters, "Профессор Жульбэн", Color("#d48466"))
	_friendly_strip = HFlowContainer.new()
	_friendly_strip.add_theme_constant_override("h_separation", 6)
	_friendly_strip.add_theme_constant_override("v_separation", 4)
	_friendly_strip.mouse_filter = MOUSE_FILTER_IGNORE
	fighters.add_child(_friendly_strip)
	_friendly_strip.hide()
	var roster := _pill("", 12, BLUE, Color("#42626b"))
	roster.mouse_filter = MOUSE_FILTER_IGNORE
	_friendly_strip.add_child(roster)
	_friendly_summary = roster.get_child(0) as Label
	_target_row = HBoxContainer.new()
	_target_row.add_theme_constant_override("separation", 5)
	fighters.add_child(_target_row)
	for slot in range(3):
		var button := Button.new()
		button.custom_minimum_size.y = 42.0
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 13)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_pick_target.bind(slot))
		_target_row.add_child(button)
		_target_buttons.append(button)
	_target_row.hide()

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_root.add_child(body)

	var stage_panel := PanelContainer.new()
	stage_panel.add_theme_stylebox_override("panel", Engraving.frame("panel", 1))
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(190, 160)
	_stage.size_flags_horizontal = SIZE_EXPAND_FILL
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.gui_input.connect(_pick_stage_target)
	stage_panel.add_child(_stage)
	stage_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(stage_panel)
	_stage.set_meta(&"frame", stage_panel)
	_build_stage()

	_actions_panel = PanelContainer.new()
	var clear := StyleBoxEmpty.new()
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		clear.set_content_margin(side, 0)
	_actions_panel.add_theme_stylebox_override("panel", clear)
	_actions_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_engraved = EngravedCombatHUD.new()
	_resources = _engraved.create_resources()
	_root.add_child(_resources)
	_root.add_child(_actions_panel)
	var controls := DungeonStyle.column(4)
	_actions_panel.add_child(controls)
	_status = Engraving.label("", 14, Engraving.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(_status)
	_result = Engraving.label("", 11, Engraving.MUTED)
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.custom_minimum_size.y = 17
	_result.max_lines_visible = 2
	controls.add_child(_result)
	_action_grid = DungeonStyle.column(5)
	controls.add_child(_action_grid)
	_physical_actions = HBoxContainer.new()
	_physical_actions.add_theme_constant_override("separation", 5)
	_action_grid.add_child(_physical_actions)
	_add_action(ProfessorDuel.Action.STRIKE, "Удар", "Выносливость · физический урон без задачи", Color("#b56c50"))
	_add_action(ProfessorDuel.Action.BLOCK, "Защита", "Вместо атаки: блок и повышенный шанс уворота. В конце обмена вернётся до 5 выносливости.", Color("#728b8d"))
	_add_action(ProfessorDuel.Action.CAST, "Исчисление", "Математическое заклинание · задача", Color("#6096bb"))
	# Keep the keyboard/quick-cast wiring available; portrait controls no longer
	# require a native popup before selecting a spell and its recipient.
	_physical_actions.get_parent().remove_child(_physical_actions)
	(_buttons[ProfessorDuel.Action.CAST] as Control).get_parent().hide()
	_action_grid.add_child(_engraved)
	_engraved.setup(_physical_actions)
	_engraved.illustrate_physical(_buttons[ProfessorDuel.Action.STRIKE], _buttons[ProfessorDuel.Action.BLOCK])
	_engraved.selected.connect(_select_engraved_spell)
	_engraved.cast_requested.connect(_cast_engraved)
	_engraved.roster_requested.connect(_show_engraved_roster)
	_engraved.mode_changed.connect(_refresh_engraved_choice)
	_roster = PopupMenu.new()
	_roster.name = "BattleRoster"
	_roster.add_theme_stylebox_override("panel", Engraving.frame("panel", 7))
	_roster.add_theme_stylebox_override("hover", Engraving.frame("chosen", 3))
	_roster.add_theme_font_override("font", Engraving.SERIF)
	_roster.add_theme_color_override("font_color", Engraving.IVORY)
	_roster.add_theme_color_override("font_disabled_color", Engraving.MUTED)
	_roster.id_pressed.connect(_select_roster_slot)
	add_child(_roster)


	_spell_menu = PopupMenu.new()
	_spell_menu.name = "QuickSpellMenu"
	_spell_menu.id_pressed.connect(_select_quick_spell)
	add_child(_spell_menu)
	_heal_menu = PopupMenu.new()
	_heal_menu.name = "HealingTargets"
	_heal_menu.id_pressed.connect(_confirm_healing_target)
	add_child(_heal_menu)

	_question_box = DungeonStyle.column(5)
	controls.add_child(_question_box)
	_question = Engraving.label("", 27)
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_box.add_child(_question)
	_rally_readout = DungeonStyle.label("", 12, BLUE, true)
	_rally_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question_box.add_child(_rally_readout)
	_clock_row = HBoxContainer.new()
	_clock_row.add_theme_constant_override("separation", 9)
	controls.add_child(_clock_row)
	controls.move_child(_clock_row, _question_box.get_index())
	_clock_bar = DungeonStyle.bar(MAGIC_COLOR, 9)
	_clock_bar.max_value = 1.0
	_clock_bar.step = 0.0
	_clock_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_clock_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_clock_fill = _clock_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_clock_row.add_child(_clock_bar)
	_clock_split = DungeonStyle.shade(Color("#f5e3b8"))
	_clock_bar.add_child(_clock_split)
	_clock_split.set_anchor(SIDE_LEFT, 0.5)
	_clock_split.set_anchor(SIDE_RIGHT, 0.5)
	_clock_split.set_anchor(SIDE_BOTTOM, 1.0)
	_clock_split.offset_left = -1.0
	_clock_split.offset_right = 1.0
	_clock_split.offset_top = -2.0
	_clock_split.offset_bottom = 2.0
	_clock_readout = DungeonStyle.label("", 15, MAGIC_COLOR, true)
	_clock_readout.custom_minimum_size.x = 50
	_clock_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_row.add_child(_clock_readout)

	_answer_controls = DungeonStyle.column(5)
	_question_box.add_child(_answer_controls)
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	_answer_controls.add_child(input_row)
	_answer = LineEdit.new()
	_answer.placeholder_text = "Ответ"
	_answer.virtual_keyboard_enabled = false
	_answer.size_flags_horizontal = SIZE_EXPAND_FILL
	_answer.custom_minimum_size.y = 39
	_answer.add_theme_stylebox_override("normal", Engraving.frame("button", 5))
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
	_answer_controls.add_child(_keypad_grid)
	for mark in ["1", "2", "3", "⌫", "4", "5", "6", "−", "7", "8", "9", "0"]:
		var key := _button(mark, BLUE if mark.is_valid_int() else MUTED)
		key.focus_mode = FOCUS_NONE
		key.size_flags_horizontal = SIZE_EXPAND_FILL
		key.pressed.connect(_keypad.bind(mark))
		_keypad_grid.add_child(key)
	_exit = _button("Остановить спарринг", GOLD)
	_exit.pressed.connect(_leave)
	controls.add_child(_exit)
	_outcome_panel = PanelContainer.new()
	_outcome_panel.name = "BattleOutcome"
	_outcome_panel.add_theme_stylebox_override("panel", Engraving.skin("panel", 13))
	controls.add_child(_outcome_panel)
	var report := DungeonStyle.column(8)
	_outcome_panel.add_child(report)
	var folio := Engraving.label("ИТОГ БОЯ", 12, Engraving.GOLD)
	folio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report.add_child(folio)
	_outcome_title = Engraving.label("", 28)
	_outcome_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report.add_child(_outcome_title)
	_outcome_note = Engraving.label("", 13, Engraving.MUTED)
	_outcome_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report.add_child(_outcome_note)
	_outcome_resources = Engraving.label("", 14)
	_outcome_resources.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_resources.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report.add_child(_outcome_resources)
	_outcome_exit = _button("Вернуться", GOLD)
	Engraving.hud_button(_outcome_exit, false, true, 18)
	_outcome_exit.custom_minimum_size.y = 48
	_outcome_exit.pressed.connect(_leave)
	report.add_child(_outcome_exit)
	_outcome_panel.hide()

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
	_hero = WoodcutHeroAnimator.new()
	_hero.mouse_filter = MOUSE_FILTER_IGNORE
	_hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_scene.add_child(_hero)
	_hero.play_pose(&"idle")
	_professor = ProfessorAnimator.new()
	_professor.mouse_filter = MOUSE_FILTER_IGNORE
	_scene.add_child(_professor)
	_professor.impact.connect(_on_professor_book)
	_spectator_material = ShaderMaterial.new()
	_spectator_material.shader = SPECTATOR_SHADER
	for slot in range(3):
		_add_rig(slot)
	_skeleton = _rigs[0]
	for _stack_index in range(ceili(float(MAX_CROWD) / 3.0)):
		var marker := DungeonStyle.label("", 14, GOLD, true)
		marker.mouse_filter = MOUSE_FILTER_IGNORE
		marker.add_theme_color_override("font_outline_color", Color("#151219"))
		marker.add_theme_constant_override("outline_size", 7)
		marker.z_index = 8
		_scene.add_child(marker)
		marker.hide()
		_stack_markers.append(marker)
	_telemetry = CombatGroundTelemetry.new()
	_telemetry.mouse_filter = MOUSE_FILTER_IGNORE
	_telemetry.z_index = 7
	_scene.add_child(_telemetry)
	_telemetry.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_knowledge_fx = KnowledgeSpellFX.new()
	_knowledge_fx.name = "KnowledgeSpellFX"
	_knowledge_fx.z_index = 12
	_scene.add_child(_knowledge_fx)
	_knowledge_fx.meteor_impact.connect(_on_meteor_impact)

	_combat_fx = ProfessorArenaFX.new()
	_combat_fx.z_index = 10
	_scene.add_child(_combat_fx)
	_combat_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_projectile = ProfessorProjectile.new()
	_projectile.z_index = 10
	_scene.add_child(_projectile)
	_projectile.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_accents = ProfessorCombatImpact.new()
	_accents.z_index = 10
	_scene.add_child(_accents)
	_accents.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_feedback = Control.new()
	_feedback.mouse_filter = MOUSE_FILTER_IGNORE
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
	_wound_flash = WoundFlash.new()
	add_child(_wound_flash)
	_wound_flash.z_index = 11
	_wound_flash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage.add_child(_feedback)
	_feedback.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage.resized.connect(_layout_stage)
	_layout_stage()


func _add_rig(slot: int) -> void:
	var rig := OutpostFoeAnimator.new()
	rig.mouse_filter = MOUSE_FILTER_IGNORE
	rig.hide()
	_scene.add_child(rig)
	rig.impact.connect(_on_skeleton_impact)
	rig.swing_releasing.connect(func(_state: StringName) -> void: _accents.play_swing())
	rig.wall_impact.connect(_on_skeleton_bones_hit_wall)
	rig.reassembly_started.connect(_on_skeleton_reassembly_started)
	rig.shatter_finished.connect(func() -> void:
		if _breaking_foe == rig:
			_breaking_foe = null
	)
	_rigs.append(rig)
	_rig_homes.append(Vector2.ZERO)
	var badge := DungeonStyle.label("%d" % (slot + 1), 16, GOLD, true)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.add_theme_constant_override("outline_size", 7)
	badge.add_theme_color_override("font_outline_color", Color("#18141e"))
	badge.z_index = 8
	_scene.add_child(badge)
	badge.hide()
	_target_badges.append(badge)


func _add_friendly_rig() -> void:
	var rig := ProfessorAnimator.new()
	rig.hide()
	rig.scale.x = -1.0
	_scene.add_child(rig)
	rig.impact.connect(_on_friendly_book)
	rig.swing_releasing.connect(_on_friendly_release)
	_friendly_rigs.append(rig)
	_friendly_homes.append(Vector2.ZERO)
	var hp := ProgressBar.new()
	hp.show_percentage = false
	hp.mouse_filter = MOUSE_FILTER_IGNORE
	hp.z_index = 7
	for style: StringName in [&"background", &"fill"]:
		var ink := StyleBoxFlat.new()
		ink.bg_color = Color("#192833") if style == &"background" else Engraving.GREEN
		ink.set_corner_radius_all(2)
		hp.add_theme_stylebox_override(style, ink)
	_scene.add_child(hp)
	_friendly_life.append(hp)
	var chip := _pill("", 12, BLUE, Color("#42626b"))
	chip.mouse_filter = MOUSE_FILTER_IGNORE
	_friendly_strip.add_child(chip)
	var badge := chip.get_child(0) as Label
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	chip.hide()
	_friendly_badges.append(badge)

func _friendly_point(index: int) -> Vector2:
	var rig := _friendly_rigs[index]
	return rig.get_transform() * (rig.pose_origin() + Vector2(-72.0, -241.0) * rig.pose_unit())


func _friendly_center(index: int) -> Vector2:
	var rig := _friendly_rigs[index]
	return rig.position + rig.size * Vector2(0.5, 0.53)


func _refresh_friendly_badges() -> void:
	_friendly_strip.visible = not _friendly_hp.is_empty()
	# Long names and 15 individual chips can squeeze the stage to minimum.
	# The roster stays one row at all sizes, with HP beside each silhouette.
	var compact := _friendly_hp.size() > 2
	var alive := 0
	for hp: int in _friendly_hp:
		alive += int(hp > 0)
	_friendly_summary.get_parent().visible = compact
	if compact:
		_friendly_summary.text = "СОЮЗНИКИ · %d/%d в строю" % [alive, _friendly_hp.size()]
	for i in range(_friendly_badges.size()):
		var badge := _friendly_badges[i]
		var chip := badge.get_parent() as PanelContainer
		chip.visible = not compact and i < _friendly_hp.size()
		var meter := _friendly_life[i]
		meter.visible = compact and _friendly_in_view.has(i) and i < _friendly_hp.size() and _friendly_hp[i] > 0
		if i < _friendly_hp.size():
			var ally := (_duel as ShieldSkeletonDuel).friendly_actors[i]
			meter.max_value = ally.max_hp
			meter.value = _friendly_hp[i]
		if chip.visible:
			var ally := (_duel as ShieldSkeletonDuel).friendly_actors[i]
			var title := ally.title.trim_prefix("Профессор ")
			var caption := "Союзник · %s %d/%d" % [title, _friendly_hp[i], ally.max_hp] if _friendly_hp[i] > 0 else "%s · отступил" % title
			if badge.text != caption:
				badge.text = caption
				badge.add_theme_color_override("font_color", BLUE if _friendly_hp[i] > 0 else MUTED)

func _configure_friendlies(duel: ProfessorDuel) -> void:
	_friendly_hp.clear()
	_friendly_focus = -1
	_friendly_counter_focus = -1
	_friendly_in_view.clear()
	_friendly_swing.clear()
	if duel is ShieldSkeletonDuel:
		var team_duel := duel as ShieldSkeletonDuel
		if not team_duel.last_exchange.is_empty() and team_duel.opening_friendly_hp.size() == team_duel.friendly_actors.size():
			_friendly_hp.assign(team_duel.opening_friendly_hp)
		else:
			_friendly_hp.assign(team_duel.friendly_hp_snapshot())
	while _friendly_rigs.size() < _friendly_hp.size():
		_add_friendly_rig()
	for i in range(_friendly_rigs.size()):
		var rig := _friendly_rigs[i]
		rig.neutral_art = OutpostCombatArt.texture((duel as ShieldSkeletonDuel).friendly_actors[i].art_id) if i < _friendly_hp.size() else null
		rig.visible = i < _friendly_hp.size() and _friendly_hp[i] > 0
		rig.modulate = Color.WHITE
		rig.material = null
		# Cool bounce light keeps allied woodcut silhouettes distinct from
		# the warm torchlit enemy rank without tinting their HP labels.
		rig.self_modulate = Color(0.82, 0.98, 1.12)
		rig.rotation = 0.0
		rig.play(&"idle")
	_refresh_friendly_badges()


func _is_massive() -> bool:
	return _slot_hp.size() > 3


func _stack_count() -> int:
	return ceili(float(_slot_hp.size()) / 3.0)


func _stack_of(slot: int) -> int:
	return floori(float(slot * _stack_count()) / float(_slot_hp.size()))


func _stack_members(stack: int, living_only := true) -> Array[int]:
	var members: Array[int] = []
	for slot in range(_slot_hp.size()):
		if _stack_of(slot) == stack and (not living_only or _slot_hp[slot] > 0):
			members.append(slot)
	return members


func _stack_anchor(stack: int) -> float:
	return lerpf(0.52 if not _friendly_hp.is_empty() else 0.45, 0.83, float(stack) / float(maxi(1, _stack_count() - 1)))


func _crowd_home(slot: int, fanned: bool) -> Vector2:
	var canvas := _stage.size
	var rig := _rigs[slot]
	var stack := _stack_of(slot)
	var all := _stack_members(stack, false)
	var member := all.find(slot)
	var offset := float(member) - float(all.size() - 1) * 0.5
	var anchor_x := canvas.x * (_stack_anchor(stack) + offset * 0.043)
	var anchor_y := canvas.y * (0.845 - float(stack % 2) * 0.18 + offset * 0.070)
	if _slot_hp.size() == 4 and _fan_stack < 0:
		# A mixed test-size encounter can show all four heads without making
		# the giant hide the priest. Large crowds still use the ranked stacks.
		var giants := 0
		var smaller_index := 0
		for i in range(_slot_hp.size()):
			if _foe_kind(i) == EnemyProfile.Kind.DROWNED:
				giants += 1
			elif i < slot:
				smaller_index += 1
		if giants == 1:
			if _foe_kind(slot) == EnemyProfile.Kind.DROWNED:
				anchor_x = canvas.x * 0.84
				anchor_y = canvas.y * 0.885
			else:
				var lane := [Vector2(0.40, 0.88), Vector2(0.57, 0.89), Vector2(0.64, 0.70)]
				anchor_x = canvas.x * lane[mini(2, smaller_index)].x
				anchor_y = canvas.y * lane[mini(2, smaller_index)].y
	if fanned and _fan_stack >= 0:
		if stack == _fan_stack and _slot_hp[slot] > 0:
			var live := _stack_members(stack)
			var spacing := minf(canvas.x * 0.175, rig.size.x * 1.05)
			var width := spacing * float(live.size() - 1)
			var center := clampf(canvas.x * _stack_anchor(stack), canvas.x * 0.36 + width * 0.5,
				canvas.x * 0.92 - width * 0.5)
			anchor_x = center + (float(live.find(slot)) - float(live.size() - 1) * 0.5) * spacing
			anchor_y = canvas.y * 0.76
		else:
			# Other ranks yield spatially as the active stack opens, while staying visible.
			var away := -1.0 if stack < _fan_stack else 1.0
			anchor_x = clampf(anchor_x + away * canvas.x * 0.075, canvas.x * 0.30, canvas.x * 0.92)
			anchor_y = maxf(canvas.y * 0.60, anchor_y - canvas.y * 0.085)
	return Vector2(anchor_x - rig.size.x * 0.57, anchor_y - rig.size.y * 0.965)


func _set_crowd_focus(active: int = -1, friendly := -1, partner := -1) -> void:
	_active_rig_slot = active
	if _friendly_focus != friendly or _friendly_counter_focus != partner:
		_friendly_focus = friendly
		_friendly_counter_focus = partner
		_layout_friendlies(_friendly_height)
	for i in range(_friendly_hp.size()):
		var rig := _friendly_rigs[i]
		rig.material = _spectator_material if (active >= 0 or friendly >= 0 or _fan_stack >= 0) and i != friendly and i != partner else null
		# Rear ranks paint first; only the acting fighter may rise above
		# the formation during an animation.
		rig.z_index = 5 if i in [friendly, partner] else _friendly_depth(i)
		_friendly_life[i].modulate.a = 0.38 if rig.material != null else 1.0
	_hero.material = _spectator_material if friendly >= 0 else null
	for slot in range(_slot_hp.size()):
		var focused := (active >= 0 and slot == active) or (_fan_stack >= 0 and _is_massive() and _stack_of(slot) == _fan_stack)
		var emphasized := active >= 0 or _fan_stack >= 0
		_rigs[slot].material = _spectator_material if emphasized and not focused else null
		if _is_massive():
			var rank := _stack_members(_stack_of(slot), false).find(slot)
			_rigs[slot].z_index = 6 if focused else rank
		else:
			_rigs[slot].z_index = 4 if focused else 0


func _set_fan(stack: int, animate := true) -> void:
	if _fan_motion != null and _fan_motion.is_valid():
		_fan_motion.kill()
	_fan_stack = stack
	_set_crowd_focus(-1)
	if not _is_massive():
		return
	if animate:
		_fan_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for slot in range(_slot_hp.size()):
		var rig := _rigs[slot]
		var goal := _crowd_home(slot, true)
		if animate:
			_fan_motion.tween_property(rig, "position", goal, 0.19)
		else:
			rig.position = goal
	_refresh_targets()


func _set_wards(snapshot: Dictionary) -> void:
	CombatWard.set_for(_hero, snapshot.get(BattleInitiative.PLAYER, 0))
	for i in _friendly_rigs.size():
		CombatWard.set_for(_friendly_rigs[i], snapshot.get(BattleInitiative.friendly_slot(i), 0))
	for i in _rigs.size():
		CombatWard.set_for(_rigs[i], snapshot.get(i, 0))


func _play_captain(entry: Dictionary) -> void:
	var source := int(entry.source_slot)
	var target := int(entry.target_slot)
	var ward: bool = entry.kind == "ward"
	var direction := Vector2.LEFT if source >= 0 else Vector2.RIGHT
	var rig: Control = _rigs[source] if source >= 0 else _friendly_rigs[BattleInitiative.friendly_index(source)]
	var token := _session
	var point := _outpost_contact(entry)
	if ward:
		rig.play(&"ward")
		_status.text = "ПРИКРЫТИЕ"
		await get_tree().create_timer(0.22).timeout
		if token != _session:
			return
		_set_wards(entry.wards)
		_focus(point, 0.35)
		_accent(point, Vector2.UP, &"absorb", 1.2)
		_float_feedback(ShieldSkeletonDuel.WARD_NAMES[entry.ward], 0, CombatWard.COLORS[entry.ward], point)
		await get_tree().create_timer(0.27).timeout
		await _ease_focus(_stage.size * 0.5, 0.0, 0.14)
		return
	_hud_phase = "КРУГОВОЙ УДАР"
	_status.text = _hud_phase
	if entry.first:
		var home := rig.position
		var feet: Vector2 = rig.get_transform() * rig.pose_origin()
		var step := direction * minf(_stage.size.x * 0.07, rig.size.x * 0.37)
		var origin := feet + Vector2.UP * rig.size.y * 0.44
		_focus(origin.lerp(point, 0.30), 0.32)
		# A planted wind-up, short step through the swing, then weight back on
		# the rear foot. Never rotate or scale the painted body.
		_stop_body_motion(rig)
		var sweep := create_tween().bind_node(rig)
		_body_motions[rig] = sweep
		sweep.tween_property(rig, "position", home - step * 0.22, 0.16).set_trans(Tween.TRANS_SINE)
		sweep.tween_property(rig, "position", home + step, 0.19).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		sweep.tween_interval(0.11)
		sweep.tween_property(rig, "position", home, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		rig.play(&"sweep")
		# Both team rigs emit impact on the full-extension cel. Damage UI
		# never outruns the arm, even under a variable frame rate.
		if rig.is_visible_in_tree() and rig.neutral_art != null:
			await rig.impact
		else:
			await get_tree().create_timer(0.35).timeout
		if token != _session:
			return
		rig.hold_contact(0.055)
		var front := origin + step * 0.82
		_accent(front, direction, &"captain_arc", 1.23)
		_kick(direction, 0.70)
	var damage := int(entry.damage)
	var dodged: bool = entry.outcome == "dodge"
	var blocked: bool = entry.outcome == "block"
	if not dodged:
		_accent(point, direction, &"block" if blocked else &"palm", 1.08)
	if target <= -3 and BattleInitiative.friendly_index(target) < _friendly_rigs.size():
		_friendly_hit(BattleInitiative.friendly_index(target), entry, direction)
	else:
		var caption := "Уворот" if dodged else ("Блок · −%d" % damage if blocked and damage else ("Блок" if blocked else "−%d" % damage))
		_float_feedback("−%d" % damage if damage > 0 and not blocked else caption, 0, GOLD, point)
		if target == BattleInitiative.PLAYER and damage:
			_change_visible_hp("player", -damage)
			_show_wound(entry)
			if _powerful_reaction(entry):
				_human_impact(_hero, _hero_home, _shadow_home - _hero_home, direction, bool(entry.get("target_alive", true)))
			else:
				_hero.play_pose(&"hit", 0.32)
				_body_recoil("player", direction, &"physical")
		elif target == BattleInitiative.PLAYER:
			_hero.play_pose(&"dodge" if dodged else &"block", 0.30)
		elif target >= 0:
			if _is_group():
				_slot_hp[target] = entry.enemy_hp[target]
				_refresh_targets()
			if target == _display_slot:
				_set_meter(_right["hp"], entry.enemy_hp[target], (_duel as ShieldSkeletonDuel).opponents[target].max_hp)
			if damage > 0:
				_foe_reaction(target, direction, entry)
			elif _rigs[target].neutral_art != null:
				_rigs[target].play(&"dodge" if dodged else &"guard")
	if entry.last:
		# A solo target still sees the entire follow-through and recovery.
		var sweep: Tween = _body_motions.get(rig)
		if sweep != null and sweep.is_running():
			await sweep.finished
		if token == _session and rig._state == &"sweep":
			await rig.finished
	else:
		await get_tree().create_timer(0.057).timeout


func _set_turn_horizon(slots: Array) -> void:
	var kinds: Array[int] = []
	if _skeleton_mode:
		for foe in (_duel as ShieldSkeletonDuel).opponents:
			kinds.append(foe.profile.kind)
	var custom := {}
	if _skeleton_mode:
		var encounter := _duel as ShieldSkeletonDuel
		for i in encounter.opponents.size():
			var profile := encounter.opponents[i].profile
			if profile.has_meta("art_id"):
				custom[i] = profile.get_meta("art_id")
		for i in encounter.friendly_actors.size():
			if not encounter.friendly_actors[i].art_id.is_empty():
				custom[BattleInitiative.friendly_slot(i)] = encounter.friendly_actors[i].art_id
	var health := {}
	if _duel != null:
		for option: Dictionary in _duel.healing_targets():
			health[option["slot"]] = float(option["hp"]) / maxi(1, option["cap"])
	_turn_rail.show_horizon(slots, kinds, custom, health)


func _sync_turn_horizon() -> void:
	if _is_finished():
		_set_turn_horizon([])
	elif _skeleton_mode and (_duel as ShieldSkeletonDuel).initiative_enabled:
		_set_turn_horizon((_duel as ShieldSkeletonDuel).upcoming_turns())
	else:
		_set_turn_horizon([BattleInitiative.PLAYER, 0])


func _responsive(body: HBoxContainer, stage_panel: PanelContainer) -> void:
	var landscape := size.x > size.y * 1.16 and size.x >= 620.0
	# An answer and its reaction prompt must not vertical-jump the rendered arena.
	_actions_panel.custom_minimum_size.y = 0.0 if landscape else (315.0 if size.y < 760.0 else 365.0)
	_resources.custom_minimum_size.y = 0
	if landscape and _actions_panel.get_parent() != body:
		_actions_panel.reparent(body, false)
		_actions_panel.custom_minimum_size.x = 375.0
		_actions_panel.size_flags_horizontal = SIZE_FILL
		stage_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	elif not landscape and _actions_panel.get_parent() != _root:
		_actions_panel.reparent(_root, false)
		_actions_panel.custom_minimum_size.x = 0.0
		_actions_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_engraved.compact(landscape, size.x, size.y)
	_turn_rail._fit()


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
	var group := _is_group()
	var crowded := _friendly_hp.size() > 2 or _is_massive()
	# One shared display unit for the entire tableau. A narrower viewport or
	# crowded roster can shrink the whole cast, never one side or one sprite.
	var usable_height := h  # The target selector no longer reserves different space by encounter.
	var width_share := 0.26 if crowded else 0.38
	var fighter_height := maxf(1.0, minf(usable_height * 0.52, w * width_share))
	_hero.size = WoodcutHeroAnimator.box_for_stature(fighter_height)
	var player_x := w * (0.14 if not _friendly_hp.is_empty() else (0.17 if group else (0.25 if _skeleton_mode else PLAYER_X)))
	var professor_x := w * PROFESSOR_X
	_hero_home = Vector2(player_x - _hero.size.x * 0.5, floor_y - _hero.soles_y())
	_hero.position = _hero_home
	_hero.pivot_offset = Vector2(_hero.size.x * 0.5, _hero.size.y * 0.9)
	_professor.size = _humanoid_size(fighter_height, null)
	_professor_home = Vector2(professor_x, floor_y) - _professor.pose_origin()
	_professor.position = _professor_home
	_professor.pivot_offset = _professor.pose_origin()
	_shadow_home = Vector2(player_x, floor_y)
	_player_shadow.position = _shadow_home
	_layout_friendlies(fighter_height)
	var target := _hero_contact()
	var opponent_columns := [0.53, 0.69, 0.85] if not _friendly_hp.is_empty() else [0.41, 0.63, 0.835]
	_professor.book_advance = maxf(0.0, professor_x - target.x - 247.0 * _professor.pose_unit())
	for slot in range(_rigs.size()):
		var rig := _rigs[slot]
		if rig.neutral_art != null:
			rig.size = _humanoid_size(fighter_height, rig.neutral_art)
		else:
			match _foe_kind(slot):
				EnemyProfile.Kind.RAT:
					rig.size = Vector2(0.86, 0.51) * fighter_height
				EnemyProfile.Kind.DROWNED:
					rig.size = Vector2(1.01, 1.54) * fighter_height
				_:
					rig.size = Vector2(fighter_height * 0.66, fighter_height * 0.94)
		var active_mass_slot := _is_massive() and slot < _slot_hp.size()
		var anchor: float = w * opponent_columns[mini(slot, 2)] if group else (w * 0.755 if _foe_kind(slot) == EnemyProfile.Kind.DROWNED else professor_x)
		var row_shift: float = h * [0.015, -0.10, -0.016][mini(slot, 2)] if group else 0.0
		_rig_homes[slot] = Vector2(anchor - rig.size.x * 0.57, floor_y - rig.size.y * 0.965 + row_shift)
		if active_mass_slot:
			_rig_homes[slot] = _crowd_home(slot, false)
			anchor = _rig_homes[slot].x + rig.size.x * 0.57
		rig.position = _crowd_home(slot, true) if active_mass_slot else _rig_homes[slot]
		rig.pivot_offset = Vector2(rig.size.x * 0.57, rig.size.y * 0.965)
		rig.book_advance = maxf(0.0, anchor - target.x - 36.0)


func _humanoid_size(baseline: float, art: Texture2D) -> Vector2:
	# A character's build is tied to their artwork, not their battle side.
	var role := art.resource_path.get_base_dir().get_file() if art != null else "mentor"
	var stature := float({"captain": 1.12, "mason": 1.04, "baker": 0.95,
		"courier": 0.98, "haberdashery": 0.93, "mentor": 1.0}.get(role, 1.0))
	if art == null:
		return ProfessorAnimator.box_for_stature(baseline * ProfessorAnimator.RELATIVE_STATURE)
	return OutpostCombatArt.box_for_stature(baseline * stature, art)


func _friendly_depth(index: int) -> int:
	# Siblings paint in foot order; hero stays in front of idle allies.
	return clampi(roundi((_friendly_homes[index].y + _friendly_rigs[index].size.y) / maxf(1.0, _stage.size.y) * 10.0) - 5, 0, 3)


func _layout_friendlies(figure_height: float) -> void:
	_friendly_height = figure_height
	_friendly_in_view.clear()
	_hero.z_index = 4 if not _friendly_hp.is_empty() else 0
	var cohorts := AllyFormation.cohort_count(_friendly_hp.size())
	while _friendly_cohort_tags.size() < cohorts:
		var chip := DungeonStyle.label("", 12, BLUE, true)
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		chip.add_theme_color_override("font_outline_color", Color("#151219"))
		chip.add_theme_constant_override("outline_size", 6)
		chip.z_index = 8
		_scene.add_child(chip)
		_friendly_cohort_tags.append(chip)
	for chip: Label in _friendly_cohort_tags:
		chip.hide()
	for cohort in cohorts:
		var revealed := AllyFormation.actors(_friendly_hp, cohort, cohorts, _friendly_focus, _friendly_counter_focus)
		_friendly_in_view.append_array(revealed)
		var present := 0
		for i in range(cohort, _friendly_hp.size(), cohorts):
			var rig := _friendly_rigs[i]
			var home := AllyFormation.home(_stage.size, _humanoid_size(figure_height, rig.neutral_art), cohort, revealed.find(i) == 1)
			rig.size = home.size
			rig.pivot_offset = Vector2(home.size.x * 0.5, home.size.y * 0.9)
			_friendly_homes[i] = home.position
			rig.position = home.position
			rig.visible = revealed.has(i)
			rig.z_index = 5 if i in [_friendly_focus, _friendly_counter_focus] else _friendly_depth(i)
			var meter := _friendly_life[i]
			meter.size = Vector2(clampf(home.size.x * 0.56, 10.0, 34.0), 3.0)
			meter.position = Vector2(home.get_center().x - meter.size.x * 0.5, home.end.y - 2.0)
			present += int(_friendly_hp[i] > 0)
		if present > revealed.size():
			var base := AllyFormation.home(_stage.size, _humanoid_size(figure_height, _friendly_rigs[revealed[0]].neutral_art), cohort, false)
			var chip := _friendly_cohort_tags[cohort]
			chip.text = "×%d" % present
			chip.reset_size()
			chip.position = Vector2(base.get_center().x - chip.size.x * 0.5, base.end.y + 3.0)
			chip.show()
	_refresh_friendly_badges()


func _foe_kind(slot: int) -> int:
	if not _skeleton_mode or slot < 0:
		return EnemyProfile.Kind.SHIELD
	var duel := _duel as ShieldSkeletonDuel
	return duel.opponents[slot].profile.kind if slot < duel.opponents.size() else EnemyProfile.Kind.SHIELD


func _foe_name(slot: int) -> String:
	if not _skeleton_mode:
		return "Жульбэн"
	var duel := _duel as ShieldSkeletonDuel
	return duel.opponents[slot].profile.title if slot >= 0 and slot < duel.opponents.size() else "Противник"


func _hero_contact() -> Vector2:
	# Pixel-space anchors follow the painted hand/torso at any viewport aspect.
	return _hero_home + _hero.size * Vector2(0.55, 0.39)


func _professor_contact() -> Vector2:
	if _skeleton_mode:
		return _skeleton.position + _skeleton.body_contact()
	return _professor_home + _professor.pose_origin() + Vector2(-72.0, -241.0) * _professor.pose_unit()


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
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 3)
	stack.add_child(heading)
	var display_name := DungeonStyle.label(title, 14, PAPER, true)
	display_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	display_name.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(display_name)
	var stance := DungeonStyle.label("", 10, GOLD, true)
	stance.hide()
	heading.add_child(stance)
	return {
		"name": display_name,
		"hp": _meter(stack, "Здоровье", accent, true),
		"stamina": _meter(stack, "Выносл.", STAMINA_COLOR),
		"calc": _meter(stack, "÷ Матем.", MAGIC_COLOR, false, true),
		"stance": stance,
	}


func _meter(parent: VBoxContainer, title: String, tint: Color, health := false, arcane := false) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var caption := DungeonStyle.label(title, 10, tint)
	caption.custom_minimum_size.x = 46.0
	row.add_child(caption)
	var bar: ProgressBar = HealthMeter.make(tint, 8, arcane) if health or arcane else DungeonStyle.bar(tint, 8)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(bar)
	var amount := DungeonStyle.label("", 10, PAPER)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.custom_minimum_size.x = 30.0
	row.add_child(amount)
	return {"row": row, "bar": bar, "amount": amount, "arcane": arcane}


func _add_action(action: int, title: String, hint: String, accent: Color) -> void:
	var button := _button(title, accent)
	button.tooltip_text = hint
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(_action.bind(action))
	if action == ProfessorDuel.Action.CAST:
		var hand := HBoxContainer.new()
		hand.size_flags_horizontal = SIZE_EXPAND_FILL
		hand.add_theme_constant_override("separation", 3)
		_action_grid.add_child(hand)
		button.name = "QuickCast"
		button.clip_text = true
		hand.add_child(button)
		_spell_more = _button("▾", accent)
		_spell_more.name = "ChooseSpell"
		_spell_more.custom_minimum_size.x = 40
		_spell_more.tooltip_text = "Выбрать заклинание · не тратит ход"
		_spell_more.pressed.connect(_show_quick_spell_menu)
		hand.add_child(_spell_more)
	else:
		_physical_actions.add_child(button)
	_buttons[action] = button


func _active_choice() -> bool:
	return _duel != null and not _playing and not _combat_inventory_open and _duel.phase == ProfessorDuel.Phase.CHOOSE


func _show_quick_spell_menu() -> void:
	if not _active_choice():
		return
	_spell_menu.clear()
	_spell_rows.clear()
	var categories := {"attack": "Атака", "defense": "Защита", "support": "Поддержка"}
	for category: String in categories:
		var added := false
		for spec: Dictionary in Knowledge.spell_specs():
			if spec["category"] != category:
				continue
			if not added:
				_spell_menu.add_separator(categories[category])
				added = true
			var id := _spell_rows.size()
			_spell_rows.append(spec)
			var cost := int(spec["cost"].get(Knowledge.MATH, 0))
			var rank := int(spec["requires"].get(Knowledge.MATH, 1))
			var selected: bool = _duel.spell_family == spec["id"] and _duel.spell_tier == int(spec["tier"])
			var title := "%s%s · %d маны" % ["• " if selected else "", Knowledge.spell_title(spec), cost]
			_spell_menu.add_item(title, id)
			var index := _spell_menu.item_count - 1
			_spell_menu.set_item_tooltip(index, "Рекомендуемый ранг Математики: %d. Ваш ранг: %d." % [rank, _duel.player_school_rank(Knowledge.MATH)])
			_spell_menu.set_item_disabled(index, not _duel.spell_can_prepare(spec["id"], spec["tier"]))
	_open_combat_popup(_spell_menu, _spell_more, 352)


func _select_quick_spell(index: int) -> void:
	if not _active_choice() or index < 0 or index >= _spell_rows.size():
		return
	var spec := _spell_rows[index]
	_duel.select_spell_family(spec["id"], spec["tier"], true)
	_update()


func _choose_healing_target() -> void:
	_heal_rows = _duel.healing_targets()
	_heal_menu.clear()
	_heal_menu.add_separator("Зелёный виток · выбери цель")
	var sides := {"self": "Вы", "ally": "Союзник", "enemy": "Враг"}
	for i in range(_heal_rows.size()):
		var target := _heal_rows[i]
		var health := "%d/%d" % [target["hp"], target["cap"]]
		_heal_menu.add_item("%s · %s · %s" % [sides[target["side"]], target["title"], health], i)
	_open_combat_popup(_heal_menu, _buttons[ProfessorDuel.Action.CAST] as Control, mini(_heal_rows.size() * 31 + 34, 400))


func _open_combat_popup(menu: PopupMenu, button: Control, height: int) -> void:
	var position := Vector2i(button.get_screen_position())
	var window_width := get_viewport().get_window().size.x
	var width := mini(314, maxi(200, window_width - 12))
	position.x = clampi(position.x, 6, maxi(6, window_width - width - 6))
	position.y = maxi(4, position.y - height)
	menu.max_size = Vector2i(width, height)
	menu.popup(Rect2i(position, Vector2i(width, height)))


func _confirm_healing_target(index: int) -> void:
	if not _active_choice() or index < 0 or index >= _heal_rows.size():
		return
	if _duel.select_healing_target(int(_heal_rows[index]["slot"])):
		_commit_action(ProfessorDuel.Action.CAST)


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
	var btn := DungeonStyle.button(title, 38, 13)
	Engraving.button(btn, false, false, 14)
	btn.add_theme_color_override("font_focus_color", accent.lightened(0.4))
	return btn


static func _load_art(path: String, fallback: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else load(fallback) as Texture2D


static func skeleton_backdrop(map: DungeonMap, cell: Vector2i) -> SkeletonBackdrop:
	# Presentation only. Use actual room geometry, with a local fallback for
	# unlabeled procedural tunnels and empty halls. Never alters combat state.
	var room_index: int = map.room_index_at.get(cell, -1)
	if room_index >= 0 and room_index < map.room_bounds.size():
		var extent: Vector2i = map.room_bounds[room_index].size
		if mini(extent.x, extent.y) <= 3:
			return SkeletonBackdrop.CORRIDOR
		if mini(extent.x, extent.y) >= 8 and extent.x * extent.y >= 80:
			return SkeletonBackdrop.HALL
		return SkeletonBackdrop.CRYPT
	var span := Vector2i.ONE
	for direction: Vector2i in DungeonMap.DIRECTIONS:
		for step in range(1, 8):
			if not map.is_surface(cell + direction * step):
				break
			span += direction.abs()
	if mini(span.x, span.y) <= 3:
		return SkeletonBackdrop.CORRIDOR
	if mini(span.x, span.y) >= 8 and span.x * span.y >= 80:
		return SkeletonBackdrop.HALL
	return SkeletonBackdrop.CRYPT


func _is_group() -> bool:
	return _duel is ShieldSkeletonDuel and (_duel as ShieldSkeletonDuel).is_group()


func _pick_stage_target(event: InputEvent) -> void:
	if not _active_choice():
		return
	var pointer := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pointer = event.position
	else:
		return
	var now := Time.get_ticks_msec()
	if now - _last_target_tap_at < 130 and _last_target_tap.distance_squared_to(pointer) < 20.0:
		return
	_last_target_tap_at = now
	_last_target_tap = pointer
	var local_point := (pointer - _scene.position) / _scene.scale
	if _pick_engraved_heal(local_point) or _stage_target_at(local_point):
		_stage.accept_event()


func _stage_target_at(local_point: Vector2) -> bool:
	if _playing or not _is_group() or _duel.phase != ProfessorDuel.Phase.CHOOSE:
		return false
	if _is_massive() and _fan_stack < 0:
		for stack in range(_stack_markers.size()):
			var marker := _stack_markers[stack]
			if marker.visible and Rect2(marker.position, marker.size).grow(6.0).has_point(local_point):
				_set_fan(stack)
				return true
	var closest := -1
	var distance := INF
	for slot in range(_slot_hp.size()):
		if _slot_hp[slot] <= 0 or (_fan_stack >= 0 and _stack_of(slot) != _fan_stack):
			continue
		var rig := _rigs[slot]
		var hitbox := Rect2(rig.position, rig.size)
		if hitbox.has_point(local_point):
			var center := rig.position + Vector2(rig.pose_origin().x, rig.size.y * 0.52)
			var candidate := center.distance_squared_to(local_point)
			if candidate < distance:
				distance = candidate
				closest = slot
	if closest < 0:
		if _fan_stack >= 0:
			_set_fan(-1)
			return true
		return false
	if _is_massive() and _fan_stack < 0:
		var stack := _stack_of(closest)
		if _stack_members(stack).size() > 1:
			_set_fan(stack)
			return true
	_pick_target(closest)
	return true


func _pick_target(slot: int) -> void:
	if _playing or not _is_group() or not (_duel as ShieldSkeletonDuel).select_target(slot):
		return
	if _fan_stack >= 0:
		_set_fan(-1)
	_show_slot(slot)
	_update()


func _show_slot(slot: int) -> void:
	_display_slot = slot
	_skeleton = _rigs[slot]
	if _is_group():
		var title := _foe_name(slot)
		# Preserve the familiar numbering for an all-shield patrol.
		(_right["name"] as Label).text = "%s %d" % ["Щитоносец" if ShieldSkeletonDuel._shield_only_kind((_duel as ShieldSkeletonDuel).opponents[slot]) else title, slot + 1]
		var hp := _slot_hp[slot]
		var maximum := (_duel as ShieldSkeletonDuel).opponents[slot].max_hp
		_set_meter(_right["hp"], hp, maximum)
		(_right["calc"]["row"] as Control).visible = (_duel as ShieldSkeletonDuel).opponents[slot].spell_reserve() > 0


func _refresh_targets() -> void:
	var group := _is_group()
	var massive := _is_massive()
	_target_row.visible = group and not massive
	for slot in range(_rigs.size()):
		var show_slot := group and slot < _slot_hp.size()
		var button: Button = _target_buttons[slot] if slot < _target_buttons.size() else null
		if button != null:
			button.visible = show_slot and not massive
		var is_fanned := _fan_stack >= 0 and massive and _stack_of(slot) == _fan_stack if show_slot else false
		var exposed := show_slot and not _playing and (_duel as ShieldSkeletonDuel).exposed_at(slot)
		_target_badges[slot].visible = show_slot and _slot_hp[slot] > 0 and (is_fanned or _slot_charge[slot] or exposed)
		if not show_slot:
			continue
		var hp := _slot_hp[slot]
		var selected := _display_slot == slot
		var threat := _slot_charge[slot]
		var icon := "!" if threat else ("+" if exposed else ("◆" if selected else "·"))
		var text := "%s %d · %d HP" % [icon, slot + 1, hp] if hp > 0 else "%d · пал" % (slot + 1)
		# Keep the roster truthful while the timeline plays, not just at round end.
		var edge := Color("#d98568") if threat else (BLUE if exposed else (GOLD if selected else EDGE))
		if button != null:
			button.text = text
			button.tooltip_text = "Готовит таран" if threat else ("Открыт для контрудара" if exposed else ("Под щитом" if _slot_guard[slot] else "Выбрать цель"))
			button.disabled = _playing or _duel.phase != ProfessorDuel.Phase.CHOOSE or hp <= 0
			var style := _panel(Color("#39303b") if selected else Color("#211d27"), edge, 2 if selected or threat else 1)
			button.add_theme_stylebox_override("normal", style)
			button.add_theme_stylebox_override("disabled", style)
			button.add_theme_color_override("font_disabled_color", edge if hp > 0 else MUTED)
		var badge := _target_badges[slot]
		badge.text = ("! " if threat else ("+ " if exposed else ("◆ " if selected and massive else ""))) + str(slot + 1)
		badge.add_theme_color_override("font_color", edge if selected or threat or exposed else Color("#d8cbb5"))


func present(duel: ProfessorDuel, backdrop := SkeletonBackdrop.CRYPT) -> void:
	_session += 1
	_playing = false
	_duel = duel
	_ground_roster.clear()
	_ground_due = 0.0
	_healing_slot = BattleInitiative.PLAYER
	_engraved.reset(duel)
	_combat_inventory_open = false
	_skeleton_mode = duel is ShieldSkeletonDuel
	_configure_friendlies(duel)
	_fan_stack = -1
	_active_rig_slot = -1
	var live := _skeleton_mode or duel is HostileResidentDuel
	var artwork_path: String = SKELETON_BACKDROPS[backdrop] if live else BG
	_artwork.texture = _load_art(artwork_path, BG)
	_display_slot = 0
	_skeleton = _rigs[0]
	_slot_hp.clear()
	_slot_charge.clear()
	_slot_guard.clear()
	if _is_group():
		for foe: EnemyState in (duel as ShieldSkeletonDuel).opponents:
			_slot_hp.append(foe.hp)
			_slot_charge.append(false)
			_slot_guard.append(false)
	while _rigs.size() < mini(MAX_CROWD, _slot_hp.size()):
		_add_rig(_rigs.size())
	for slot in range(_rigs.size()):
		var skin := _rigs[slot] as OutpostFoeAnimator
		skin.neutral_art = null
		if _skeleton_mode and slot < (duel as ShieldSkeletonDuel).opponents.size():
			var profile := (duel as ShieldSkeletonDuel).opponents[slot].profile
			skin.neutral_art = OutpostCombatArt.texture(profile.get_meta("art_id", ""))
		skin.configure(_foe_kind(slot))
		_rigs[slot].visible = _skeleton_mode and (slot == 0 or slot < _slot_hp.size())
	_set_wards({})
	_professor.visible = not _skeleton_mode
	_venue.text = "ПОДЗЕМЕЛЬЕ" if _skeleton_mode else "СТАРАЯ ЗАСТАВА"
	_nameplate.text = "БОЙ" if live else "СПАРРИНГ"
	(_right["name"] as Label).text = (duel as ShieldSkeletonDuel).enemy_state.profile.title if _skeleton_mode else "Профессор Жульбэн"
	(_right["calc"]["row"] as Control).visible = not _skeleton_mode or duel.professor_calc_max > 0
	_layout_stage()
	_answer.clear()
	_clear_feedback()
	_reset_visuals()
	_shown_events.clear()
	_hud_phase = ""
	_upper_result = duel.last_message if live else OPENING
	if _is_group():
		_show_slot(0)
		(_right["stamina"]["row"] as Control).hide()
	else:
		(_right["stamina"]["row"] as Control).show()
	show()
	_update()
	_set_crowd_focus()
	if _skeleton_mode and (duel as ShieldSkeletonDuel).initiative_enabled and not duel.last_exchange.is_empty():
		var field_duel := duel as ShieldSkeletonDuel
		_set_meter(_left["hp"], field_duel.opening_player_hp, duel.player_hp_max, duel.player_hp_max - field_duel.opening_wound_hp)
		_set_meter(_left["stamina"], (duel as ShieldSkeletonDuel).opening_player_stamina, duel.player_stamina_max)
		_present_exchange()
	elif duel is HostileResidentDuel and not duel.last_exchange.is_empty():
		var resident_duel := duel as HostileResidentDuel
		_set_meter(_left["hp"], resident_duel.opening_player_hp, duel.player_hp_max)
		_set_meter(_left["stamina"], resident_duel.opening_player_stamina, duel.player_stamina_max)
		_set_meter(_left["calc"], resident_duel.opening_player_calc, duel.player_calc_total(), duel.player_calc_max)
		_present_exchange()
	if not _skeleton_mode and not _playing:
		_professor.play(&"idle")


func _update() -> void:
	var choosing := _active_choice()
	var question := _duel.phase == ProfessorDuel.Phase.QUESTION and not _playing
	var reacting := _duel.phase == ProfessorDuel.Phase.REACTION and not _playing
	var ended := _is_finished() and not _playing
	var composing := question or reacting or (_playing and _question_box.visible)
	_status.text = _status_text()
	_refresh_targets()
	_status.add_theme_color_override("font_color", BLUE if question or reacting else GOLD)
	if not _playing:
		_sync_turn_horizon()
		_refresh_friendly_badges()
		_round.text = "%02d" % _duel.round_number
		_set_stance(_duel.player_guarding, _duel.professor_guarding, _duel.professor_charged)
		_sync_meters()
		_result.text = _upper_result
	_action_grid.visible = not composing and not ended
	# Inventory is reachable through the List menu, not an extra header badge.
	_combat_backpack.visible = _duel.combat_inventory_available()
	_combat_backpack.disabled = not choosing or not _duel.can_open_combat_inventory()
	for action: int in _buttons:
		_buttons[action].disabled = not choosing or not _duel.can_choose(action)
	var cast := _buttons[ProfessorDuel.Action.CAST] as Button
	var spec := _duel.selected_spell()
	cast.text = "%s · %d" % [Knowledge.spell_title(spec), _duel.cast_cost()]
	cast.tooltip_text = "%s  Ранг школы: %d." % [spec["description"], spec["requires"].get(Knowledge.MATH, 1)]
	if _duel.spell_family == "force" and _duel.player_calc < ProfessorDuel.FORCE_COST:
		cast.text = "Без заряда"
	cast.disabled = not choosing or not _duel.spell_can_prepare(_duel.spell_family, _duel.spell_tier)
	_spell_more.disabled = not choosing
	if not choosing:
		_spell_menu.hide()
		_heal_menu.hide()
		_roster.hide()
	if not composing:
		_engraved.clock(false)
	_question_box.visible = composing
	_clock_row.visible = question or reacting
	_clock_split.visible = reacting
	_answer_controls.visible = question or reacting or (_playing and _answer_controls.visible and composing)
	_answer.editable = question or reacting
	_send.disabled = not (question or reacting)
	for key: Button in _keypad_grid.get_children():
		key.disabled = not (question or reacting)
	_status.visible = composing
	_result.hide()
	if question or reacting:
		_question.text = _duel.question_prompt
	if not _incoming.is_empty():
		var count := int(_incoming.get("hops", 0))
		_rally_readout.text = "ОТРАЖЕНИЙ: %d" % count if count > 0 else "РЕАКЦИЯ · НЕ ТРАТИТ ХОД"
	else:
		_rally_readout.text = ""
	_rally_readout.visible = composing and not _rally_readout.text.is_empty()
	var live := _skeleton_mode or _duel is HostileResidentDuel
	_exit.text = ("Продолжить" if ended else "") if live else ("Вернуться к заставе" if ended else "Остановить спарринг")
	_exit.disabled = _playing
	_exit.visible = not composing and not ended and not live
	_outcome_panel.visible = ended
	if ended:
		_outcome_title.text = "Победа" if _duel.phase == ProfessorDuel.Phase.VICTORY else ("Путник пал" if live else "Спарринг окончен")
		_outcome_title.add_theme_color_override("font_color", Engraving.GOLD if _duel.phase == ProfessorDuel.Phase.VICTORY else Engraving.RED)
		_outcome_note.text = _status_text() if _upper_result.is_empty() else _upper_result
		_outcome_resources.text = "Здоровье  %s     Исчисление  %s" % [(_left["hp"]["amount"] as Label).text, (_left["calc"]["amount"] as Label).text]
		_outcome_exit.text = _exit.text
	var defense := _buttons[ProfessorDuel.Action.BLOCK] as Button
	defense.text = "Защита"
	defense.tooltip_text = "Блок и повышенный шанс уворота. После обмена: до +%d выносливости." % ProfessorDuel.DEFENSE_RECOVERY
	if _skeleton_mode and (_duel as ShieldSkeletonDuel).player_grabbed():
		defense.text = "Вырваться"
		defense.tooltip_text = "Освободиться из хватки за %d выносливости." % ShieldSkeletonDuel.GRAB_ESCAPE_COST
		if choosing:
			_result.text = "В хватке! Вырваться за %d выносливости или дождаться удара союзника." % ShieldSkeletonDuel.GRAB_ESCAPE_COST
	if choosing and not (_skeleton_mode and (_duel as ShieldSkeletonDuel).player_grabbed()):
		if _skeleton_mode:
			var duel := _duel as ShieldSkeletonDuel
			var threats := _slot_charge.count(true) if _is_group() else int(_duel.professor_charged)
			if threats > 0:
				_result.text = "Таран ×%d: сбейте магией или примите в защите (−%d выносливости за таран)." % [threats, ShieldSkeletonDuel.BRACE_COST]
				if _duel.player_stamina < ShieldSkeletonDuel.BRACE_COST:
					_result.text = "Таран ×%d: не хватит сил удержать удар. Можно уклониться в защите или сбить магией." % threats
				elif _duel.player_stamina < threats * ShieldSkeletonDuel.BRACE_COST:
					_result.text += " На все тараны сил не хватит."
				if duel.exposed_at(duel.selected_slot):
					_result.text += " Выбранная цель открыта для контрудара."
			elif duel.exposed_at(duel.selected_slot):
				_result.text = "Щитоносец открыт! Сейчас обычный удар станет контрударом."
			elif _is_group():
				for slot in range(duel.opponents.size()):
					if duel.exposed_at(slot):
						_result.text = "Щитоносец %d открыт для контрудара." % (slot + 1)
						break
		elif _duel.professor_charged:
			_result.text = "Жульбэн зарядил тяжёлый удар. " + _upper_result
		elif _duel.professor_guarding:
			_result.text = "Жульбэн под щитом. " + _upper_result

	if choosing and _skeleton_mode and (_duel as ShieldSkeletonDuel).guard_returned_without_attack():
		_result.text = "Защита принята. По инициативе у тебя ещё ход; противник пока не атаковал."
	_refresh_engraved_choice()
	if not _playing:
		_ground_roster = _duel.healing_targets()


func _set_stance(player_guarding: bool, professor_guarding: bool, professor_charged: bool) -> void:
	var left: Label = _left["stance"]
	var right: Label = _right["stance"]
	left.text = "ЗАЩИТА" if player_guarding else ""
	right.text = ("БЛОКАДА" if _skeleton_mode else "ЗАРЯД") if professor_charged else ("ЩИТ" if professor_guarding else "")
	left.visible = player_guarding
	right.visible = professor_charged or professor_guarding


func _event_hud(entry: Dictionary) -> void:
	_set_stance(bool(entry.get("player_guarding", false)), bool(entry.get("professor_guarding", false)), bool(entry.get("professor_charged", false)))
	_set_meter(_left["stamina"], int(entry.get("player_stamina", _duel.player_stamina)), _duel.player_stamina_max)
	_set_meter(_left["calc"], int(entry.get("player_calc", _duel.player_calc)), _duel.player_calc_total(), _duel.player_calc_max)
	_set_meter(_right["stamina"], int(entry.get("professor_stamina", _duel.professor_stamina)), int(entry.get("professor_stamina_max", _duel.professor_stamina_max)))
	_set_meter(_right["calc"], int(entry.get("professor_calc", _duel.professor_calc)), _duel.professor_calc_max)


func _sync_meters() -> void:
	var cap := _duel.player_hp_max - _duel.wound_hp
	_set_meter(_left["hp"], _duel.player_hp, _duel.player_hp_max, cap)
	_set_meter(_left["stamina"], _duel.player_stamina, _duel.player_stamina_max)
	_set_meter(_left["calc"], _duel.player_calc, _duel.player_calc_total(), _duel.player_calc_max)
	_set_meter(_right["hp"], _duel.professor_hp, _duel.professor_hp_max)
	_set_meter(_right["stamina"], _duel.professor_stamina, _duel.professor_stamina_max)
	_set_meter(_right["calc"], _duel.professor_calc, _duel.professor_calc_max)


func _set_meter(meter: Dictionary, amount: int, maximum: int, cap := -1) -> void:
	var bar: ProgressBar = meter["bar"]
	var limit := maximum if cap < 0 else cap
	if bar is HealthMeter:
		(bar as HealthMeter).set_health(amount, maximum, limit)
	else:
		bar.max_value = maximum
		bar.value = amount
	var detail: Label = meter["amount"]
	detail.text = HealthMeter.amount_text(amount, maximum, limit)
	detail.tooltip_text = ""
	if limit < maximum:
		var reason := "Исчисление заблокировано" if meter.get("arcane", false) else "Тяжёлые ранения"
		detail.tooltip_text = "%s: −%d к максимуму" % [reason, maximum - limit]
	_engraved.resources([_left["hp"]["amount"], _left["stamina"]["amount"], _left["calc"]["amount"]])


func _change_visible_hp(actor: String, amount: int) -> void:
	var meter: Dictionary = (_left if actor == "player" else _right)["hp"]
	var bar: ProgressBar = meter["bar"]
	var maximum := int(bar.max_value)
	var cap := (bar as HealthMeter)._effective if bar is HealthMeter else maximum
	_set_meter(meter, clampi(int(bar.value) + amount, 0, cap), maximum, cap)
	if _is_group() and actor != "player":
		_slot_hp[_display_slot] = int(bar.value)
		_refresh_targets()


func _status_text() -> String:
	if _playing:
		return _hud_phase if not _hud_phase.is_empty() else "ОБМЕН ПРИЁМАМИ"
	match _duel.phase:
		ProfessorDuel.Phase.VICTORY:
			if _duel is HostileResidentDuel:
				return "ЖУЛЬБЭН ПОВЕРЖЕН"
			if not _skeleton_mode:
				return "Спарринг выигран"
			return "ПРОТИВНИКИ ПОВЕРЖЕНЫ" if _is_group() else "ПРОТИВНИК ПОВЕРЖЁН"
		ProfessorDuel.Phase.DEFEAT:
			return "ПУТНИК ПАЛ" if _skeleton_mode or _duel is HostileResidentDuel else "Профессор остановил бой"
		ProfessorDuel.Phase.REACTION: return "ОТРАЖЕНИЕ"
		ProfessorDuel.Phase.QUESTION: return "ИСЧИСЛЕНИЕ" if _duel.spell_family == "force" else Knowledge.spell_title(_duel.selected_spell()).to_upper()
	return "ВАШ ХОД"


func _is_finished() -> bool:
	return _duel.phase in [ProfessorDuel.Phase.VICTORY, ProfessorDuel.Phase.DEFEAT]


func pause_for_combat_inventory() -> bool:
	if not _active_choice() or not _duel.can_open_combat_inventory():
		return false
	_combat_inventory_open = true
	_update()
	return true


func resume_from_combat_inventory() -> void:
	if _combat_inventory_open:
		_combat_inventory_open = false
		_update()


func confirm_combat_medkit() -> bool:
	if _duel == null or _playing or not _combat_inventory_open or not _duel.use_combat_medkit():
		return false
	_combat_inventory_open = false
	_present_exchange()
	return true


func _action(action: int) -> void:
	if action == ProfessorDuel.Action.CAST and _active_choice() and _duel.spell_family == "heal":
		if _duel.spell_can_prepare(_duel.spell_family, _duel.spell_tier):
			_choose_healing_target()
		return
	_commit_action(action)


func _commit_action(action: int) -> void:
	if not _active_choice():
		return
	if _fan_stack >= 0:
		_set_fan(-1, false)
	if not _duel.choose(action):
		return
	_deadline_ms = -1
	if _duel.phase == ProfessorDuel.Phase.QUESTION:
		_question_action = action
		_answer.clear()
		if action == ProfessorDuel.Action.CAST:
			_hero.play_pose(&"cast", 0.0)
			_cast_camera_started_at = Time.get_ticks_msec()
			_kick(Vector2.RIGHT, 0.16)
		_begin_deadline(_duel.question_duration_ms)
		_update()
		if not OS.has_feature("mobile"):
			_answer.grab_focus()
	else:
		_present_exchange()


func _keypad(mark: String) -> void:
	if _deadline_ms < 0 or not _answer.editable:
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


func _begin_deadline(duration: int) -> void:
	_deadline_total = maxi(1, duration)
	_deadline_ms = Time.get_ticks_msec() + _deadline_total
	_answer.remove_theme_color_override("font_color")
	_update_clock(_deadline_total)


func _update_clock(remaining_ms: int) -> void:
	var ratio := clampf(float(remaining_ms) / _deadline_total, 0.0, 1.0)
	var tone := MAGIC_COLOR.lerp(URGENT, smoothstep(0.0, 0.83, 1.0 - ratio))
	if _duel.phase == ProfessorDuel.Phase.REACTION:
		var early := remaining_ms * 2 > _deadline_total
		tone = COUNTER_EARLY if early else COUNTER_LATE.lerp(URGENT, 1.0 - smoothstep(0.05, 0.28, ratio))
		_status.text = "ОТРАЖЕНИЕ" if early else "ПОГЛОЩЕНИЕ"
		_status.add_theme_color_override("font_color", tone)
	_clock_bar.value = ratio
	_clock_fill.bg_color = tone
	_clock_readout.text = "%.1f с" % (ceilf(float(maxi(0, remaining_ms)) / 100.0) / 10.0)
	_clock_readout.add_theme_color_override("font_color", tone)
	_engraved.clock(true, ratio, _clock_readout.text, tone)


func _send_answer(value: String) -> void:
	if _duel == null or _playing or _duel.phase not in [ProfessorDuel.Phase.QUESTION, ProfessorDuel.Phase.REACTION] or _deadline_ms < 0:
		return
	var now := Time.get_ticks_msec()
	if now >= _deadline_ms:
		if _duel.expire_question():
			_finish_question()
		return
	if not _duel.answer(value, _deadline_total - (_deadline_ms - now)):
		_answer.add_theme_color_override("font_color", URGENT)
		return
	_finish_question()


func _finish_question() -> void:
	_deadline_ms = -1
	_answer.release_focus()
	_present_exchange()


func _process(delta: float) -> void:
	if _duel == null or not is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if _deadline_ms >= 0:
		var remaining := _deadline_ms - now
		_update_clock(remaining)
		if remaining <= 0 and _duel.expire_question():
			_finish_question()
	if not _playing and _duel.phase == ProfessorDuel.Phase.REACTION and not _incoming.is_empty():
		var target := _hero_contact()
		var ratio := clampf(float(_deadline_ms - now) / _deadline_total, 0.0, 1.0)
		# Approaching the reaction plane is visual only, but the pressure reads clearly.
		var desired := _bolt_from.lerp(target, lerpf(0.72, 0.94, pow(1.0 - ratio, 1.38)))
		_bolt = _bolt.lerp(desired, 1.0 - exp(-10.0 * delta))
		_projectile.appear(_bolt_from, _bolt, 0.72 if _incoming.get("weak", false) else 1.0)
		_focus(_hero_contact().lerp(_bolt, 0.46), 0.89)
	elif not _playing and _duel.phase == ProfessorDuel.Phase.QUESTION and _question_action == ProfessorDuel.Action.CAST:
		var age := float(now - _cast_camera_started_at) * 0.001
		var grow := smoothstep(0.0, 0.29, age)
		if _duel.spell_family == "force":
			_projectile.gather(_hero.palm_origin(), 0.30 + 0.70 * grow)
			_focus(_hero_contact(), 0.77 * grow)
			if _skeleton_mode:
				if not _is_group():
					_skeleton.modulate.a = 1.0 - grow
			else:
				_professor.modulate.a = 1.0 - grow
		else:
			_focus(_hero_contact(), 0.26 * grow)
	if _skeleton_mode and _playing and _enemy_book_event.get("kind") == "ram":
		var runner := _professor_contact() - Vector2(_skeleton.book_displacement(), 0.0)
		var defender := BattleInitiative.friendly_index(int(_enemy_book_event.get("target_slot", -1)))
		var impact := _friendly_point(defender) if defender >= 0 and defender < _friendly_hp.size() else _hero_contact()
		_focus(runner.lerp(impact, 0.31), 0.28 + 0.39 * smoothstep(0.0, maxf(1.0, _skeleton.book_advance), _skeleton.book_displacement()))
	if _is_group():
		for slot in range(_slot_hp.size()):
			var rig := _rigs[slot]
			var badge := _target_badges[slot]
			var offset := Vector2(rig.pose_origin().x - badge.size.x * 0.5, rig.size.y * 0.07)
			if _is_massive() and _fan_stack < 0:
				offset.y -= 9.0
			badge.position = rig.position + offset
	for stack in range(_stack_markers.size()):
		var marker := _stack_markers[stack]
		marker.hide()
		if not _is_massive() or stack >= _stack_count() or _fan_stack == stack:
			continue
		var members := _stack_members(stack)
		if members.size() > 1:
			var leader := _rigs[members[-1]]
			marker.text = "×%d" % members.size()
			marker.position = Vector2(leader.position.x + leader.size.x * 0.55 - marker.size.x * 0.5,
				leader.position.y + leader.size.y * 0.99)
			marker.show()
	_ground_due -= delta
	if _ground_due <= 0.0:
		_ground_due = 1.0 / 30.0
		_sync_ground_telemetry()
	_apply_camera(delta)


func _present_exchange() -> void:
	if _fan_stack >= 0 or (_fan_motion != null and _fan_motion.is_running()):
		_set_fan(-1, false)
	_playing = true
	_deadline_ms = -1
	var token := _session
	var events: Array = _duel.last_exchange.duplicate(true)
	if _is_group():
		# Once the answer is resolved, do not leave a frozen keypad in the enemy phase.
		_question_box.hide()
	_update()
	for entry: Dictionary in events:
		if token != _session or not is_inside_tree():
			return
		var actor := str(entry.get("actor", "player"))
		var kind := str(entry.get("kind", ""))
		var source_slot := int(entry.get("source_slot", -1))
		var target_slot := int(entry.get("target_slot", -1))
		var friendly := -3 - source_slot if source_slot <= -3 else (-3 - target_slot if target_slot <= -3 else -1)
		var partner := -3 - target_slot if source_slot <= -3 and target_slot <= -3 else -1
		if entry.has("upcoming_turns"):
			_set_turn_horizon(entry["upcoming_turns"])
		if _is_group():
			_show_slot(int(entry.get("enemy_slot", 0)))
			_slot_charge[_display_slot] = bool(entry["professor_charged"])
			_slot_guard[_display_slot] = bool(entry["professor_guarding"])
			_set_crowd_focus(_display_slot if actor in ["professor", "ally"] or kind in ["strike", "spell"] else -1, friendly, partner)
			_refresh_targets()
		elif friendly >= 0 or _friendly_focus >= 0:
			_set_crowd_focus(-1, friendly, partner)
		_hud_phase = ("%s · ХОД" % _foe_name(_display_slot).to_upper()) if actor == "professor" else "ВАШ ХОД"
		if actor == "ally" and friendly >= 0 and friendly < _friendly_hp.size():
			_hud_phase = "ХОД СОЮЗНИКА"
		_status.text = _hud_phase
		_shown_events.append(entry.duplicate(true))
		if _shown_events.size() > 96:
			_shown_events.pop_front()
		_event_hud(entry)
		match kind:
			"ward", "captain_sweep":
				await _play_captain(entry)
			"strike", "book":
				if actor == "ally":
					await _play_friendly_book(entry)
				else:
					await _play_physical(entry)
			"sword", "shield_bash", "ram":
				if actor == "ally":
					await _play_friendly_book(entry)
				else:
					await _play_skeleton_strike(entry)
			"bite", "arm_throw", "arm_collect", "palm", "sweep", "grab", "slam":
				await _play_outpost_attack(entry)
			"break_grab", "dark_heal", "raise_prepare", "raise", "raise_cancel", "stagger", "confused":
				await _play_outpost_support(entry)
			"blockade":
				await _play_blockade()
			"reassemble":
				_status.text = "ЩИТОНОСЕЦ СОБИРАЕТСЯ"
				await get_tree().create_timer(0.16).timeout
			"spell":
				if bool(entry.get("npc_rally", false)) or actor == "ally":
					await _play_npc_spell(entry)
				else:
					await _play_spell(entry)
			"green_whorl":
				await _play_green_whorl(entry)
			"starfall":
				await _play_starfall(entry)
			"fizzle":
				await _play_fizzle()
			"medkit":
				await _play_combat_medkit(entry)
			"guard", "heal", "rest", "charge":
				if actor == "ally":
					await _play_friendly_support(entry)
				else:
					await _play_support(entry)
		if token != _session:
			return
		if entry.has("wards"):
			_set_wards(entry.wards)
			for slot in entry.ward_breaks:
				var point := _outpost_contact({"target_slot": slot})
				_accent(point, Vector2.UP, &"block")
				_float_feedback("Щит снят", 0, CombatWard.COLORS[entry.ward_breaks[slot]], point)
		await _wait_for_heavy_foe()
		if token != _session:
			return
		var restored := int(entry.get("defense_recovery", 0))
		if restored > 0:
			_set_meter(_left["stamina"], int(entry["stamina_after_defense"]), _duel.player_stamina_max)
			_float_feedback("+%d выносливости" % restored, PLAYER_X, STAMINA_COLOR)
			_accent(_hero_contact(), Vector2.UP, &"breath", 0.68)
	if token != _session:
		return
	if _duel.phase != ProfessorDuel.Phase.REACTION and _focus_strength > 0.04:
		await _ease_focus(_stage.size * 0.5, 0.0, 0.20)
		if token != _session:
			return
	_playing = false
	if _skeleton_mode:
		for i in range(_friendly_hp.size()):
			_friendly_hp[i] = (_duel as ShieldSkeletonDuel).friendly_actors[i].hp
	_set_crowd_focus()
	_layout_friendlies(_friendly_height)
	if _is_group():
		_show_slot((_duel as ShieldSkeletonDuel).selected_slot)
	_professor.modulate.a = 1.0
	_skeleton.modulate.a = 1.0
	if _duel.phase == ProfessorDuel.Phase.REACTION:
		_answer.clear()
	else:
		if _duel.phase == ProfessorDuel.Phase.DEFEAT:
			_hero.play_pose(&"down", 0.0)
		else:
			_hero.play_pose(&"idle")
		if not _skeleton_mode and _duel.phase == ProfessorDuel.Phase.VICTORY:
			_professor.play(&"down")
		_focus(_stage.size * 0.5, 0.0)
	_hud_phase = ""
	_upper_result = _duel.last_message
	if _is_group() and not _is_finished():
		var ready := _slot_charge.count(true)
		_upper_result = "Готовят таран: %d. Выберите цель или поставьте блок." % ready if ready > 0 else "Выберите цель и действие. Следующие ходы показаны над ареной." if (_duel as ShieldSkeletonDuel).initiative_enabled else "Выберите цель и действие. Затем ходят все оставшиеся щитоносцы."
	_update()
	if _duel.phase == ProfessorDuel.Phase.REACTION:
		_begin_deadline(_duel.question_duration_ms)
		if not OS.has_feature("mobile"):
			_answer.grab_focus()


func _play_friendly_book(entry: Dictionary) -> void:
	var index := -3 - int(entry["source_slot"])
	if index < 0 or index >= _friendly_hp.size() or not _friendly_rigs[index].visible:
		return
	var rig := _friendly_rigs[index]
	var home := _friendly_homes[index]
	var target := _professor_contact()
	var hand := _friendly_point(index)
	var gap := target - hand
	var margin := rig.size.x * 0.38
	if rig.neutral_art != null and (_duel as ShieldSkeletonDuel).friendly_actors[index].role_id == "guard":
		var feet := rig.get_transform() * rig.pose_origin()
		# The redrawn contact cel's blade tip lies 92 sheet pixels in
		# front of the foot anchor. Mirror it naturally for an ally.
		margin = maxf(rig.size.x * 0.46, 92.0 * OutpostCombatArt.cel_unit(rig, rig.neutral_art) - (hand.x - feet.x) - 3.0)
	var advance := Vector2(maxf(0.0, gap.x - margin), gap.y * 0.7)
	await _ease_focus(target.lerp(_friendly_center(index), 0.45), 0.22, 0.15)
	rig.set_neutral_stride(true)
	var lunge := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	lunge.tween_property(rig, "position", home + advance, 0.21 if rig.neutral_art != null else 0.16)
	await lunge.finished
	rig.set_neutral_stride(false)
	_friendly_swing = entry
	rig.play(&"book")
	await rig.finished
	_friendly_swing = {}
	rig.set_neutral_stride(true)
	var recover := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	recover.tween_property(rig, "position", home, 0.22 if rig.neutral_art != null else 0.18)
	await recover.finished
	rig.set_neutral_stride(false)


func _on_friendly_release(state: StringName) -> void:
	if state == &"sweep":
		_accents.play_swing()
	elif not _friendly_swing.is_empty():
		var ally := BattleInitiative.friendly_index(int(_friendly_swing.get("source_slot", -1)))
		if ally >= 0 and (_duel as ShieldSkeletonDuel).friendly_actors[ally].role_id == "guard":
			_accents.play_swing()


func _on_friendly_book(kind: StringName) -> void:
	if kind != &"book" or _friendly_swing.is_empty():
		return
	var entry := _friendly_swing
	_friendly_swing = {}
	var point := _professor_contact()
	var damage := int(entry.get("damage", 0))
	var blocked: bool = entry.get("outcome") == "block"
	var role := (_duel as ShieldSkeletonDuel).friendly_actors[BattleInitiative.friendly_index(int(entry.source_slot))].role_id
	var fx := &"block" if blocked else (&"blade" if role == "guard" else (&"palm" if not role.is_empty() else &"book"))
	var charged := bool(entry.get("charged", false))
	if damage > 0 or blocked:
		_accent(point, Vector2.RIGHT, fx, 1.35 if charged else 1.05)
	_kick(Vector2.RIGHT, 0.75 if charged and damage > 0 else (0.55 if damage > 0 else 0.35))
	_float_feedback("Блок" if blocked else ("−%d" % damage if damage > 0 else "Уворот"), _stage_uv(point).x, BLUE)
	if damage > 0:
		_change_visible_hp("professor", -damage)
		_foe_reaction(_display_slot, Vector2.RIGHT, entry)


func _play_npc_spell(entry: Dictionary) -> void:
	var style := str(entry.get("spell_style", "force"))
	_projectile.set_style(style)
	var source := BattleInitiative.friendly_index(int(entry["source_slot"]))
	var defender := BattleInitiative.friendly_index(int(entry["target_slot"]))
	var hops := int(entry.get("hops", 0))
	var spell_id := int(entry.get("spell_id", -1))
	var first := hops == 0 or spell_id != _npc_rally_id
	var target := _friendly_point(defender) if defender >= 0 else _professor_contact()
	var origin := _npc_rally_origin
	if first:
		_npc_rally_id = spell_id
		_status.text = "ИСЧИСЛЕНИЕ"
		if source >= 0:
			var rig := _friendly_rigs[source]
			if not rig.visible:
				return
			_focus(_friendly_center(source), 0.43)
			rig.play(&"cast")
			await rig.force_released
			origin = rig.get_transform() * (rig.release_origin() - rig.position)
		else:
			origin = _launch("professor")
			_focus(origin, 0.38)
			if _skeleton.neutral_art != null:
				_skeleton.play(&"cast")
				await _skeleton.force_released
			else:
				_skeleton.play(&"cast" if _foe_kind(_display_slot) != EnemyProfile.Kind.SHIELD else &"brace")
				await get_tree().create_timer(0.20).timeout
	var direction := origin.direction_to(target)
	_projectile.set_rally_depth(hops)
	if first:
		_projectile.appear(origin, origin, 1.03)
		_accent(origin, direction, &"launch", 1.08)
		_kick(-direction, 0.51)
	var shot := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	shot.tween_method(func(t: float) -> void:
		var point := origin.lerp(target, t)
		_projectile.appear(origin, point, 1.03)
		_focus(point.lerp(target, 0.20), lerpf(0.42, 0.76, t))
	, 0.0, 1.0, 0.28 if first else 0.18)
	await shot.finished
	var outcome := str(entry.get("outcome", "hit"))
	if outcome in ["reflect", "dispel"]:
		if defender >= 0:
			_friendly_rigs[defender].play(&"reflect" if outcome == "reflect" else &"absorb")
		else:
			_skeleton.play((&"reflect" if outcome == "reflect" else &"absorb") if _skeleton.neutral_art != null else &"brace")
		if outcome == "reflect":
			_status.text = "ОТРАЖЕНО · %d" % (hops + 1)
			_npc_rally_origin = target
			_projectile.redirect(target, -direction, hops + 1)
			_accent(target, -direction, &"reflect")
			_kick(-direction, 0.53)
		else:
			_status.text = "СНАРЯД РАССЕЯН"
			_projectile.burst(target, true)
			_accent(target, direction, &"absorb")
			_kick(direction, 0.35)
		_focus(target, 0.77)
		await get_tree().create_timer(0.12 if outcome == "reflect" else 0.23).timeout
		return

	var damage := int(entry.get("damage", 0))
	_status.text = "БЛОКАДА СОРВАНА" if bool(entry.get("interrupted", false)) else "ИСЧИСЛЕНИЕ · ПОПАДАНИЕ"
	_projectile.burst(target, false)
	_accent(target, direction, &"darkness" if style == "darkness" else (&"mud" if style == "mud" else &"force"), 1.10)
	if defender >= 0:
		_friendly_hit(defender, entry, direction)
		await get_tree().create_timer(0.26).timeout
	else:
		_change_visible_hp("professor", -damage)
		_float_feedback("−%d" % damage, PROFESSOR_X, BLUE)
		if bool(entry.get("interrupted", false)):
			_float_feedback("Блокада сорвана", PROFESSOR_X, BLUE)
		_foe_reaction(_display_slot, direction, entry)
		await get_tree().create_timer(0.038).timeout
		_kick(direction, 0.97 if _powerful_reaction(entry) else 0.63)
		await _wait_for_heavy_foe()
		await get_tree().create_timer(0.16).timeout
	await _ease_focus(_stage.size * 0.5, 0.0, 0.21)

func _outpost_contact(entry: Dictionary) -> Vector2:
	var target := int(entry.get("target_slot", BattleInitiative.PLAYER))
	var friendly := BattleInitiative.friendly_index(target)
	if friendly >= 0 and friendly < _friendly_hp.size():
		return _friendly_point(friendly)
	if target >= 0 and target < _rigs.size():
		return _rigs[target].position + _rigs[target].body_contact()
	return _hero_contact()


func _play_outpost_attack(entry: Dictionary) -> void:
	var slot := int(entry.get("source_slot", _display_slot))
	if slot < 0 or slot >= _rigs.size():
		return
	var kind := str(entry["kind"])
	var rig := _rigs[slot]
	var home := rig.position
	var contact := _outpost_contact(entry)
	var from := rig.position + rig.body_contact()
	var target_ally := BattleInitiative.friendly_index(int(entry.get("target_slot", -1)))
	var label := {"bite": "УКУС", "arm_throw": "ЛОВИ РУКУ!", "arm_collect": "ЗАБИРАЕТ РУКУ",
		"palm": "ТЯЖЁЛАЯ ЛАДОНЬ", "sweep": "ШИРОКИЙ ВЗМАХ", "grab": "ХВАТКА", "slam": "УДАР О ПОЛ"}
	_status.text = str(label[kind])
	_focus(from.lerp(contact, 0.36), 0.45 if _foe_kind(slot) == EnemyProfile.Kind.DROWNED else 0.25)
	if kind == "arm_collect":
		var fallen: OutpostArmProp = _fallen_arms.get(slot)
		if is_instance_valid(fallen):
			var advance := create_tween().set_trans(Tween.TRANS_SINE)
			advance.tween_property(rig, "position", home + (fallen.position - from) * 0.82, 0.24)
			await advance.finished
			rig.play(&"arm_collect")
			await get_tree().create_timer(0.24).timeout
			_fallen_arms.erase(slot)
			fallen.queue_free()
			var back := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			back.tween_property(rig, "position", home, 0.26)
			await back.finished
		else:
			rig.play(&"arm_collect")
			await rig.finished
		return
	var secondary := kind == "sweep" and int(entry.get("sweep_index", 0)) > 0
	if not secondary:
		rig.play(StringName(kind))
		if kind == "arm_throw":
			await rig.force_released
			var arm := OutpostArmProp.new()
			arm.z_index = 9
			_scene.add_child(arm)
			arm.position = from
			if _fallen_arms.has(slot) and is_instance_valid(_fallen_arms[slot]):
				_fallen_arms[slot].queue_free()
			_fallen_arms[slot] = arm
			var pitch := create_tween()
			pitch.tween_method(func(t: float) -> void:
				arm.position = from.lerp(contact, t) + Vector2.UP * sin(PI * t) * 25.0
				arm.rotation = t * TAU * 1.4
			, 0.0, 1.0, 0.29)
			await pitch.finished
			var settle := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			settle.tween_property(arm, "position", Vector2(contact.x, _shadow_home.y - 5.0), 0.19)
			settle.parallel().tween_property(arm, "rotation", TAU * 1.7, 0.19)
		else:
			var shift := (contact - from) * (0.82 if kind == "bite" else 0.62)
			var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_property(rig, "position", home + shift,
				0.10 if kind == "bite" else (0.24 if kind == "slam" else 0.20))
			await tween.finished
			if kind not in ["bite", "palm"]:
				await get_tree().create_timer(0.075 if kind != "slam" else 0.10).timeout
			rig.hold_contact(0.055 if kind == "slam" else (0.015 if kind == "bite" else 0.03))
	var amount := int(entry.get("damage", 0))
	if kind == "grab":
		if amount > 0 or entry.get("outcome", "") in ["hit", "grab"]:
			_accent(contact, Vector2.LEFT, &"palm", 0.86)
			_float_feedback("В хватке", _stage_uv(contact).x, GOLD, contact)
	else:
		var heavy := kind in ["slam", "sweep"]
		if heavy:
			_accent(contact + Vector2.DOWN * 10.0, Vector2.LEFT, &"dust", 1.35)
			if amount > 0:
				_accent(contact, Vector2.LEFT, &"blood", 1.18)
		if target_ally >= 0 and target_ally < _friendly_hp.size():
			_friendly_hit(target_ally, entry)
		else:
			_physical_contact(entry)
		if kind == "slam" and amount > 0:
			_kick(Vector2(-0.4, 1.0), 1.07, 0.84 if target_ally < 0 else 0.0)
	if not secondary and kind != "arm_throw":
		var retract := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		retract.tween_property(rig, "position", home, 0.12 if kind == "bite" else 0.23)
		await retract.finished


func _play_outpost_support(entry: Dictionary) -> void:
	var kind := str(entry["kind"])
	var source := int(entry.get("source_slot", _display_slot))
	var target := int(entry.get("target_slot", source))
	var focus := _outpost_contact(entry)
	var words := {"break_grab": "ВЫРВАЛСЯ", "dark_heal": "ТЁМНОЕ ЛЕЧЕНИЕ",
		"raise_prepare": "ГОТОВИТ ВОСКРЕШЕНИЕ", "raise": "ВОСКРЕШЕНИЕ", "raise_cancel": "ОБРЯД СОРВАН",
		"stagger": "ПРОПУСК ХОДА", "confused": "ПОМРАЧЕНИЕ"}
	_status.text = str(words[kind])
	if source >= 0 and source < _rigs.size():
		_rigs[source].play(StringName(kind) if kind != "confused" else &"stagger")
	if kind == "break_grab":
		var freed := int(entry.get("freed_slot", BattleInitiative.PLAYER))
		var freed_ally := BattleInitiative.friendly_index(freed)
		var point := _hero_contact()
		if freed_ally >= 0 and freed_ally < _friendly_rigs.size():
			_friendly_rigs[freed_ally].play(&"dodge")
			point = _friendly_point(freed_ally)
		else:
			_hero.play_pose(&"dodge", 0.30)
		_accent(point, Vector2.UP, &"counter")
		_float_feedback("Хватка сорвана", _stage_uv(point).x, GOLD, point)
	elif kind == "raise_cancel":
		_accent(focus, Vector2.UP, &"fizzle", 0.92)
		_float_feedback("Обряд сорван", _stage_uv(focus).x, GOLD, focus)
	elif kind in ["dark_heal", "raise_prepare", "raise"]:
		var power := 1.25 if kind == "raise" else 0.9
		_focus(focus, 0.43)
		_accent(focus, Vector2.UP, &"darkness", power)
		if kind != "raise_prepare" and target >= 0 and target < _rigs.size():
			var hp_after: Array = entry.get("enemy_hp", [])
			var amount := int(entry.get("amount", 0))
			var foe := (_duel as ShieldSkeletonDuel).opponents[target]
			var hp := int(hp_after[target]) if target < hp_after.size() else foe.hp
			if _is_group() and target < _slot_hp.size():
				_slot_hp[target] = hp
			if kind == "raise":
				var revived := _rigs[target]
				revived.reset()
				revived.show()
				revived.modulate.a = 0.12
				var restore := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				restore.tween_property(revived, "modulate:a", 1.0, 0.38)
				_accent(focus, Vector2.UP, &"bone", 1.35)
			_float_feedback("В строю" if kind == "raise" else "+%d HP" % amount, _stage_uv(focus).x, BLUE, focus)
			if _display_slot == target:
				_set_meter(_right["hp"], hp, foe.max_hp)
			_refresh_targets()
	else:
		_float_feedback("Пропускает ход" if kind == "stagger" else "Бьёт своего!", _stage_uv(focus).x, GOLD, focus)
		if kind == "confused" and int(entry.get("damage", 0)) > 0:
			var friendly := BattleInitiative.friendly_index(target)
			if source == BattleInitiative.PLAYER:
				_hero.play_pose(&"strike", 0.39)
			elif source <= -3 and BattleInitiative.friendly_index(source) < _friendly_rigs.size():
				_friendly_rigs[BattleInitiative.friendly_index(source)].play(&"book")
			await get_tree().create_timer(0.17).timeout
			var launch := _outpost_contact({"target_slot": source}).direction_to(focus)
			if friendly >= 0 and friendly < _friendly_hp.size():
				_friendly_hit(friendly, entry, launch)
			elif target == BattleInitiative.PLAYER:
				if _powerful_reaction(entry):
					_human_impact(_hero, _hero_home, _shadow_home - _hero_home, Vector2.LEFT, bool(entry.get("target_alive", true)))
				else:
					_hero.play_pose(&"hit", 0.32)
				_change_visible_hp("player", -int(entry["damage"]))
				_accent(focus, Vector2.LEFT, &"blood", 0.85)
				_kick(Vector2.LEFT, 0.58, 0.58)
			elif target >= 0 and target < _rigs.size():
				var values: Array = entry.get("enemy_hp", [])
				if _is_group() and target < values.size():
					_slot_hp[target] = int(values[target])
					_refresh_targets()
				_foe_reaction(target, Vector2.LEFT, entry)
				_accent(focus, Vector2.LEFT, &"bone", 0.85)
				_kick(Vector2.LEFT, 0.48)
	await get_tree().create_timer(0.46 if kind in ["raise_prepare", "raise"] else 0.24).timeout


func _play_friendly_support(entry: Dictionary) -> void:
	var index := BattleInitiative.friendly_index(int(entry["source_slot"]))
	if index < 0 or index >= _friendly_hp.size() or not _friendly_rigs[index].visible:
		return
	var kind := str(entry["kind"])
	var rig := _friendly_rigs[index]
	var amount := int(entry.get("amount", 0))
	var hp_after: Array = entry.get("friendly_hp", [])
	if index < hp_after.size():
		_friendly_hp[index] = int(hp_after[index])
		_refresh_friendly_badges()
	var words := {"guard":"Защита", "charge":"Готовит удар", "heal":"+%d здоровья" % amount, "rest":"Передышка"}
	var brush := {"guard":&"block", "charge":&"cast", "heal":&"counter", "rest":&"breath"}
	var label: String = words[kind]
	var title := (_duel as ShieldSkeletonDuel).friendly_actors[index].title.trim_prefix("Профессор ")
	_status.text = title.to_upper() + " · " + label.to_upper()
	rig.play(StringName(kind))
	var point := _friendly_point(index)
	_accent(point, Vector2.UP, brush[kind], 0.84)
	_float_feedback(label, 0.0, BLUE, point)
	await get_tree().create_timer(0.29 if kind == "charge" else 0.23).timeout


func _play_physical(entry: Dictionary) -> void:
	var source := str(entry["actor"])
	var charged: bool = entry.get("charged", false)
	if source == "professor":
		_enemy_book_event = entry
		_professor.play(&"book")
		if charged:
			await _ease_focus(_professor_contact(), 0.42, 0.16)
		await _professor.finished
		await _ease_focus(_stage.size * 0.5, 0.0, 0.20)
	else:
		var reach := _hero_home.x + _hero.size.x * 0.83
		var lunge := maxf(0.0, _professor_contact().x - reach - 6.0)
		var dy := _rig_homes[_display_slot].y + _skeleton.pose_origin().y - _shadow_home.y if _is_group() else 0.0
		var offset := Vector2(lunge, dy)
		_hero.play_pose(&"strike", 0.46)
		var motion := create_tween().set_trans(Tween.TRANS_QUAD)
		motion.tween_property(_hero, "position", _hero_home + offset, 0.18).set_ease(Tween.EASE_IN)
		motion.parallel().tween_property(_player_shadow, "position", _shadow_home + offset, 0.18).set_ease(Tween.EASE_IN)
		motion.tween_callback(func() -> void: _physical_contact(entry))
		if int(entry.get("damage", 0)) > 0:
			motion.tween_interval(0.055)
		motion.tween_property(_hero, "position", _hero_home, 0.21).set_ease(Tween.EASE_OUT)
		motion.parallel().tween_property(_player_shadow, "position", _shadow_home, 0.21).set_ease(Tween.EASE_OUT)
		await motion.finished


func _play_blockade() -> void:
	var point := _professor_contact()
	_status.text = "БЛОКАДА · %d" % (_display_slot + 1) if _is_group() else "БЛОКАДА"
	_skeleton.play(&"blockade")
	_accent(point, Vector2.LEFT, &"block", 0.80)
	_float_feedback("Готовит таран", PROFESSOR_X, GOLD)
	await _ease_focus(point, 0.47, 0.26)
	await get_tree().create_timer(0.14).timeout


func _play_skeleton_strike(entry: Dictionary) -> void:
	var state := StringName(entry["kind"])
	_enemy_book_event = entry
	match state:
		&"sword":
			var profile := (_duel as ShieldSkeletonDuel).opponents[_display_slot].profile
			_status.text = "УДАР МЕЧОМ" if profile.get_meta("role_id", "guard") == "guard" else "УДАР"
		&"shield_bash": _status.text = "УДАР ЩИТОМ"
		&"ram":
			_status.text = "ТАРАН"
			_focus(_professor_contact(), 0.26)
			_kick(Vector2.LEFT, 0.16)
	var rig := _skeleton
	var original := _rig_homes[_display_slot]
	var saved_advance := rig.book_advance
	var ally_target := -3 - int(entry.get("target_slot", -1))
	var hits_ally := ally_target >= 0 and ally_target < _friendly_hp.size()
	var impact_point := _friendly_point(ally_target) if hits_ally else _hero_contact()
	var approaches := _is_group() or hits_ally or rig.neutral_art != null
	if approaches:
		var final_gap := 30.0 if state == &"ram" else 22.0
		if rig.neutral_art != null:
			# The forward stance and the blade cover the final span. Keep
			# both silhouettes readable during anticipation and at contact.
			var body_width := OutpostCombatArt.paint_extent(rig, rig.neutral_art).x
			final_gap = maxf(34.0, body_width * (0.53 if state == &"shield_bash" else 0.65))
			var role := (_duel as ShieldSkeletonDuel).opponents[_display_slot].outpost_role
			if role == "guard" and state == &"sword":
				var arm_reach := 92.0 * OutpostCombatArt.cel_unit(rig, rig.neutral_art) + 52.0 * rig.pose_unit()
				final_gap = maxf(34.0, arm_reach + rig.body_contact().x - rig.pose_origin().x - 3.0)
		var feet := _friendly_homes[ally_target].y + _friendly_rigs[ally_target].pose_origin().y if hits_ally else _shadow_home.y
		var goal := original + Vector2(minf(0.0, impact_point.x + final_gap - _professor_contact().x),
			feet - (rig.position.y + rig.pose_origin().y))
		# The rig's own lunge covers the final gap; the approach stays visible.
		rig.set_neutral_stride(true)
		var step := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		step.tween_property(rig, "position", goal, (0.21 if rig.neutral_art != null else 0.17) if state != &"ram" else 0.10)
		await step.finished
		rig.set_neutral_stride(false)
		rig.book_advance = 0.0
	rig.play(state)
	await rig.finished
	if approaches:
		rig.set_neutral_stride(true)
		var recover := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		recover.tween_property(rig, "position", original, 0.18)
		await recover.finished
		rig.set_neutral_stride(false)
		rig.book_advance = saved_advance
	if _ram_motion != null and _ram_motion.is_running():
		await _ram_motion.finished
	if state == &"ram":
		await _ease_focus(_stage.size * 0.5, 0.0, 0.19)


func _on_skeleton_impact(state: StringName) -> void:
	if _enemy_book_event.is_empty() or StringName(_enemy_book_event.get("kind", "")) != state:
		return
	var contact := _enemy_book_event
	_enemy_book_event = {}
	_skeleton.hold_contact(0.05)
	var ally_target := -3 - int(contact.get("target_slot", -1))
	if ally_target >= 0 and ally_target < _friendly_hp.size():
		_friendly_hit(ally_target, contact)
		return
	if state == &"ram" and int(contact.get("damage", 0)) > 0:
		_play_wall_slam(contact)
	else:
		_physical_contact(contact)


func _friendly_hit(index: int, entry: Dictionary, direction := Vector2.LEFT) -> void:
	var rig := _friendly_rigs[index]
	var point := _friendly_point(index)
	var damage := int(entry.get("damage", 0))
	var charged := _powerful_reaction(entry)
	var hp_after: Array = entry.get("friendly_hp", [])
	_friendly_hp[index] = int(hp_after[index]) if index < hp_after.size() else maxi(0, _friendly_hp[index] - damage)
	var down := _friendly_hp[index] <= 0
	_refresh_friendly_badges()
	_float_feedback(("Падает" if down else ("−%d" % damage if damage > 0 else ("Блок" if entry.get("outcome") == "block" else "Уворот"))), 0.0, BLUE, point)
	if damage <= 0:
		var blocked: bool = entry.get("outcome") == "block"
		rig.play(&"guard" if blocked else &"dodge")
		if blocked and entry.get("kind", "") != "captain_sweep":
			_accent(point, direction, &"block", 0.85)
		return
	var home := _friendly_homes[index]
	var kind := str(entry.get("kind", ""))
	var effect := &"blade" if kind == "sword" else (&"steel_bash" if kind in ["shield_bash", "ram"] else &"palm")
	# Captain already emitted the per-target cue on the swing itself.
	if kind != "captain_sweep":
		_accent(point, direction, &"block" if entry.get("outcome", "") == "block" else effect, 0.80)
	if charged:
		_human_impact(rig, rig.position, rig.pose_origin(), direction, not down)
		return
	var push := direction * 12.0
	_focus(point, 0.23)
	_kick(direction, 0.50)
	rig.play(&"down" if down else &"hurt")
	_stop_body_motion(rig)
	var reaction := create_tween().set_trans(Tween.TRANS_QUAD)
	_body_motions[rig] = reaction
	reaction.tween_property(rig, "position", home + push, 0.13).set_ease(Tween.EASE_OUT)
	if down:
		if rig.neutral_art != null:
			reaction.tween_interval(0.22)
		reaction.tween_property(rig, "modulate:a", 0.0, 0.24)
		reaction.tween_callback(rig.hide)
	else:
		reaction.tween_property(rig, "position", home, 0.27).set_ease(Tween.EASE_OUT)


func _play_wall_slam(entry: Dictionary) -> void:
	var damage := int(entry.get("damage", 0))
	var blocked: bool = entry.get("outcome", "") == "block"
	var braced: bool = entry.get("braced", false)
	var origin := _hero_contact()
	var wall := Vector2(maxf(15.0, _stage.size.x * 0.065), origin.y + 4.0)
	var impact := origin.lerp(wall, 0.60) if braced else wall
	var offset := Vector2(impact.x - origin.x, 0.0)
	_accent(origin, Vector2.LEFT, &"block", 1.0)
	_kick(Vector2.LEFT, 0.49)
	_ram_motion = create_tween().set_trans(Tween.TRANS_CUBIC)
	_ram_motion.tween_method(func(t: float) -> void:
		_hero.position = _hero_home + offset * t + Vector2.UP * sin(PI * t) * 9.0
		_hero.rotation = -0.21 * t
		_player_shadow.position = _shadow_home + offset * t
		_focus(origin.lerp(impact, t), lerpf(0.26, 0.76 if braced else 0.94, t))
	, 0.0, 1.0, 0.105).set_ease(Tween.EASE_IN)
	_ram_motion.tween_callback(func() -> void:
		_status.text = "ТАРАН УДЕРЖАН" if braced else "УДАР О СТЕНУ"
		_hero.play_pose(&"block" if braced else &"heavy_hit", 0.46)
		_change_visible_hp("player", -damage)
		_accent(impact, Vector2.RIGHT, &"dust", 1.38)
		_accent(impact, Vector2.RIGHT, &"steel_bash", 1.35)
		if not blocked:
			_accent(impact, Vector2.RIGHT, &"blood", 1.05)
		_float_feedback(("Удержал · −%d" if braced else ("Блок · −%d" if blocked else "−%d")) % damage, PLAYER_X, GOLD)
		_show_wound(entry)
		_kick(Vector2.RIGHT, 0.70 if braced else 1.0, 0.52 if braced else 1.0)
	)
	_ram_motion.tween_interval(0.12)
	_ram_motion.tween_method(func(t: float) -> void:
		_hero.position = _hero_home + offset * (1.0 - t) + Vector2.DOWN * sin(PI * t) * 16.0
		_hero.rotation = -0.21 * (1.0 - t)
		_player_shadow.position = _shadow_home + offset * (1.0 - t)
	, 0.0, 1.0, 0.32).set_ease(Tween.EASE_OUT)


func _on_professor_book(state: StringName) -> void:
	if state != &"book" or _enemy_book_event.is_empty():
		return
	if int(_enemy_book_event.get("damage", 0)) > 0 or _enemy_book_event.get("outcome") == "block":
		_professor.hold_contact(0.06 if _enemy_book_event.get("charged", false) else 0.045)
	_physical_contact(_enemy_book_event)
	_enemy_book_event = {}


func _physical_contact(entry: Dictionary) -> void:
	var from_player: bool = entry["actor"] == "player"
	var defender := "professor" if from_player else "player"
	var point := _contact(defender)
	var direction := Vector2.RIGHT if from_player else Vector2.LEFT
	var damage := int(entry.get("damage", 0))
	var blocked: bool = entry.get("outcome", "") == "block"
	var missed: bool = entry.get("outcome", "") == "dodge" or (damage == 0 and not blocked)
	var charged: bool = entry.get("charged", false)
	var effect := &"block" if blocked else (&"none" if missed else (&"palm" if from_player else &"book"))
	if _skeleton_mode and not from_player and not blocked and not missed:
		var role := str((_duel as ShieldSkeletonDuel).opponents[_display_slot].profile.get_meta("role_id", ""))
		effect = &"steel_bash" if entry["kind"] == "shield_bash" else (&"blade" if role in ["", "guard"] else &"palm")
	if not missed:
		_accent(point, direction, effect, 1.3 if charged else 0.85)
		if damage > 0 and not blocked:
			var nonhuman := _skeleton_mode and from_player and _skeleton.neutral_art == null
			_accent(point, direction, &"bone" if nonhuman else &"blood", 1.0 if charged else 0.72)
		if blocked:
			var feet := _professor_home + _professor.pivot_offset if from_player else _shadow_home
			_accent(feet, direction, &"dust", 0.90 if charged else 0.72)
	var small_bite_scale := 0.47 if entry.get("kind", "") == "bite" else 1.0
	_kick(direction, (0.10 if missed else (0.78 if charged else (0.39 if blocked else 0.53))) * small_bite_scale,
		(0.28 if blocked else (0.91 if charged else 0.71)) * small_bite_scale if not from_player and damage > 0 else 0.0)
	var caption := "Уворот" if missed else ("Блок · −%d" % damage if blocked and damage > 0 else ("Блок" if blocked else "−%d" % damage))
	if bool(entry.get("counter", false)):
		caption = "Контрудар · −%d" % damage
		_status.text = "КОНТРУДАР"
	_float_feedback(caption, PROFESSOR_X if from_player else PLAYER_X, GOLD)
	if damage > 0:
		_change_visible_hp(defender, -damage)
		if not from_player:
			_show_wound(entry)
	var heavy := _powerful_reaction(entry) and damage > 0
	if from_player and _skeleton_mode:
		if damage > 0:
			_foe_reaction(_display_slot, direction, entry)
		elif _skeleton.neutral_art != null:
			_skeleton.play(&"guard" if blocked else &"dodge")
	elif from_player:
		if heavy:
			_human_impact(_professor, _professor_home, _professor.pose_origin(), direction,
				bool(entry.get("target_alive", int(entry.get("professor_hp", 1)) > 0)))
		else:
			_professor.play(&"guard" if blocked else (&"dodge" if missed else &"hurt"))
		if missed:
			var movement := create_tween()
			movement.tween_property(_professor, "modulate:a", 0.62, 0.085)
			movement.tween_property(_professor, "modulate:a", 1.0, 0.18)
	if not from_player:
		if heavy:
			_human_impact(_hero, _hero_home, _shadow_home - _hero_home, direction,
				bool(entry.get("target_alive", int(entry.get("player_hp", 1)) > 0)))
		elif blocked:
			_hero.play_pose(&"block", 0.0)
		elif missed:
			_hero.play_pose(&"dodge", 0.30)
		elif damage > 0:
			_hero.play_pose(&"hit")
	if missed:
		_body_recoil(defender, Vector2(0, 1), &"dodge", 0.85)
	elif damage > 0 and not heavy and not (from_player and _skeleton_mode):
		_body_recoil(defender, direction, &"physical", 0.65 if blocked else 1.0)
	elif damage == 0 and blocked:
		_body_recoil(defender, direction, &"absorb", 0.50)


# The combat result carries force after mitigation, before overkill clamps HP.
func _powerful_reaction(entry: Dictionary) -> bool:
	return bool(entry.get("powerful", false))


func _outpost_impact_cel(figure: Control, cel: int) -> void:
	if figure is WoodcutHeroAnimator:
		figure.paint_impact_cel(cel)
	elif figure is ProfessorAnimator:
		figure.paint_impact_cel(cel)
	elif figure is OutpostFoeAnimator and figure.neutral_art != null:
		figure.paint_impact_cel(cel)


func _human_impact(figure: Control, home: Vector2, feet_local: Vector2, direction: Vector2, survives: bool) -> void:
	_stop_body_motion(figure)
	figure.rotation = 0.0
	var previous: Tween = _human_impacts.get(figure)
	if previous != null and previous.is_running():
		previous.kill()
	var hero := figure == _hero
	var art: Texture2D = null if hero else figure.neutral_art
	var role := "hero" if hero else ("mentor" if art == null else art.resource_path.get_base_dir().get_file())
	var feet := home + feet_local
	var width := OutpostCombatArt.paint_extent(figure, art).x if art != null else figure.size.x * 0.72
	var route := HumanImpact.plan(role, feet, figure.size.y, _stage.size, direction, width * 0.63)
	var side := float(route["side"])
	var horizontal := Vector2(side, 0.0)
	var arrival := Vector2(float(route["carry"]), 0.0)
	var is_wall := bool(route["wall"])
	var bounce := minf(absf(arrival.x) * 0.22, figure.size.y * 0.06) if is_wall else 0.0
	var ground := arrival + Vector2(float(route["slide"]), 0.0) - horizontal * bounce
	var air_time := float(route["air_time"])
	var settle := float(route["settle"])
	_status.text = "ТЯЖЁЛЫЙ УДАР"
	if hero:
		_hero.play_pose(&"heavy_hit", air_time + settle)
	else:
		figure.play(&"heavy_hurt")
	_outpost_impact_cel(figure, 13)
	# Keep the entire silhouette in frame. Only the translation changes;
	# anatomy, lean and contact with the floor are painted in the cels.
	_focus(feet.lerp(feet + ground, 0.5) + Vector2.UP * figure.size.y * 0.35, 0.23)
	var place := func(offset: Vector2) -> void:
		figure.position = home + offset
		if hero:
			_player_shadow.position = _shadow_home + Vector2(offset.x, 0.0)
			_player_shadow.scale = Vector2.ONE * (1.0 + offset.y * 0.008)
	var flight := create_tween().bind_node(figure)
	_human_impacts[figure] = flight
	flight.tween_interval(0.032)
	flight.tween_method(func(t: float) -> void:
		place.call(HumanImpact.flight(route, t))
		_outpost_impact_cel(figure, 15 if t < 0.53 else 16)
	, 0.0, 1.0, air_time)
	flight.tween_callback(func() -> void:
		_outpost_impact_cel(figure, 25)
		if art == null:
			if hero:
				if not survives:
					_hero.play_pose(&"down", 0.42)
			else:
				figure.play(&"down")
		var landing_force := clampf(0.83 + 0.65 * settle + 0.13 * float(not survives), 0.80, 1.35)
		_accent(feet + arrival, -horizontal, &"dust" if is_wall else &"body_land", landing_force)
		if is_wall:
			_accent(feet + arrival + Vector2.UP * figure.size.y * 0.2, -horizontal, &"wall_hit", 0.80)
		_kick(horizontal, 0.62 if is_wall else 0.51)
	)
	flight.tween_method(func(t: float) -> void:
		place.call(arrival.lerp(ground, t))
		if t > 0.6 and not survives:
			_outpost_impact_cel(figure, 26)
	, 0.0, 1.0, settle).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if survives:
		flight.tween_interval(0.075)
		flight.tween_callback(func() -> void:
			if art == null:
				if hero:
					_hero.play_pose(&"rest", 0.25)
				else:
					figure.play(&"rest")
			_outpost_impact_cel(figure, 17)
		)
		flight.tween_interval(0.105)
		flight.tween_callback(func() -> void:
			_outpost_impact_cel(figure, -1)
			if not hero and art != null:
				figure.play(&"idle")
				figure.set_neutral_stride(true)
		)
		flight.tween_method(func(t: float) -> void: place.call(ground * (1.0 - t)),
			0.0, 1.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		flight.tween_callback(func() -> void:
			if hero:
				_hero.play_pose(&"idle")
			else:
				figure.play(&"idle")
		)
	elif art != null:
		flight.tween_callback(func() -> void: figure.play(&"down"))

func _foe_reaction(slot: int, direction: Vector2, entry: Dictionary) -> void:
	if slot < 0 or slot >= _rigs.size() or int(entry.get("damage", 0)) <= 0:
		return
	var rig := _rigs[slot]
	var kind := _foe_kind(slot)
	var survives := bool(entry.get("target_alive", true))
	var heavy := _powerful_reaction(entry)
	var bones := kind in [EnemyProfile.Kind.SHIELD, EnemyProfile.Kind.JESTER, EnemyProfile.Kind.PRIEST]
	if rig.neutral_art != null:
		if heavy:
			_human_impact(rig, rig.position, rig.pose_origin(), direction, survives)
		else:
			rig.play(&"down" if not survives else &"hurt")
			_body_recoil("professor", direction, &"physical", 0.68, slot)
		return
	if heavy and bones and not (_duel as ShieldSkeletonDuel).opponents[slot].profile.has_meta("role_id"):
		_breaking_foe = rig
		rig.shatter(direction, survives)
	elif heavy and kind == EnemyProfile.Kind.RAT:
		_rat_wall_hit(rig as OutpostFoeAnimator, direction, survives)
	elif heavy and kind == EnemyProfile.Kind.DROWNED:
		_drowned_slide(rig as OutpostFoeAnimator, direction, survives)
	else:
		rig.play(&"hurt" if survives else &"down")
		_body_recoil("professor", direction, &"physical", 0.56 if entry.get("outcome", "") == "block" else 0.78, slot)


func _settle_exposed_foe(rig: OutpostFoeAnimator, survives: bool) -> void:
	rig.reaction_air(0.0, 0.0)
	rig.play(&"idle" if survives else &"down")


func _rat_wall_hit(rig: OutpostFoeAnimator, direction: Vector2, survives: bool) -> void:
	var home := rig.position
	var side := -1.0 if direction.x < 0.0 else 1.0
	var wall_x := _stage.size.x * (0.945 if side > 0.0 else 0.055)
	var contact := rig.position + rig.pose_origin()
	var at_wall := Vector2(wall_x, contact.y - minf(38.0, rig.size.y * 0.64))
	var clearance := maxf(10.0, rig.size.x * 0.34)
	var offset := side * maxf(0.0, (wall_x - contact.x) * side - clearance)
	var hop := minf(64.0, rig.size.y * 0.72)
	var rebound := -side * clampf(absf(offset) * 0.36, 11.0, 34.0)
	_status.text = "ОБ СТЕНУ"
	rig.play(&"heavy_hurt")
	_heavy_foe_motion = create_tween().bind_node(rig)
	_heavy_foe_motion.tween_interval(0.052)
	_heavy_foe_motion.tween_method(func(t: float) -> void:
		rig.position = home + Vector2(offset * t, 0.0)
		rig.reaction_air(hop * (sin(PI * t * 0.66) + t * 0.22), side * t * 1.25)
		_focus(contact.lerp(at_wall, 0.56 * t), lerpf(0.41, 0.17, t))
	, 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_heavy_foe_motion.tween_callback(func() -> void:
		_accent(at_wall, Vector2(-side, -0.10), &"dust", 1.38)
		_accent(at_wall, Vector2(-side, 0.0), &"wall_hit", 1.16)
		_kick(Vector2(side, 0.0), 0.89)
	)
	_heavy_foe_motion.tween_method(func(t: float) -> void:
		rig.position = home + Vector2(offset + rebound * t, 0.0)
		rig.reaction_air(hop * (sin(PI * 0.66) + 0.22) * (1.0 - t * t), side * (1.25 + 2.45 * t))
	, 0.0, 1.0, 0.27)
	_heavy_foe_motion.tween_callback(func() -> void:
		_accent(rig.position + rig.pose_origin(), Vector2(-side, -0.16), &"dust", 0.85)
	)
	if survives:
		_heavy_foe_motion.tween_method(func(t: float) -> void:
			rig.position = home + Vector2((offset + rebound) * (1.0 - t), 0.0)
			rig.reaction_air(sin(PI * t) * 7.0, 0.0)
		, 0.0, 1.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_heavy_foe_motion.tween_callback(func() -> void: _settle_exposed_foe(rig, survives))


func _drowned_slide(rig: OutpostFoeAnimator, direction: Vector2, survives: bool) -> void:
	var home := rig.position
	var side := -1.0 if direction.x < 0.0 else 1.0
	var feet := rig.position + rig.pose_origin()
	var wall_x := _stage.size.x * (0.965 if side > 0.0 else 0.035)
	var room := maxf(0.0, (wall_x - feet.x) * side - rig.size.x * 0.29)
	var push := side * minf(room, maxf(36.0, rig.size.x * 0.82))
	_status.text = "ТЯЖЁЛЫЙ УДАР"
	rig.play(&"heavy_hurt")
	_accent(feet, Vector2(-side, -0.15), &"dust", 1.25)
	_heavy_foe_motion = create_tween().bind_node(rig)
	_heavy_foe_motion.tween_method(func(t: float) -> void:
		rig.position = home + Vector2(push * t, 0.0)
		# The pose pivots over the planted feet, never lifting the body.
		rig.reaction_air(0.0, -side * (0.09 + sin(t * PI) * 0.09))
	, 0.0, 1.0, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_heavy_foe_motion.tween_callback(func() -> void:
		_accent(rig.position + rig.pose_origin(), Vector2(-side, -0.07), &"dust", 0.92)
		_kick(Vector2(side, 0.0), 0.62)
	)
	_heavy_foe_motion.tween_interval(0.20)
	if survives:
		_heavy_foe_motion.tween_method(func(t: float) -> void:
			rig.position = home + Vector2(push * (1.0 - t), 0.0)
			rig.reaction_air(0.0, -side * 0.09 * (1.0 - t))
		, 0.0, 1.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_heavy_foe_motion.tween_callback(func() -> void: _settle_exposed_foe(rig, survives))


func _wait_for_heavy_foe() -> void:
	if _breaking_foe != null:
		await _breaking_foe.shatter_finished
	if _heavy_foe_motion != null and _heavy_foe_motion.is_running():
		await _heavy_foe_motion.finished
	for movement: Tween in _human_impacts.values():
		if movement.is_running():
			await movement.finished


func _show_wound(entry: Dictionary) -> void:
	var added := int(entry.get("wound_added", 0))
	if added <= 0:
		return
	var maximum := _duel.player_hp_max
	_set_meter(_left["hp"], int(entry["player_hp"]), maximum, maxi(1, maximum - int(entry["wound_total"])))
	_float_feedback("Тяжёлое ранение", PLAYER_X, Color("#ff7770"))
	_wound_flash.play()


func _stop_body_motion(figure: Control) -> void:
	var active: Tween = _body_motions.get(figure)
	if active != null and active.is_valid():
		active.kill()


func _body_recoil(actor: String, direction: Vector2, style: StringName, strength: float = 1.0, foe_slot := -1) -> void:
	var index := _display_slot if foe_slot < 0 else foe_slot
	var figure: Control = _hero if actor == "player" else (_rigs[index] as Control if _skeleton_mode else _professor as Control)
	_stop_body_motion(figure)
	var motion := create_tween()
	_body_motions[figure] = motion
	var sign_x := signf(direction.x)
	var pixel := clampf(_stage.size.x / 390.0, 0.78, 1.65) * strength
	var first := direction * 13.0 * pixel
	var second := first * 0.37
	var tilt := sign_x * 0.065 * strength
	var surge := 0.075
	var recovery := 0.22
	match style:
		&"spell":
			var range_px := (43.0 if actor == "player" else 38.0) * pixel
			first = Vector2(sign_x * range_px, -18.0 * pixel)
			second = Vector2(sign_x * range_px * 0.86, 2.0 * pixel)
			tilt = sign_x * 0.24 * strength
			surge = 0.105
			recovery = 0.32
		&"release":
			first = Vector2(sign_x * 10.0, -2.0) * pixel
			second = first * 0.22
			tilt = sign_x * 0.050 * strength
			surge = 0.042
			recovery = 0.13
		&"absorb":
			first = Vector2(sign_x * 14.0, 2.0) * pixel
			second = Vector2(sign_x * 9.0, 0.5) * pixel
			tilt = sign_x * 0.048 * strength
		&"physical":
			first = Vector2(sign_x * 23.0, -3.0) * pixel
			second = first * 0.48
			surge = 0.055
		&"heavy_physical":
			first = Vector2(sign_x * 48.0, -7.0) * pixel
			second = Vector2(sign_x * 34.0, 0.0) * pixel
			tilt = sign_x * 0.26 * strength
			surge = 0.085
			recovery = 0.31
		&"dodge":
			first = Vector2(0.0, 14.0) * pixel
			second = first * 0.30
			surge = 0.074
	var home := _hero_home if actor == "player" else (_rig_homes[index] if _skeleton_mode else _professor_home)
	# Do not throw a humanoid's knees, arms or fallen pose outside the
	# portrait arena. The foot anchor stays visible even in a tight lane.
	if actor != "player" and _skeleton_mode and _rigs[index].neutral_art != null:
		var neutral := _rigs[index]
		var feet_x := home.x + neutral.pose_origin().x
		var margin := OutpostCombatArt.paint_extent(neutral, neutral.neutral_art).x * 0.62
		var left_room := maxf(0.0, feet_x - margin)
		var right_room := maxf(0.0, _stage.size.x - feet_x - margin)
		first.x = clampf(first.x, -left_room, right_room)
		second.x = clampf(second.x, -left_room, right_room)
	var apply := func(offset: Vector2, angle: float) -> void:
		figure.position = home + offset
		figure.rotation = angle
		if actor == "player":
			_player_shadow.position = _shadow_home + Vector2(offset.x, 0.0)
			_player_shadow.scale = Vector2.ONE * (1.0 + minf(0.0, offset.y) * 0.009)
	motion.tween_method(func(t: float) -> void: apply.call(first * t, tilt * t), 0.0, 1.0, surge).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if style in [&"physical", &"heavy_physical"]:
		motion.tween_interval(0.105 if style == &"heavy_physical" else 0.045)
	motion.tween_method(func(t: float) -> void: apply.call(first.lerp(second, t), lerpf(tilt, tilt * 0.57, t)), 0.0, 1.0, 0.105).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.tween_method(func(t: float) -> void: apply.call(second * (1.0 - t), tilt * 0.57 * (1.0 - t)), 0.0, 1.0, recovery).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _play_support(entry: Dictionary) -> void:
	var actor := str(entry["actor"])
	var player := actor == "player"
	var kind := str(entry["kind"])
	var at := _contact(actor)
	var word := {"guard":"Защита" if player else "Щит", "charge":"Заряжает удар", "heal":"+%d здоровья" % int(entry.get("amount", 0)), "rest":"Передышка"}
	var brush := {"guard":&"block", "charge":&"cast", "heal":&"counter", "rest":&"breath"}
	if player:
		if kind == "guard":
			_hero.play_pose(&"block", 0.0)
		elif kind == "rest":
			_hero.play_pose(&"rest", 0.42)
	elif kind in ["guard", "charge", "heal", "rest"]:
		if _skeleton_mode and _skeleton.neutral_art != null:
			_skeleton.play(StringName(kind))
		else:
			_professor.play(StringName(kind))
	_accent(at, Vector2.UP, brush[kind], 1.05 if kind == "charge" else 0.72)
	_kick(Vector2.UP, 0.28 if kind == "charge" else 0.16)
	_float_feedback(word[kind], PLAYER_X if player else PROFESSOR_X, STAMINA_COLOR if kind == "heal" else GOLD)
	if kind == "heal":
		_change_visible_hp(actor, int(entry.get("amount", 0)))
	_status.text = word[kind]
	await get_tree().create_timer(0.34 if kind == "charge" else 0.24).timeout


func _play_combat_medkit(entry: Dictionary) -> void:
	var restored := int(entry.get("amount", 0))
	var cured := int(entry.get("wounds_cured", 0))
	var at := _hero_contact()
	_status.text = "ПОЛЕВАЯ АПТЕЧКА"
	_result.text = "Тяжёлые ранения сняты" if cured > 0 else "Здоровье восстановлено"
	_hero.play_pose(&"rest", 0.60)
	_focus(at, 0.34)
	_accent(at, Vector2.UP, &"breath", 0.95)
	_set_meter(_left["hp"], int(entry["player_hp"]), _duel.player_hp_max, _duel.player_hp_max)
	_float_feedback("+%d здоровья" % restored, PLAYER_X, STAMINA_COLOR)
	await get_tree().create_timer(0.52).timeout


func _contact(actor: String) -> Vector2:
	return _hero_contact() if actor == "player" else _professor_contact()


func _launch(actor: String) -> Vector2:
	if actor == "player":
		return _hero.palm_origin()
	if _skeleton_mode:
		if _skeleton.neutral_art != null:
			return _skeleton.position + _skeleton.pose_origin() + OutpostCombatArt.spell_socket(_skeleton, _skeleton.neutral_art)
		return _professor_contact() + Vector2(-14.0, -11.0)
	return _professor.release_origin()


func _spell_feet(slot: int) -> Vector2:
	if slot == BattleInitiative.PLAYER:
		return _hero.position + _hero.size * Vector2(0.5, 0.96)
	var index := BattleInitiative.friendly_index(slot)
	if index >= 0 and index < _friendly_rigs.size():
		var ally := _friendly_rigs[index]
		return ally.position + ally.size * Vector2(0.5, 0.97)
	var target: Control = _rigs[slot] if _skeleton_mode else _professor
	return target.position + target.size * Vector2(0.55, 0.97)


func _spell_subtitle(caption: String) -> void:
	_hud_phase = caption
	_status.text = caption


func _play_green_whorl(entry: Dictionary) -> void:
	var slot := int(entry.get("target_slot", BattleInitiative.PLAYER))
	var amount := int(entry.get("amount", 0))
	var point := _spell_feet(slot)
	var local_scale := clampf(_stage.size.x / 390.0, 0.80, 1.45)
	_spell_subtitle("ЗЕЛЁНЫЙ ВИТОК")
	var title := "Путник" if slot == BattleInitiative.PLAYER else (
		_foe_name(slot) if slot >= 0 else (_duel as ShieldSkeletonDuel).friendly_actors[BattleInitiative.friendly_index(slot)].title)
	_result.text = "%s · +%d здоровья" % [title, amount] if amount > 0 else "%s · здоровье полное" % title
	_projectile.clear()
	if _is_group():
		_set_crowd_focus(slot if slot >= 0 else -1, BattleInitiative.friendly_index(slot))
	_hero.play_pose(&"cast", 0.45)
	_focus(point - Vector2(0, 45) * local_scale, 0.49)
	_knowledge_fx.heal(point, local_scale)
	await get_tree().create_timer(0.27).timeout
	if not _playing:
		return
	_kick(Vector2.UP, 0.23)
	var floating := point - Vector2(0, 47) * local_scale
	_float_feedback("+%d здоровья" % amount if amount > 0 else "Здоровье полное", _stage_uv(floating).x, HEAL_TINT, floating)
	if slot == BattleInitiative.PLAYER:
		_set_meter(_left["hp"], int(entry["player_hp"]), _duel.player_hp_max, _duel.player_hp_max - _duel.wound_hp)
	elif slot >= 0:
		if _is_group():
			var health: Array = entry.get("enemy_hp", [])
			if slot < health.size():
				_slot_hp[slot] = int(health[slot])
				_show_slot(slot)
				_refresh_targets()
		else:
			_set_meter(_right["hp"], int(entry["professor_hp"]), _duel.professor_hp_max)
	else:
		var index := BattleInitiative.friendly_index(slot)
		var values: Array = entry.get("friendly_hp", [])
		if index >= 0 and index < values.size():
			_friendly_hp[index] = int(values[index])
			_refresh_friendly_badges()
	await get_tree().create_timer(KnowledgeSpellFX.HEAL_SECONDS - 0.27).timeout


func _play_starfall(entry: Dictionary) -> void:
	_spell_subtitle("ЗВЕЗДОПАД")
	_projectile.clear()
	_meteor_queue.clear()
	var points: Array[Vector2] = []
	for impact: Dictionary in entry.get("impacts", []):
		var slot := int(impact["slot"])
		if slot >= 0 and (not _skeleton_mode or slot < _rigs.size()):
			_meteor_queue.append(impact)
			points.append(_spell_feet(slot))
	if points.is_empty():
		return
	_result.text = "Целей: %d. Союзники вне удара." % points.size()
	_hero.play_pose(&"cast", 0.45)
	_set_crowd_focus()
	_focus(_stage.size * 0.5, 0.02)
	_knowledge_fx.meteor(points, clampf(_stage.size.x / 390.0, 0.76, 1.40))
	await get_tree().create_timer(KnowledgeSpellFX.METEOR_SECONDS + 0.06).timeout
	_meteor_queue.clear()


func _on_meteor_impact(index: int, point: Vector2) -> void:
	if not _playing or index < 0 or index >= _meteor_queue.size():
		return
	var impact := _meteor_queue[index]
	var slot := int(impact["slot"])
	var amount := int(impact["damage"])
	var alive := bool(impact["target_alive"])
	var heavy := bool(impact["powerful"])
	var interrupted := bool(impact["interrupted"])
	# Staggered impacts update the individual bars and poses, not one shared hit.
	if _is_group():
		_slot_hp[slot] = int(impact["hp"])
		if interrupted:
			_slot_charge[slot] = false
			_slot_guard[slot] = false
		_show_slot(slot)
		_refresh_targets()
	else:
		_set_meter(_right["hp"], int(impact["hp"]), _duel.professor_hp_max)
	if _skeleton_mode:
		_foe_reaction(slot, Vector2(1.0, 0.25), impact)
	elif amount > 0:
		if heavy:
			_human_impact(_professor, _professor_home, _professor.pose_origin(), Vector2.RIGHT, alive)
		else:
			_professor.play(&"hurt")
	var floating := point - Vector2(0, 38)
	_float_feedback("−%d" % amount if amount else "Щит", _stage_uv(floating).x, METEOR_TINT, floating)
	if index == 0 or index == _meteor_queue.size() - 1 or index % 4 == 0:
		_kick(Vector2(0.58, 0.81), 0.93 if heavy or not alive else 0.67)


func _play_fizzle() -> void:
	_hero.play_pose(&"rest", 0.40)
	_projectile.clear()
	_skeleton.modulate.a = 1.0
	var point := _hero_contact()
	_status.text = "ЗАРЯД РАССЕЯЛСЯ"
	_accent(point, Vector2.UP, &"fizzle")
	_kick(Vector2.UP, 0.25)
	_float_feedback("Рассеялось", PLAYER_X, BLUE)
	await _ease_focus(point, 0.76, 0.10)
	_professor.modulate.a = 1.0
	await _ease_focus(_stage.size * 0.5, 0.0, 0.27)


func _play_spell(entry: Dictionary) -> void:
	var style := str(entry.get("spell_style", "force"))
	_projectile.set_style(style)
	var actor := str(entry["actor"])
	var defender := "professor" if actor == "player" else "player"
	var outcome := str(entry.get("outcome", "hit"))
	var hops := int(entry.get("hops", 0))
	var weak: bool = entry.get("weak", false)
	var same_leg: bool = not _incoming.is_empty() and _incoming.get("spell_id", -1) == entry.get("spell_id", -2) and _incoming["actor"] == actor and int(_incoming.get("hops", 0)) == hops
	var initial_release := hops == 0 and not same_leg
	if initial_release:
		_professor.modulate.a = 1.0
		_skeleton.modulate.a = 1.0
		if actor == "player":
			_hero.play_pose(&"release", 0.44)
		elif _skeleton_mode:
			_focus(_launch(actor), 0.49)
			if _skeleton.neutral_art != null:
				_skeleton.play(&"weak_cast" if weak else &"cast")
				await _skeleton.force_released
			else:
				_skeleton.play(&"cast" if _foe_kind(_display_slot) != EnemyProfile.Kind.SHIELD else &"brace")
				await get_tree().create_timer(0.20).timeout
		else:
			_professor.play(&"weak_cast" if weak else &"cast")
			_focus(_launch(actor), 0.49)
			await _professor.force_released
	var from := _bolt if same_leg else (_redirect_point if _redirect_live else _launch(actor))
	_redirect_live = false
	var target := _contact(defender)
	var direction := from.direction_to(target)
	var short := 0.72 if outcome == "pending" else (0.88 if outcome in ["reflect", "dispel"] and not same_leg else 1.0)
	var end := from.lerp(target, short)
	if same_leg and outcome in ["reflect", "dispel"]:
		end = _bolt.lerp(target, 0.16)
	var strength := 0.72 if weak else 1.0
	_projectile.set_rally_depth(hops)
	if initial_release:
		# Pose, local impulse, sound and projectile birth share this frame.
		_bolt = from
		_projectile.appear(from, from, strength)
		_accent(from, direction, &"launch", strength)
		_body_recoil(actor, -direction, &"release", strength)
		_kick(-direction, 0.36 if weak else 0.52)
		_status.text = "КОМОК ГРЯЗИ" if style == "mud" else ("ЛУЧ ТЬМЫ" if style == "darkness" else "СНАРЯД В ПОЛЁТЕ")
	var speed := (0.19 if hops >= 1 else 0.32) if not same_leg else (0.105 if outcome == "hit" else 0.085)
	var start_tension := _focus_strength
	var travel := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if initial_release else Tween.EASE_IN_OUT)
	travel.tween_method(func(t: float) -> void:
		_bolt = from.lerp(end, t)
		_projectile.appear(from, _bolt, strength)
		var focus_point := _bolt.lerp(target, 0.20 if outcome != "pending" else 0.38)
		_focus(focus_point, lerpf(start_tension, 0.91 if outcome == "pending" or hops >= 1 else 0.69, t))
	, 0.0, 1.0, speed)
	await travel.finished
	_bolt = end
	if outcome == "pending":
		_incoming = entry
		_bolt_from = from
		return
	_incoming.clear()
	var anchor := PLAYER_X if defender == "player" else PROFESSOR_X
	match outcome:
		"reflect":
			if defender == "player":
				_hero.play_pose(&"reflect", 0.32)
			else:
				if _skeleton_mode:
					_skeleton.play(&"reflect")
				else:
					_professor.play(&"reflect")
			_status.text = "ОТРАЖЕНО · %d" % (hops + 1)
			_projectile.redirect(end, -direction, hops + 1)
			_redirect_point = end
			_redirect_live = true
			_accent(end, -direction, &"reflect")
			_kick(-direction, 0.50)
			_float_feedback("Отражено", anchor, BLUE)
			_focus(end, 0.91)
			await get_tree().create_timer(0.12).timeout
		"dispel":
			if defender == "player":
				_hero.play_pose(&"absorb", 0.39)
			else:
				if _skeleton_mode:
					_skeleton.play(&"absorb")
				else:
					_professor.play(&"absorb")
			_status.text = "ПОГЛОЩЕНО"
			_projectile.clear()
			_accent(end, direction, &"absorb")
			_body_recoil(defender, direction, &"absorb")
			_kick(direction, 0.24)
			_float_feedback("Поглощено", anchor, COUNTER_LATE)
			_focus(end, 0.92)
			await get_tree().create_timer(ABSORB_HOLD).timeout
			await _ease_focus(_stage.size * 0.5, 0.0, 0.32)
		_:
			var damage := int(entry.get("damage", 0))
			_status.text = "ПОПАДАНИЕ"
			_projectile.burst(end, false)
			_accent(end, direction, &"darkness" if style == "darkness" else (&"mud" if style == "mud" else &"force"), strength)
			var heavy := _powerful_reaction(entry)
			if _skeleton_mode and defender == "professor":
				_foe_reaction(_display_slot, direction, entry)
				if bool(entry.get("interrupted", false)):
					_status.text = "БЛОКАДА СОРВАНА"
					_float_feedback("Блокада сорвана", anchor, BLUE)
			elif damage > 0:
				if heavy:
					var survives := bool(entry.get("target_alive", int(entry.get("player_hp" if defender == "player" else "professor_hp", 1)) > 0))
					if defender == "player":
						_human_impact(_hero, _hero_home, _shadow_home - _hero_home, direction, survives)
					else:
						_human_impact(_professor, _professor_home, _professor.pose_origin(), direction, survives)
				else:
					if defender == "player":
						_hero.play_pose(&"hit")
					else:
						_professor.play(&"hurt")
					_body_recoil(defender, direction, &"physical", 0.76 if weak else 1.0)
			_change_visible_hp(defender, -damage)
			_float_feedback("−%d" % damage if damage else "Щит", anchor, color_fall(defender))
			_focus(target.lerp(target + direction * 23.0, 0.65), 0.80 if damage >= 9 else 0.67)
			await get_tree().create_timer(0.038).timeout
			_kick(direction, 0.96 if heavy else 0.66, 1.0 if defender == "player" and damage > 0 else 0.0)
			await _wait_for_heavy_foe()
			await get_tree().create_timer(0.16).timeout
			await _ease_focus(_stage.size * 0.5, 0.0, 0.27)


func _on_skeleton_bones_hit_wall(point: Vector2, incoming: Vector2) -> void:
	# Return the camera to a wide shot, so the wall and the rebound read together.
	_focus(point.lerp(_professor_contact(), 0.56), 0.18)
	_accent(point, -incoming, &"dust", 1.27)
	_accent(point, -incoming, &"steel_bash", 0.77)
	_kick(incoming, 0.58)


func _on_skeleton_reassembly_started() -> void:
	_focus(_professor_contact() + Vector2.DOWN * 26.0, 0.31)


func color_fall(defender: String) -> Color:
	return Color("#f3af8c") if defender == "player" else BLUE


func _accent(point: Vector2, incoming: Vector2, kind: StringName, strength: float = 1.0) -> void:
	_accents.strike(point, incoming, kind, strength)


func _focus(point: Vector2, tension: float) -> void:
	_focus_point = point
	_focus_strength = minf(tension, 0.17) if _is_group() else tension


func _ease_focus(point: Vector2, tension: float, seconds: float) -> Signal:
	var origin := _focus_point
	var power := _focus_strength
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_method(func(t: float) -> void: _focus(origin.lerp(point, t), lerpf(power, tension, t)), 0.0, 1.0, seconds)
	return move.finished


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
	var zoom := 1.0 + _focus_strength * (0.53 if _stage.size.x < 450.0 else 0.63)
	var target := (_stage.size * follow - focus * zoom).clamp(_stage.size * (1.0 - zoom), Vector2.ZERO)
	var approach := 1.0 - exp(-17.0 * delta)
	_camera_zoom = lerpf(_camera_zoom, zoom, approach)
	_camera_offset = _camera_offset.lerp(target, approach)
	if _focus_strength < 0.001 and absf(_camera_zoom - 1.0) < 0.001:
		_camera_zoom = 1.0
		_camera_offset = Vector2.ZERO
	_scene.scale = Vector2.ONE * (_camera_zoom + kick * 0.10)
	_scene.position = _camera_offset + drift
	(_zoom_veil.material as ShaderMaterial).set_shader_parameter("tension", _focus_strength * 0.72)
	var sight := _vision_power * exp(-5.3 * _vision_age) * smoothstep(0.0, 0.034, _vision_age)
	_vision.visible = sight > 0.009
	if _vision.visible:
		var material := _vision.material as ShaderMaterial
		material.set_shader_parameter("trauma", sight)
		material.set_shader_parameter("direction", _vision_direction)


func _reset_visuals() -> void:
	for arm in _fallen_arms.values():
		if is_instance_valid(arm):
			arm.queue_free()
	_fallen_arms.clear()
	_deadline_ms = -1
	if _fan_motion != null and _fan_motion.is_valid():
		_fan_motion.kill()
	_fan_motion = null
	_fan_stack = -1
	_active_rig_slot = -1
	if _ram_motion != null and _ram_motion.is_valid():
		_ram_motion.kill()
	_ram_motion = null
	if _heavy_foe_motion != null:
		_heavy_foe_motion.kill()
	_heavy_foe_motion = null
	_breaking_foe = null
	for movement: Tween in _human_impacts.values():
		movement.kill()
	for figure: Control in _human_impacts:
		if is_instance_valid(figure):
			_outpost_impact_cel(figure, -1)
	_human_impacts.clear()
	for slot in range(_rigs.size()):
		var rig := _rigs[slot]
		rig.position = _rig_homes[slot]
		rig.rotation = 0.0
		rig.modulate = Color.WHITE
		rig.material = null
		rig.z_index = 0
		rig.reset()
	for motion: Tween in _body_motions.values():
		motion.kill()
	_body_motions.clear()
	_hero.position = _hero_home
	_hero.rotation = 0.0
	_hero.play_pose(&"idle")
	_professor.position = _professor_home
	_professor.rotation = 0.0
	_player_shadow.position = _shadow_home
	_player_shadow.scale = Vector2.ONE
	_kick_power = 0.0
	_angle_age = 10.0
	_vision_power = 0.0
	_vision_age = 10.0
	_camera_zoom = 1.0
	_camera_offset = Vector2.ZERO
	_vision.hide()
	_wound_flash.clear()
	_knowledge_fx.clear()
	_meteor_queue.clear()
	_accents.clear()
	_projectile.clear()
	_incoming.clear()
	_enemy_book_event.clear()
	_redirect_live = false
	_npc_rally_id = -1
	_npc_rally_origin = Vector2.ZERO
	_professor.modulate = Color.WHITE
	_professor.play(&"idle")
	_focus(_stage.size * 0.5, 0.0)
	_apply_camera(0.0)


func _float_feedback(caption: String, anchor: float, color: Color, world_pin := Vector2.INF) -> void:
	if caption.is_empty():
		return
	var marker := DungeonStyle.label(caption, 22, color, true)
	marker.add_theme_color_override("font_outline_color", Color("#151219"))
	marker.add_theme_constant_override("outline_size", 6)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.mouse_filter = MOUSE_FILTER_IGNORE
	_feedback.add_child(marker)
	marker.size = marker.get_combined_minimum_size()
	var head_y: float = _hero_home.y + _hero.size.y * 0.05 if anchor == PLAYER_X else _professor.position.y + _professor.pose_origin().y - 385.0 * _professor.pose_unit()
	if _skeleton_mode and anchor == PROFESSOR_X:
		head_y = _skeleton.position.y + _skeleton.size.y * 0.14
	if _is_group():
		anchor = _shadow_home.x / maxf(1.0, _stage.size.x) if anchor == PLAYER_X else (_skeleton.position.x + _skeleton.pose_origin().x) / maxf(1.0, _stage.size.x)
	var pin := Vector2(_stage.size.x * anchor, head_y) if world_pin == Vector2.INF else world_pin
	var screen_pin := _scene.position + _scene.scale * pin
	var start_x := clampf(screen_pin.x - marker.size.x * 0.5, 6.0, _stage.size.x - marker.size.x - 6.0)
	var start_y := clampf(screen_pin.y - marker.size.y - 8.0, 27.0, _stage.size.y * 0.6)
	# If two events concern the same fighter, stagger them without cancelling either tween.
	for older: Control in _feedback.get_children():
		if older != marker and absf(older.position.x - start_x) < 70.0:
			start_y = maxf(start_y, older.position.y + marker.size.y + 3.0)
	marker.position = Vector2(start_x, start_y)
	var rise := minf(start_y - 6.0, clampf(_stage.size.y * 0.14, 30.0, 68.0))
	var fade := marker.create_tween().set_parallel(true)
	fade.tween_property(marker, "position:y", start_y - rise, FEEDBACK_LIFETIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade.tween_property(marker, "modulate:a", 0.0, FEEDBACK_LIFETIME - 0.45).set_delay(0.45)
	fade.chain().tween_callback(marker.queue_free)


func _clear_feedback() -> void:
	for marker in _feedback.get_children():
		_feedback.remove_child(marker)
		marker.queue_free()


func _leave() -> void:
	if _playing or _combat_inventory_open \
			or ((_skeleton_mode or _duel is HostileResidentDuel) and _duel != null and not _is_finished()):
		return
	_session += 1
	_duel = null
	_deadline_ms = -1
	_clear_feedback()
	_reset_visuals()
	hide()
	closed.emit()

func _refresh_engraved_choice() -> void:
	if _duel == null:
		return
	var title := "Путника"
	var valid := false
	for option: Dictionary in _duel.healing_targets():
		if option["slot"] == _healing_slot:
			valid = true
			if _healing_slot != BattleInitiative.PLAYER:
				title = String(option["title"])
				title = {"Стражник": "стражника", "Капитан": "капитана"}.get(title, title)
			break
	if not valid:
		_healing_slot = BattleInitiative.PLAYER
	_engraved.update_choice(_duel, _active_choice(), title)
	_engraved.set_defense_title((_buttons[ProfessorDuel.Action.BLOCK] as Button).text)
	var urgent := _result.text.begins_with("Таран") or _result.text.begins_with("В хватке") or "контрудар" in _result.text
	_engraved.status(_result.text, urgent or _playing)
	var enemy: Label = _right["name"]
	var health: Label = _right["hp"]["amount"]
	var stance: Label = _right["stance"]
	_engraved.opponent(enemy.text, health.text, stance.text)


func _select_engraved_spell(spec: Dictionary) -> void:
	if _active_choice() and _duel.select_spell_family(spec["id"], spec["tier"], true):
		_update()


func _cast_engraved() -> void:
	if not _active_choice() or not _duel.spell_can_prepare(_duel.spell_family, _duel.spell_tier):
		return
	if _duel.spell_family == "heal" and not _duel.select_healing_target(_healing_slot):
		_choose_healing_target()
		return
	_commit_action(ProfessorDuel.Action.CAST)


func _show_engraved_roster() -> void:
	if not _active_choice():
		return
	_roster.clear()
	var healing := _engraved.magic and _engraved.category == "heal"
	_roster.add_separator("Выбор цели лечения" if healing else "Бойцы · здоровье")
	if _combat_backpack.visible:
		_roster.add_item("Боевой рюкзак", 100)
		_roster.set_item_metadata(_roster.item_count - 1, [])
		_roster.set_item_disabled(_roster.item_count - 1, _combat_backpack.disabled)
	var options := _duel.healing_targets()
	for i in options.size():
		var option: Dictionary = options[i]
		var side := {"self": "Вы", "ally": "Союзник", "enemy": "Враг"}
		_roster.add_item("%s · %s · %d/%d" % [side[option["side"]], option["title"], option["hp"], option["cap"]], i)
		_roster.set_item_metadata(_roster.item_count - 1, [option["slot"], healing])
		_roster.set_item_disabled(_roster.item_count - 1, not healing and (option["side"] != "enemy" or not _is_group()))
	_open_combat_popup(_roster, _engraved._list, mini(390, 35 * options.size() + (55 if _combat_backpack.visible else 24)))


func _select_roster_slot(id: int) -> void:
	var i := _roster.get_item_index(id)
	if not _active_choice() or i < 0:
		return
	if id == 100:
		if _combat_backpack.visible and not _combat_backpack.disabled:
			combat_inventory_requested.emit()
		return
	var data: Array = _roster.get_item_metadata(i)
	if data[1]:
		_healing_slot = data[0]
		_refresh_engraved_choice()
	elif data[0] >= 0:
		_pick_target(data[0])


func _pick_engraved_heal(point: Vector2) -> bool:
	if not _engraved.magic or _engraved.category != "heal":
		return false
	var nearest := INF
	var found := false
	var slot := BattleInitiative.PLAYER
	for option: Dictionary in _duel.healing_targets():
		var figure := _figure_for_slot(option["slot"])
		if figure == null or not figure.visible:
			continue
		var feet := _spell_feet(option["slot"])
		var center := Vector2(feet.x, feet.y - 0.42 * figure.size.y)
		var area := Rect2(center - figure.size * Vector2(0.31, 0.42), figure.size * Vector2(0.62, 0.87))
		var distance := point.distance_squared_to(center)
		if area.has_point(point) and distance < nearest:
			found = true
			nearest = distance
			slot = option["slot"]
	if found:
		_healing_slot = slot
		_refresh_engraved_choice()
	return found


func _figure_for_slot(slot: int) -> Control:
	if slot == BattleInitiative.PLAYER:
		return _hero
	var f := BattleInitiative.friendly_index(slot)
	if f >= 0:
		return _friendly_rigs[f] if f < _friendly_rigs.size() else null
	return _rigs[slot] if _skeleton_mode and slot >= 0 and slot < _rigs.size() else _professor


func _sync_ground_telemetry() -> void:
	var heal := not _playing and _engraved.magic and _engraved.category == "heal" and _duel.phase in [ProfessorDuel.Phase.CHOOSE, ProfessorDuel.Phase.QUESTION]
	var options := _ground_roster
	var items: Array[Dictionary] = []
	for option: Dictionary in options:
		var slot: int = option["slot"]
		var art := _figure_for_slot(slot)
		if art == null or not art.visible or art.modulate.a < 0.18:
			continue
		if slot >= 0 and _is_massive() and _fan_stack < 0 and slot != _display_slot:
			var members := _stack_members(_stack_of(slot))
			if members.is_empty() or members[-1] != slot:
				continue
		var feet := _spell_feet(slot)
		var f := BattleInitiative.friendly_index(slot)
		var hp := int(option["hp"])
		if slot == BattleInitiative.PLAYER:
			hp = int((_left["hp"]["bar"] as ProgressBar).value)
		elif f >= 0 and f < _friendly_hp.size():
			hp = _friendly_hp[f]
		elif _is_group() and slot >= 0 and slot < _slot_hp.size():
			hp = _slot_hp[slot]
		elif slot >= 0:
			hp = int((_right["hp"]["bar"] as ProgressBar).value)
		var selected := (slot == _healing_slot if heal else slot == _display_slot and slot >= 0) and not _playing
		if slot >= 0 and not heal and _engraved.magic and _duel.spell_family == "starfall" and _duel.phase == ProfessorDuel.Phase.CHOOSE:
			selected = false
		if _friendly_hp.size() > 2 and f >= 0 and not selected:
			continue # This rank already has a visible stand-mounted meter.
		items.append({"feet": feet, "width": clampf(art.size.x * 0.54, 18.0, 66.0), "top": art.position.y,
			"friendly": slot < 0, "title": option["title"] if selected else "", "selected": selected,
			"hp": hp, "max_hp": option["cap"]})
	_telemetry.update_fighters(items)
