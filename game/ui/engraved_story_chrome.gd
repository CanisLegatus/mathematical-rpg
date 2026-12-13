extends RefCounted
## Small shared components for scenes with a speaker, an object or a decision.

const ArtStyle := preload("res://game/ui/engraved_arena_style.gd")
const BRASS := Color("#84683d")
const SHADE := Color("#0e100bc0")


static func caption(value: String, tone: Color = ArtStyle.GOLD) -> Label:
	return ArtStyle.label(value, 11, tone)


static func prose(value: String = "", tone: Color = ArtStyle.IVORY, points := 16) -> Label:
	var label := DungeonStyle.label(value, points, tone)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func panel(target: PanelContainer, padding := 14) -> void:
	target.add_theme_stylebox_override("panel", ArtStyle.skin("panel", padding))


static func button(value: String, primary := false, points := 15, height := 44) -> Button:
	var target := DungeonStyle.button(value, height, points)
	ArtStyle.hud_button(target, false, primary, points)
	target.focus_mode = Control.FOCUS_ALL
	return target


static func option(value: String, primary := false) -> Button:
	var target := button(value, primary, 15, 44)
	target.alignment = HORIZONTAL_ALIGNMENT_LEFT
	target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for state in ["normal", "hover", "pressed", "disabled"]:
		var ink := target.get_theme_stylebox(state).duplicate() as StyleBox
		ink.set_content_margin(SIDE_LEFT, 13)
		ink.set_content_margin(SIDE_RIGHT, 27)
		ink.set_content_margin(SIDE_TOP, 6)
		ink.set_content_margin(SIDE_BOTTOM, 6)
		target.add_theme_stylebox_override(state, ink)
	var chevron := ArtStyle.label("›", 19, ArtStyle.GOLD)
	target.add_child(chevron)
	chevron.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	chevron.offset_left = -24
	chevron.offset_right = -9
	chevron.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chevron.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return target


static func divider() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.custom_minimum_size.y = 9
	var left := DungeonStyle.shade(BRASS)
	root.add_child(left)
	left.anchor_left = 0.0
	left.anchor_right = 1.0
	left.anchor_top = 0.5
	left.anchor_bottom = 0.5
	left.offset_top = -0.5
	left.offset_bottom = 0.5
	var lozenge := ArtStyle.label("◆", 9, ArtStyle.GOLD)
	root.add_child(lozenge)
	lozenge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lozenge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lozenge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return root


static func portrait_book(root: ColorRect, badge: String, close_action: Callable) -> Dictionary:
	root.color = Color("#151711")
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var art := DungeonStyle.image_rect(null, true)
	root.add_child(art)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#15171100"), root.color])
	var fade_texture := GradientTexture2D.new()
	fade_texture.gradient = gradient
	fade_texture.fill_from = Vector2.ZERO
	fade_texture.fill_to = Vector2(0, 1)
	var fade := DungeonStyle.image_rect(fade_texture, false)
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(fade)

	var badge_plate := PanelContainer.new()
	badge_plate.add_theme_stylebox_override("panel", ArtStyle.skin("button", 8))
	badge_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(badge_plate)
	badge_plate.position = Vector2(13, 14)
	badge_plate.add_child(caption(badge))

	var frame := PanelContainer.new()
	panel(frame, 13)
	root.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	frame.add_child(scroll)
	var sheet := DungeonStyle.column(6)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sheet)
	var title := ArtStyle.label("", 25)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.add_child(title)
	sheet.add_child(divider())
	var line := prose()
	sheet.add_child(line)
	var choices := DungeonStyle.column(5)
	sheet.add_child(choices)

	var close := button("×", false, 21, 44)
	close.custom_minimum_size.x = 44
	close.tooltip_text = "Закрыть диалог"
	close.pressed.connect(close_action)
	root.add_child(close)
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close.offset_left = -57
	close.offset_right = -13
	close.offset_top = 13
	close.offset_bottom = 57

	var fit := func() -> void:
		var landscape := root.size.x > root.size.y * 1.15
		var margin := minf(13 + maxf(0.0, root.size.x - 620) * 0.5, 65.0) if not landscape else 13.0
		_art_bounds(art, Rect2(0.0, 0.0, 0.51, 1.0) if landscape else Rect2(0.0, 0.0, 1.0, 0.54))
		_art_bounds(fade, Rect2(0.0, 0.65, 0.51, 0.35) if landscape else Rect2(0.0, 0.31, 1.0, 0.23))
		frame.set_anchor_and_offset(SIDE_LEFT, 0.49 if landscape else 0.0, margin)
		frame.set_anchor_and_offset(SIDE_TOP, 0.0 if landscape else 0.43, 62.0 if landscape else 0.0)
		frame.set_anchor_and_offset(SIDE_RIGHT, 1.0, -margin)
		frame.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -13.0)
	root.resized.connect(fit)
	fit.call()
	return {"art": art, "title": title, "line": line, "choices": choices, "scroll": scroll}


static func _art_bounds(art: Control, bounds: Rect2) -> void:
	art.set_anchor_and_offset(SIDE_LEFT, bounds.position.x, 0)
	art.set_anchor_and_offset(SIDE_TOP, bounds.position.y, 0)
	art.set_anchor_and_offset(SIDE_RIGHT, bounds.end.x, 0)
	art.set_anchor_and_offset(SIDE_BOTTOM, bounds.end.y, 0)
