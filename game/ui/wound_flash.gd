class_name WoundFlash
extends ColorRect

const VIGNETTE := preload("res://game/ui/wound_flash.gdshader")
var _fade: Tween


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = VIGNETTE
	material = shader_material
	hide()


func play() -> void:
	clear()
	show()
	modulate.a = 1.0
	_fade = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_interval(0.08)
	_fade.tween_property(self, "modulate:a", 0.0, 0.55)
	_fade.tween_callback(hide)


func clear() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	hide()
