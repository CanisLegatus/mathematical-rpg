class_name CombatPortraitRail
extends HBoxContainer
## Short initiative horizon. Repeated entries intentionally show the same portrait.

const PUTNIK := preload("res://assets/woodcut/hero/field_idle.png")
const SHIELD := preload("res://assets/woodcut/skeleton/field.webp")
const MENTOR := preload("res://assets/woodcut/professor/mentor_portrait.webp")
const AMBER := Color("#e8bf83")

var _cards: Array[PanelContainer] = []
var _portraits: Array[TextureRect] = []
var _numbers: Array[Label] = []
var _slots: Array = []
var _hero_icon: AtlasTexture
var _shield_icon: AtlasTexture
var _mentor_icon: AtlasTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_CENTER
	_hero_icon = _crop(PUTNIK, Rect2(31, 14, 58, 65))
	_shield_icon = _crop(SHIELD, Rect2(25, 7, 71, 72))
	var art_size := MENTOR.get_size()
	_mentor_icon = _crop(MENTOR, Rect2(art_size * Vector2(0.255, 0.035), art_size * Vector2(0.49, 0.49)))
	for i in range(7):
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(30, 36)
		add_child(card)
		_cards.append(card)
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(portrait)
		_portraits.append(portrait)
		var number := Label.new()
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		number.add_theme_font_size_override("font_size", 11)
		number.add_theme_constant_override("outline_size", 4)
		number.add_theme_color_override("font_outline_color", Color("#151219"))
		number.add_theme_color_override("font_color", Color("#f5dfc2"))
		card.add_child(number)
		_numbers.append(number)
	hide()


func _crop(source: Texture2D, region: Rect2) -> AtlasTexture:
	var glyph := AtlasTexture.new()
	glyph.atlas = source
	glyph.region = region
	glyph.filter_clip = true
	return glyph


func show_horizon(slots: Array) -> void:
	_slots = slots.duplicate()
	visible = not slots.is_empty()
	for i in range(_cards.size()):
		_cards[i].visible = i < slots.size()
		if i >= slots.size():
			continue
		var slot: int = slots[i]
		var current := i == 0
		_portraits[i].texture = _hero_icon if slot == -1 else (_mentor_icon if slot <= -3 else _shield_icon)
		_portraits[i].modulate = Color.WHITE if current else Color("#ddd1c0")
		_numbers[i].text = "%d" % (slot + 1) if slot >= 0 else ""
		var edge := AMBER if current else (Color("#68533e") if slot >= 0 else Color("#56717c"))
		var style := DungeonStyle.box(Color("#30262b") if current else Color("#191c24"), edge, 2)
		style.set_border_width_all(2 if current else 1)
		style.set_corner_radius_all(5)
		_cards[i].add_theme_stylebox_override("panel", style)
