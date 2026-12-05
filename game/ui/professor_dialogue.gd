class_name ProfessorDialogue
extends ColorRect

signal closed
signal sparring_requested

const PORTRAIT := "res://assets/woodcut/professor/mentor_portrait.webp"
const GREETING := "Погрейтесь, пока есть у чего. А если пришли за советом, сначала скажите, куда хотите попасть."

var _line: Label
var _choices: VBoxContainer


func _ready() -> void:
	color = Color("#0c1016")
	mouse_filter = Control.MOUSE_FILTER_STOP
	var art := TextureRect.new()
	art.texture = load(PORTRAIT) as Texture2D if ResourceLoader.exists(PORTRAIT) else preload("res://assets/professor/mentor_portrait.webp")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	art.anchor_bottom = 0.70
	art.anchor_left = 0.08
	art.anchor_right = 0.92
	var frame := PanelContainer.new()
	var frame_style := DungeonStyle.box(Color("#101720fa"), Color("#96754b"), 14)
	frame_style.set_corner_radius_all(11)
	frame.add_theme_stylebox_override("panel", frame_style)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	frame.offset_left = 12
	frame.offset_right = -12
	frame.offset_bottom = -12
	frame.offset_top = -356
	frame.grow_vertical = GROW_DIRECTION_BEGIN
	var content := DungeonStyle.column(7)
	frame.add_child(content)
	var badge := DungeonStyle.label("НЕЙТРАЛЬНАЯ ЗАСТАВА", 11, DungeonStyle.GOLD)
	content.add_child(badge)
	content.add_child(DungeonStyle.label("Профессор Жульбэн", 26, DungeonStyle.PAPER, true))
	_line = DungeonStyle.label(GREETING, 15, DungeonStyle.PAPER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.y = 56
	content.add_child(_line)
	_choices = DungeonStyle.column(5)
	content.add_child(_choices)
	_option("Кто вы?", func() -> void:
		_line.text = "Когда-то преподавал людям, которые платили, чтобы со мной не спорили. Тут, к счастью, спорят бесплатно.")
	_option("Что такое Исчисление?", func() -> void:
		_line.text = "Мечу достаточно руки. Для заклинания нужны знание и заряд. Если я открою книгу, смотрите не на меня, а на то, что собирается над страницами.")
	_option("Предложить спарринг", func() -> void: sparring_requested.emit())
	_option("До встречи", dismiss)
	hide()


func present() -> void:
	_line.text = GREETING
	show()


func dismiss() -> void:
	hide()
	closed.emit()


func _option(title: String, action: Callable) -> void:
	var button := DungeonStyle.button(title, 44, 15)
	button.pressed.connect(action)
	_choices.add_child(button)
