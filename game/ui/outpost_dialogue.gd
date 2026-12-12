class_name OutpostDialogue
extends ColorRect

signal closed
signal trade_requested

const Stories := preload("res://game/ui/outpost_stories.gd")

var _art: TextureRect
var _title: Label
var _line: Label
var _choices: VBoxContainer
var _story: Dictionary
var _key: String
var _merchant: bool
var _visits := {}
var _heard := {}


func _ready() -> void:
	hide()
	color = DungeonStyle.INK
	mouse_filter = Control.MOUSE_FILTER_STOP
	_art = DungeonStyle.image_rect(null, false)
	add_child(_art)
	_art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_art.offset_bottom = -421

	var frame := PanelContainer.new()
	var style := DungeonStyle.box(Color("#101720fa"), Color("#96754b"), 14)
	style.set_corner_radius_all(11)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	frame.offset_left = 12
	frame.offset_right = -12
	frame.offset_bottom = -12
	frame.offset_top = -428
	frame.grow_vertical = GROW_DIRECTION_BEGIN
	frame.resized.connect(func() -> void: _art.offset_bottom = -frame.size.y - 5)
	var content := DungeonStyle.column(7)
	frame.add_child(content)
	content.add_child(DungeonStyle.label("СТАРАЯ ЗАСТАВА", 11, DungeonStyle.GOLD))
	_title = DungeonStyle.label("", 24, DungeonStyle.PAPER, true)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_title)
	_line = DungeonStyle.label("", 16)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.y = 80
	content.add_child(_line)
	_choices = DungeonStyle.column(5)
	content.add_child(_choices)


func present(role: String, variant: int = 1, display_name: String = "") -> void:
	_key = Stories.key_for(role, variant)
	_story = Stories.BOOK[_key]
	_title.text = display_name if not display_name.is_empty() else _story.name
	_merchant = _key.begins_with("merchant_")
	var path := "res://assets/woodcut/neutrals/%s/portrait.png" % _story.art
	_art.texture = load(path) as Texture2D if ResourceLoader.exists(path) else null
	# Don't advance the expedition's random stream just to vary a greeting.
	var visit: int = _visits.get(_key, 0)
	_visits[_key] = visit + 1
	_menu(_story.hello[visit % _story.hello.size()])
	show()


func dismiss() -> void:
	if visible:
		hide()
		closed.emit()


func _page(line: String) -> void:
	_line.text = line
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _option(title: String, action: Callable, heard := false) -> void:
	var button := DungeonStyle.button(title, 44, 15)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if heard:
		button.add_theme_color_override("font_color", DungeonStyle.MUTED)
	button.pressed.connect(action)
	_choices.add_child(button)


func _menu(line: String) -> void:
	_page(line)
	if _merchant and trade_requested.has_connections():
		_option("Посмотреть товары", func() -> void: trade_requested.emit())
	for topic in _story.topics:
		_option(topic[0], _topic.bind(topic), _heard.has(_key + topic[0]))
	_option("До встречи", dismiss)


func _topic(topic: Array) -> void:
	_heard[_key + topic[0]] = true
	_page(topic[1])
	for choice in topic[2]:
		_option(choice, _answer.bind(topic, choice), _heard.has(_key + topic[0] + choice))
	_option("Другой вопрос", _menu.bind(_story.again))
	_option("До встречи", dismiss)


func _answer(topic: Array, choice: String) -> void:
	_heard[_key + topic[0] + choice] = true
	_page(topic[2][choice])
	_option("Ещё об этом", _topic.bind(topic))
	_option("Другой вопрос", _menu.bind(_story.again))
	_option("До встречи", dismiss)
