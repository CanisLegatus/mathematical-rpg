class_name EngravedArenaStyle
extends RefCounted

const SERIF = preload("res://assets/NotoSerif-Bold.ttf")
const INK := Color("#090e09")
const IVORY := Color("#faecc7")
const GREEN := Color("#cfe961")
const GOLD := Color("#f2c97c")
const CYAN := Color("#8be0e6")
const MUTED := Color("#c5b99d")
const RED := Color("#e3785b")
const FRAMES := {
	"panel": preload("res://assets/ui/arena/panel.svg"),
	"button": preload("res://assets/ui/arena/button.svg"),
	"chosen": preload("res://assets/ui/arena/chosen.svg"),
	"cast": preload("res://assets/ui/arena/cast.svg"),
	"muted": preload("res://assets/ui/arena/muted.svg"),
}

static func frame(kind: String, pad := 8) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = FRAMES[kind]
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_texture_margin(side, 10.0)
		style.set_content_margin(side, pad)
	return style

static func label(message: String, px: int, color := IVORY) -> Label:
	var result := Label.new()
	result.text = message
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", SERIF)
	result.add_theme_font_size_override("font_size", px)
	result.add_theme_color_override("font_color", color)
	return result

static func button(target: Button, active := false, main := false, px := 17) -> void:
	target.add_theme_font_override("font", SERIF)
	target.add_theme_font_size_override("font_size", px)
	target.add_theme_color_override("font_color", IVORY)
	target.add_theme_color_override("font_hover_color", Color.WHITE)
	target.add_theme_color_override("font_pressed_color", Color.WHITE)
	target.add_theme_color_override("font_disabled_color", MUTED.darkened(0.20))
	target.add_theme_stylebox_override("normal", frame("cast" if main else ("chosen" if active else "button"), 5))
	target.add_theme_stylebox_override("hover", frame("chosen", 5))
	target.add_theme_stylebox_override("pressed", frame("cast", 5))
	target.add_theme_stylebox_override("disabled", frame("muted", 5))
	target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func icon(id: String) -> Texture2D:
	var path := "res://assets/ui/arena/%s.svg" % id
	return load(path) as Texture2D

static func picture(id: String, ink_size: int) -> TextureRect:
	var result := TextureRect.new()
	result.texture = icon(id)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.custom_minimum_size = Vector2.ONE * ink_size
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

# HUD-only art; the original stage border remains on frame().
static func skin(kind: String, pad := 7) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/arena/concept/frame_%s.webp" % kind) as Texture2D
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_texture_margin(side, 11)
		style.set_content_margin(side, pad)
	return style

static func hud_button(target: Button, active := false, main := false, px := 19) -> void:
	button(target, active, main, px)
	target.add_theme_stylebox_override("normal", skin("cast" if main else ("chosen" if active else "button"), 5))
	target.add_theme_stylebox_override("hover", skin("cast" if main else "chosen", 5))
	target.add_theme_stylebox_override("pressed", skin("chosen", 5))
	target.add_theme_stylebox_override("disabled", skin("muted", 5))

static func concept_picture(id: String, dimensions: Vector2) -> TextureRect:
	var result := TextureRect.new()
	var path := "res://assets/ui/arena/concept/%s.webp" % id
	result.texture = load(path) as Texture2D if ResourceLoader.exists(path) else icon(id)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.custom_minimum_size = dimensions
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result
