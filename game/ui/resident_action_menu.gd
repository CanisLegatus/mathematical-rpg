class_name ResidentActionMenu
extends Control
## Compact modal context menu, independent of NPC type/portrait.

signal action_selected(action: StringName)
signal dismissed

var _heading: Label
var _hint: Label
var _talk: Button
var _swap: Button
var _attack: Button
var _confirm: Button
var _back: Button
var _confirming := false
var _hostile := false
var _can_swap := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = DungeonStyle.make_theme()
	var shade := DungeonStyle.shade(Color("#05080d74"))
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var layout := DungeonStyle.column(0)
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_bottom = -18
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size.x = 288
	var frame := DungeonStyle.box(Color("#101820"), DungeonStyle.GOLD, 16)
	frame.set_corner_radius_all(10)
	card.add_theme_stylebox_override("panel", frame)
	center.add_child(card)
	var column := DungeonStyle.column(8)
	card.add_child(column)

	_heading = DungeonStyle.label("", 20, DungeonStyle.PAPER, true)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_heading)
	_hint = DungeonStyle.label("", 13, DungeonStyle.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)

	_talk = _add_button(column, "Поговорить", DungeonStyle.GOLD)
	_talk.pressed.connect(action_selected.emit.bind(&"talk"))
	_swap = _add_button(column, "Поменяться местами", DungeonStyle.STEEL)
	_swap.pressed.connect(action_selected.emit.bind(&"swap"))
	_attack = _add_button(column, "Атаковать", DungeonStyle.RED)
	_attack.pressed.connect(_attack_pressed)
	_confirm = _add_button(column, "Да, атаковать", DungeonStyle.RED)
	_confirm.pressed.connect(action_selected.emit.bind(&"attack"))
	_back = _add_button(column, "Закрыть", DungeonStyle.MUTED)
	_back.pressed.connect(go_back)
	hide()


func _add_button(parent: VBoxContainer, title: String, edge: Color) -> Button:
	var button := DungeonStyle.button(title, 44, 15)
	var face := DungeonStyle.box(Color("#19232d"), edge, 9)
	face.set_corner_radius_all(6)
	button.add_theme_stylebox_override("normal", face)
	parent.add_child(button)
	return button


func show_context(title: String, hostile: bool, can_swap: bool) -> void:
	_heading.text = title
	_hostile = hostile
	_can_swap = can_swap
	_confirming = false
	_sync_choices()
	show()


func _attack_pressed() -> void:
	if _hostile:
		action_selected.emit(&"attack")
	else:
		_confirming = true
		_sync_choices()


func go_back() -> void:
	if _confirming:
		_confirming = false
		_sync_choices()
		return
	hide()
	dismissed.emit()


func _sync_choices() -> void:
	_talk.visible = not _hostile and not _confirming
	_swap.visible = not _hostile and not _confirming
	_swap.disabled = not _can_swap
	_attack.visible = not _confirming
	_confirm.visible = _confirming
	_back.text = "Отмена" if _confirming else "Закрыть"
	_hint.visible = _hostile or _confirming or not _can_swap
	_hint.text = "Это сделает персонажа и его отряд враждебными." if _confirming else (
		"Враждебен" if _hostile else "Здесь нельзя поменяться местами.")
	_hint.add_theme_color_override("font_color", DungeonStyle.RED if _hostile or _confirming else DungeonStyle.MUTED)
