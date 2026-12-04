class_name ObjectInteraction
extends Control

signal closed
var object: FieldObject
var _title_label: Label
var _room_label: Label
var _description: Label
var _inspect: Button
var _back: Button
var _art: TextureRect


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
	_description = DungeonStyle.label("", 15, DungeonStyle.PAPER)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.y = 56
	column.add_child(_description)
	_inspect = DungeonStyle.button("Осмотреть", 50, 17)
	_inspect.focus_mode = Control.FOCUS_ALL
	_inspect.pressed.connect(inspect)
	column.add_child(_inspect)
	_back = DungeonStyle.button("Вернуться к карте", 50, 17)
	_back.focus_mode = Control.FOCUS_ALL
	_back.pressed.connect(func() -> void: closed.emit())
	column.add_child(_back)
	hide()


func present(target: FieldObject, texture: Texture2D) -> void:
	object = target
	_title_label.text = target.display_name()
	_room_label.text = RoomCatalog.title(target.biome, target.kind)
	_art.texture = texture
	_description.text = "Вы подошли к объекту. Его можно осмотреть."
	_inspect.disabled = false
	show()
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
	if object.biome == RoomCatalog.Biome.SPACEX:
		details = FieldObject.SPACE_INSPECTIONS[object.kind]
	_description.text = details
	_inspect.disabled = true
	_back.grab_focus()


func dismiss() -> void:
	object = null
	hide()
