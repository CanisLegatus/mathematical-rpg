class_name CombatPortraitRail
extends HBoxContainer
## Short initiative horizon. Repeated entries intentionally show the same portrait.

const PUTNIK := preload("res://assets/ui/arena/concept/portrait_hero.webp")
const SHIELD := preload("res://assets/ui/arena/concept/portrait_skeleton.webp")
const GUARD := preload("res://assets/ui/arena/concept/portrait_guard.webp")
const MENTOR := preload("res://assets/woodcut/professor/mentor_portrait.webp")
const Art = preload("res://game/ui/engraved_arena_style.gd")
const AMBER := Color("#e8bf83")

var _cards: Array[PanelContainer] = []
var _portraits: Array[TextureRect] = []
var _numbers: Array[Label] = []
var _bars: Array[ProgressBar] = []
var _slots: Array = []
var _hero_icon: Texture2D
var _shield_icon: Texture2D
var _mentor_icon: AtlasTexture
var _foe_icons: Dictionary[int, Texture2D] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	alignment = BoxContainer.ALIGNMENT_BEGIN
	resized.connect(_fit)
	_hero_icon = PUTNIK
	_shield_icon = SHIELD
	var art_size := MENTOR.get_size()
	_mentor_icon = _crop(MENTOR, Rect2(art_size * Vector2(0.255, 0.035), art_size * Vector2(0.49, 0.49)))
	for i in range(7):
		var stand := VBoxContainer.new()
		stand.size_flags_horizontal = SIZE_EXPAND_FILL
		stand.add_theme_constant_override("separation", 1)
		stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(stand)
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(20, 54)
		stand.add_child(card)
		_cards.append(card)
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.clip_contents = true
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(portrait)
		_portraits.append(portrait)
		var number := Label.new()
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		number.add_theme_font_size_override("font_size", 8)
		number.add_theme_constant_override("outline_size", 4)
		number.add_theme_color_override("font_outline_color", Color("#151219"))
		number.add_theme_color_override("font_color", Color("#f5dfc2"))
		card.add_child(number)
		_numbers.append(number)
		var bar := DungeonStyle.bar(Color("#b6d02f"), 4)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size_flags_horizontal = SIZE_SHRINK_CENTER
		bar.size_flags_vertical = SIZE_SHRINK_END
		bar.custom_minimum_size.x = 34
		bar.show_percentage = false
		bar.max_value = 100
		stand.add_child(bar)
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
		_cards[i].get_parent().visible = i < slots.size()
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
			var portrait: Texture2D = GUARD if custom[slot] == "guard" else OutpostCombatArt.texture(custom[slot], "portrait")
			if portrait == GUARD:
				_portraits[i].texture = GUARD
			elif portrait != null:
				var dim := portrait.get_size()
				_portraits[i].texture = _crop(portrait, Rect2(dim * Vector2(0.11, 0.0), dim * Vector2(0.78, 0.73)))
		_portraits[i].modulate = Color.WHITE if current else Color("#e8d7a5")
		_numbers[i].text = "%d" % (slot + 1) if slot >= 0 else ""
		_bars[i].visible = health.has(slot) and not current
		_bars[i].value = float(health.get(slot, 0.0)) * 100.0
		_cards[i].add_theme_stylebox_override("panel", Art.skin("front" if current else "queue", 2))
	_fit()


func _fit() -> void:
	custom_minimum_size.y = 61
	var width := get_viewport_rect().size.x
	var visible_cards := clampi(floori((width - 100.0) / 47.0), 2, 5 if width < 620 else 7)
	for i in _cards.size():
		var shown := i < _slots.size() and i < visible_cards
		var cell := _cards[i].get_parent() as Control
		cell.visible = shown
		cell.size_flags_stretch_ratio = 1.12 if i == 0 else 1.0
		_cards[i].custom_minimum_size.y = 57 if i == 0 else 53
		_cards[i].custom_minimum_size.x = 0 if _slots.size() >= 4 else 52
		if _slots.size() < 4:
			cell.size_flags_horizontal = SIZE_FILL
		else:
			cell.size_flags_horizontal = SIZE_EXPAND_FILL
	queue_redraw()

func _draw() -> void:
	if _cards.is_empty() or _slots.is_empty():
		return
	var bounds := _cards[0].get_rect()
	var middle := bounds.get_center().x
	var y := bounds.end.y - 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(middle - 7, y), Vector2(middle + 7, y),
		Vector2(middle, y + 8)]), Color("#f6d280"))
