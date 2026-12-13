class_name ObjectInteraction
extends Control

signal closed
signal inspected
signal practice_requested

const Chrome := preload("res://game/ui/engraved_story_chrome.gd")
var object: FieldObject
var _title_label: Label
var _room_label: Label
var _description: Label
var _inspect: Button
var _back: Button
var _practice: Button
var _art: TextureRect
var _ambient: Node2D


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	var backdrop := DungeonStyle.shade(Color("#11140e"))
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	var column := DungeonStyle.column(9)
	margin.add_child(column)
	var figure := PanelContainer.new()
	Chrome.panel(figure, 14)
	figure.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(figure)
	var stage := DungeonStyle.column(7)
	figure.add_child(stage)
	stage.add_child(Chrome.caption("ВЗАИМОДЕЙСТВИЕ"))
	_title_label = EngravedArenaStyle.label("", 27)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage.add_child(_title_label)
	stage.add_child(Chrome.divider())
	_art = DungeonStyle.image_rect(null, false)
	_art.custom_minimum_size = Vector2(110, 82)
	_art.size_flags_vertical = SIZE_EXPAND_FILL
	stage.add_child(_art)
	_art.resized.connect(_refresh_ambient)

	var folio := PanelContainer.new()
	Chrome.panel(folio, 13)
	column.add_child(folio)
	var actions := DungeonStyle.column(7)
	folio.add_child(actions)
	_room_label = Chrome.caption("", EngravedArenaStyle.GOLD)
	_room_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actions.add_child(_room_label)
	_description = Chrome.prose()
	_description.custom_minimum_size.y = 47
	actions.add_child(_description)
	_practice = Chrome.button("Учиться по книгам", true)
	_practice.pressed.connect(func() -> void: practice_requested.emit())
	actions.add_child(_practice)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 6)
	actions.add_child(choices)
	_inspect = Chrome.button("Осмотреть", false)
	_inspect.size_flags_horizontal = SIZE_EXPAND_FILL
	_inspect.pressed.connect(inspect)
	choices.add_child(_inspect)
	_back = Chrome.button("К карте")
	_back.tooltip_text = "Вернуться к карте"
	_back.size_flags_horizontal = SIZE_EXPAND_FILL
	_back.pressed.connect(func() -> void: closed.emit())
	choices.add_child(_back)
	hide()


func present(target: FieldObject, texture: Texture2D) -> void:
	object = target
	_title_label.text = target.display_name()
	_room_label.text = "Старый очаг" if target.kind == FieldObject.CAMPFIRE else RoomCatalog.title(target.biome, target.kind)
	_practice.visible = target.is_household() and target.kind in [FieldObject.HOME_BOOKSHELF, FieldObject.HOME_DESK]
	_practice.text = "Учиться по книгам"
	_art.texture = texture
	_description.text = "Вы подошли к объекту. Его можно осмотреть."
	_inspect.disabled = false
	show()
	_refresh_ambient()
	if object.inspected:
		inspect()
	else:
		_inspect.grab_focus()


func inspect() -> void:
	if object == null:
		return
	var details := "Этот объект занимает %d×%d клетки. Обойти его можно по свободным плитам вокруг." % [
		object.footprint.size.x, object.footprint.size.y
	]
	match object.display_name():
		"Сундук":
			details = "Внутри видны монеты. На крышке и окантовке стёрлась позолота."
		"Насос":
			details = "Трубы уходят под пол. На корпусе видны рычаг и потёртые метки."
		"Большой корень":
			details = "Корень раздвинул плиты. Свободный проход остался вокруг него."
		"Алтарь", "Кристальный алтарь":
			details = "На краях плиты видны углубления для подношений."
	if object.is_household():
		details = FieldObject.HOME_DETAILS[object.kind - FieldObject.HOME_BED]
	elif object.biome == RoomCatalog.Biome.SPACEX:
		details = FieldObject.SPACE_INSPECTIONS[object.kind]
	elif object.biome == RoomCatalog.Biome.BEAVER:
		details = FieldObject.BEAVER_INSPECTIONS[object.kind]
	elif object.biome == RoomCatalog.Biome.LUMBER:
		details = FieldObject.LUMBER_INSPECTIONS[object.kind]
	elif object.biome == RoomCatalog.Biome.OUTCAST:
		details = FieldObject.OUTCAST_INSPECTIONS[object.kind]
	var first_inspection := not object.inspected
	object.inspected = true
	_description.text = details
	_inspect.disabled = true
	_back.grab_focus()
	if first_inspection:
		inspected.emit()


func _refresh_ambient() -> void:
	if _ambient != null:
		_art.remove_child(_ambient)
		_ambient.queue_free()
		_ambient = null
	if object == null or _art.texture == null or not is_visible_in_tree():
		return
	var texture_size := _art.texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var unit := minf(_art.size.x / texture_size.x, _art.size.y / texture_size.y)
	if unit <= 0.0:
		return
	_ambient = null if object.is_household() else AmbientAnimations.object_effect(
		object.biome, object.kind, texture_size * unit, Color.WHITE, _art.texture)
	if _ambient != null:
		_ambient.position = _art.size * 0.5
		_art.add_child(_ambient)


func dismiss() -> void:
	object = null
	_refresh_ambient()
	hide()
