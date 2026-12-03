class_name DungeonStyle
extends RefCounted

const INK := Color("#0b0f15")
const PANEL := Color("#151b23")
const LINE := Color("#514336")
const PAPER := Color("#f3e9d8")
const MUTED := Color("#b5a99b")
const GOLD := Color("#dfb47a")
const STEEL := Color("#78b5b9")
const RED := Color("#c66b60")
const SANS: Font = preload("res://assets/NotoSans-Regular.ttf")
const SERIF: Font = preload("res://assets/NotoSerif-Bold.ttf")
const BACKDROP: Texture2D = preload("res://assets/backdrop.png")
const PANEL_ART: Texture2D = preload("res://assets/panel.png")


static func make_theme() -> Theme:
	var result := Theme.new()
	result.default_font = SANS
	result.default_font_size = 16
	result.set_color("font_color", "Label", PAPER)
	for control_type in ["Button", "LineEdit"]:
		result.set_color("font_color", control_type, PAPER)
		result.set_color("font_hover_color", control_type, PAPER)
		result.set_color("font_pressed_color", control_type, PAPER)
		result.set_color("font_disabled_color", control_type, Color("#7c756b"))
		result.set_color("font_placeholder_color", control_type, MUTED)
		result.set_stylebox("normal", control_type, box(PANEL, LINE))
		result.set_stylebox("focus", control_type, box(Color.TRANSPARENT, GOLD))
	result.set_stylebox("hover", "Button", box(Color("#26292c"), GOLD))
	result.set_stylebox("pressed", "Button", box(Color("#3d3026"), GOLD))
	result.set_stylebox("disabled", "Button", box(Color("#12161d"), Color("#343034")))
	result.set_stylebox("background", "ProgressBar", box(Color("#1a2028"), Color.TRANSPARENT, 0))
	return result


static func box(fill: Color, border: Color, padding: int = 8) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(1)
	result.set_corner_radius_all(3)
	result.content_margin_left = padding
	result.content_margin_right = padding
	result.content_margin_top = padding
	result.content_margin_bottom = padding
	return result


static func art_panel(alpha: float = 1.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = PANEL_ART
	style.modulate_color = Color(1, 1, 1, alpha)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 18)
		style.set_content_margin(side, 15)
	return style


static func label(caption: String, font_size: int, color: Color = PAPER, heading: bool = false) -> Label:
	var result := Label.new()
	result.text = caption
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	if heading:
		result.add_theme_font_override("font", SERIF)
	return result


static func button(caption: String, min_height: int, font_size: int = 16) -> Button:
	var result := Button.new()
	result.text = caption
	result.custom_minimum_size.y = min_height
	result.add_theme_font_size_override("font_size", font_size)
	result.focus_mode = Control.FOCUS_NONE
	return result


static func bar(color: Color, min_height: int) -> ProgressBar:
	var result := ProgressBar.new()
	result.show_percentage = false
	result.custom_minimum_size.y = min_height
	result.add_theme_stylebox_override("fill", box(color, Color.TRANSPARENT, 0))
	return result


static func column(separation: int) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	return result


static func image_rect(texture: Texture2D, crop: bool) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if crop else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func shade(color: Color) -> ColorRect:
	var result := ColorRect.new()
	result.color = color
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result
