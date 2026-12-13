class_name OutpostDialogue
extends ColorRect

signal closed
signal trade_requested

const Chrome := preload("res://game/ui/engraved_story_chrome.gd")
const Stories := preload("res://game/ui/outpost_stories.gd")

var _art: TextureRect
var _title: Label
var _line: Label
var _choices: VBoxContainer
var _scroll: ScrollContainer
var _story: Dictionary
var _key: String
var _merchant: bool
var _visits := {}
var _heard := {}


func _ready() -> void:
	hide()
	var book := Chrome.portrait_book(self, "СТАРАЯ ЗАСТАВА", dismiss)
	_art = book["art"]
	_title = book["title"]
	_line = book["line"]
	_choices = book["choices"]
	_scroll = book["scroll"]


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
	_scroll.scroll_vertical = 0
	_line.text = line
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _option(title: String, action: Callable, heard := false) -> void:
	var button := Chrome.option(title, _choices.get_child_count() == 0 and not heard)
	if heard:
		button.add_theme_color_override("font_color", EngravedArenaStyle.MUTED)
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
