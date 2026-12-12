class_name CombatPortraitRail
extends HBoxContainer
## Short initiative horizon. Repeated entries intentionally show the same portrait.

const PUTNIK := preload("res://assets/woodcut/hero/battle_poses.webp")
const SHIELD := preload("res://assets/woodcut/skeleton/field.webp")
const MENTOR := preload("res://assets/woodcut/professor/mentor_portrait.webp")
const Art = preload("res://game/ui/engraved_arena_style.gd")
const AMBER := Color("#e8bf83")

var _cards: Array[PanelContainer] = []
var _portraits: Array[TextureRect] = []
var _numbers: Array[Label] = []
var _bars: Array[ProgressBar] = []
var _slots: Array = []
var _hero_icon: AtlasTexture
var _shield_icon: AtlasTexture
var _mentor_icon: AtlasTexture
var _foe_icons: Dictionary[int, Texture2D] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_BEGIN
	resized.connect(_fit)
	_hero_icon = _crop(PUTNIK, Rect2(94, 21, 139, 137))
	_shield_icon = _crop(SHIELD, Rect2(33, 5, 65, 66))
	var art_size := MENTOR.get_size()
	_mentor_icon = _crop(MENTOR, Rect2(art_size * Vector2(0.255, 0.035), art_size * Vector2(0.49, 0.49)))
	for i in range(7):
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(46, 61)
		add_child(card)
		_cards.append(card)
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.clip_contents = true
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
		var bar := DungeonStyle.bar(Art.GREEN, 3)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size_flags_horizontal = SIZE_SHRINK_CENTER
		bar.size_flags_vertical = SIZE_SHRINK_END
		bar.custom_minimum_size.x = 28
		bar.show_percentage = false
		bar.max_value = 100
		card.add_child(bar)
		_bars.append(bar)
	hide()


func _crop(source: Texture2D, region: Rect2) -> AtlasTexture:
	var glyph := AtlasTexture.new()
	glyph.atlas = source
	glyph.region = region
	glyph.filter_clip = true
	return glyph


func show_horizon(slots: Array, kinds: Array[int] = [], custom := {}, health := {}) -> void:
	_slots = slots.duplicate()
	visible = not slots.is_empty()
	for i in range(_cards.size()):
		_cards[i].visible = i < slots.size()
		if i >= slots.size():
			continue
		var slot: int = slots[i]
		var current := i == 0
		var icon: Texture2D = _shield_icon
		if slot >= 0 and slot < kinds.size() and kinds[slot] != EnemyProfile.Kind.SHIELD:
			var kind := kinds[slot]
			if not _foe_icons.has(kind):
				var art := OutpostFoeArt.texture(kind, "field")
				if art != null:
					var d := art.get_size()
					_foe_icons[kind] = _crop(art, Rect2(d * Vector2(0.16, 0.14 if kind != EnemyProfile.Kind.RAT else 0.28),
						d * Vector2(0.68, 0.63)))
			icon = _foe_icons.get(kind, _shield_icon)
		_portraits[i].texture = _hero_icon if slot == -1 else (_mentor_icon if slot <= -3 else icon)
		if custom.has(slot):
			var portrait: Texture2D = OutpostCombatArt.texture(custom[slot], "portrait")
			if portrait != null:
				var dim := portrait.get_size()
				_portraits[i].texture = _crop(portrait, Rect2(dim * Vector2(0.17, 0.04), dim * Vector2(0.66, 0.58)))
		_portraits[i].modulate = Color("#fff1c7") if current else Color("#ded2ae")
		_numbers[i].text = "%d" % (slot + 1) if slot >= 0 else ""
		_bars[i].visible = health.has(slot)
		_bars[i].value = float(health.get(slot, 0.0)) * 100.0
		_cards[i].add_theme_stylebox_override("panel", Art.frame("chosen" if current else "panel", 2))
	_fit()


func _fit() -> void:
	var visible_cards := clampi(floori((get_viewport_rect().size.x - 139.0) / 50.0), 2, 5 if get_viewport_rect().size.x < 620 else 7)
	for i in _cards.size():
		_cards[i].visible = i < _slots.size() and i < visible_cards
