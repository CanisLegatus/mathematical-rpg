class_name ProfessorArenaFX
extends Control
## Thin geometry aligns with the character animations without baking it into
## the arena or the fighter portraits.

var _kind := &""
var _source := Vector2.ZERO
var _target := Vector2.ZERO
var _age := 1.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)


func fire(kind: StringName, source: Vector2, target: Vector2) -> void:
	_kind = kind
	_source = source
	_target = target
	_age = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= 0.30:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var age := clampf(_age / 0.30, 0.0, 1.0)
	var a := pow(1.0 - age, 1.3)
	if a <= 0.0:
		return
	var u := clampf(minf(size.x, size.y) / 400.0, 0.5, 1.8)
	var p := size * _source
	var q := size * _target
	var bright := Color(0.62, 0.86, 1.0, a)
	if _kind in [&"ward", &"shield"]:
		if _kind == &"shield":
			bright = Color(0.99, 0.82, 0.51, a)
		var radius := (22.0 + age * 15.0) * u
		draw_arc(p, radius, -PI * 0.65, PI * 0.65, 27, bright, 2.4 * u, true)
		draw_arc(p, radius + 4.0 * u, -PI * 0.49, PI * 0.49, 18, Color(bright, a * 0.38), 3.2 * u, true)
		for y in [-12.0, 0.0, 12.0]:
			draw_circle(p + Vector2(radius * 0.78, y * u), 1.5 * u, bright)
		return
	if _kind == &"slash":
		bright = Color(1.0, 0.81, 0.54, a)
		var v := p.lerp(q, minf(age * 2.2, 1.0))
		draw_arc(v, 18.0 * u, -PI * 0.68, PI * 0.49, 24, bright, 2.4 * u, true)
		draw_arc(v, 21.0 * u, -PI * 0.60, PI * 0.41, 22, Color(bright, a * 0.24), 4.0 * u, true)
		return
	var head := p.lerp(q, minf(age * 1.6, 1.0))
	var length := (24.0 if _kind == &"weak" else 46.0) * u
	for i in range(2 if _kind == &"weak" else 3):
		var tip := head + Vector2(-absf(float(i) - 1.0) * 12.0, (float(i) - 1.0) * 7.0) * u
		draw_line(tip - Vector2(length, 0), tip, Color(bright, a * 0.35), 5.0 * u, true)
		draw_line(tip - Vector2(length, 0), tip, bright, 1.35 * u, true)
		draw_polyline(PackedVector2Array([tip - Vector2(6.0, 4.0) * u, tip, tip - Vector2(6.0, -4.0) * u]), bright, 1.35 * u, true)
