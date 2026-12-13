class_name ProfessorDialogue
extends ColorRect

signal closed
signal sparring_requested

const Chrome := preload("res://game/ui/engraved_story_chrome.gd")
const PORTRAIT := "res://assets/woodcut/professor/mentor_portrait.webp"
const GREETING := "Погрейтесь, пока есть у чего. А если пришли за советом, сначала скажите, куда хотите попасть."

var _line: Label
var _choices: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	var book := Chrome.portrait_book(self, "НЕЙТРАЛЬНАЯ ЗАСТАВА", dismiss)
	var art: TextureRect = book["art"]
	art.texture = load(PORTRAIT) as Texture2D if ResourceLoader.exists(PORTRAIT) else preload("res://assets/professor/mentor_portrait.webp")
	var title: Label = book["title"]
	title.text = "Профессор Жульбэн"
	_line = book["line"]
	_choices = book["choices"]
	_scroll = book["scroll"]
	_line.text = GREETING
	_option("Кто вы?", func() -> void:
		_line.text = "Когда-то преподавал людям, которые платили, чтобы со мной не спорили. Тут, к счастью, спорят бесплатно.")
	_option("Что такое Исчисление?", func() -> void:
		_line.text = "Мечу достаточно руки. Для заклинания нужны знание и заряд. Если я открою книгу, смотрите не на меня, а на то, что собирается над страницами.")
	_option("Предложить спарринг", func() -> void: sparring_requested.emit())
	_option("До встречи", dismiss)
	hide()


func present() -> void:
	_scroll.scroll_vertical = 0
	_line.text = GREETING
	show()


func dismiss() -> void:
	hide()
	closed.emit()


func _option(title: String, action: Callable) -> void:
	var button := Chrome.option(title, _choices.get_child_count() == 0)
	button.pressed.connect(action)
	_choices.add_child(button)
