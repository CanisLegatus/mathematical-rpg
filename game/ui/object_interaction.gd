class_name ObjectInteraction
extends Control

signal closed
signal inspected
signal practice_requested(studying: bool)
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
	var backdrop := ColorRect.new()
	backdrop.color = Color("#10151d")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	var column := DungeonStyle.column(14)
	margin.add_child(column)
	column.add_child(DungeonStyle.label("ВЗАИМОДЕЙСТВИЕ", 13, DungeonStyle.GOLD))
	_title_label = DungeonStyle.label("", 30, DungeonStyle.PAPER, true)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title_label)
	_room_label = DungeonStyle.label("", 15, DungeonStyle.MUTED)
	column.add_child(_room_label)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", DungeonStyle.box(DungeonStyle.PANEL, DungeonStyle.LINE, 10))
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(frame)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.custom_minimum_size = Vector2(192, 230)
	_art.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(_art)
	_art.resized.connect(_refresh_ambient)
	_description = DungeonStyle.label("", 15, DungeonStyle.PAPER)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.y = 56
	column.add_child(_description)
	_inspect = DungeonStyle.button("Осмотреть", 50, 17)
	_inspect.focus_mode = Control.FOCUS_ALL
	_inspect.pressed.connect(inspect)
	column.add_child(_inspect)
	_practice = DungeonStyle.button("Практика", 50, 17)
	_practice.pressed.connect(func() -> void: practice_requested.emit(object.kind in [FieldObject.HOME_BOOKSHELF, FieldObject.HOME_DESK]))
	column.add_child(_practice)
	_back = DungeonStyle.button("Вернуться к карте", 50, 17)
	_back.focus_mode = Control.FOCUS_ALL
	_back.pressed.connect(func() -> void: closed.emit())
	column.add_child(_back)
	hide()


func present(target: FieldObject, texture: Texture2D) -> void:
	object = target
	_title_label.text = target.display_name()
	_room_label.text = "Безопасная медитация" if target.kind == FieldObject.CAMPFIRE else RoomCatalog.title(target.biome, target.kind)
	_practice.visible = target.is_household() and target.kind in [FieldObject.CAMPFIRE, FieldObject.HOME_STOVE, FieldObject.HOME_BOOKSHELF, FieldObject.HOME_DESK]
	_practice.text = "Учиться по книгам" if target.kind in [FieldObject.HOME_BOOKSHELF, FieldObject.HOME_DESK] else "Восполнить Исчисление"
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
