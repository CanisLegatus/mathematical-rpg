class_name FieldBodyImpact
extends Node2D
## Presentation only: one actual collision creates the fragments and sound.
const HIT := preload("res://assets/sfx/door-impact.wav")
const LOW := preload("res://assets/sfx/professor-book.wav")
const BLOOD := [Color("#831b2c"), Color("#d6314c"), Color("#fa5367")]
const DEBRIS := [Color("#55404a"), Color("#9c7e5d"), Color("#ccab87")]
const WATER := [Color("#6b9eb6"), Color("#a2bfd0"), Color("#cfdfdc")]

class Speck:
	var p: Vector2
	var v: Vector2
	var angle: float
	var spin: float
	var extent: float
	var tint: Color
	var ttl: float
	var dust := false

var _specks: Array[Speck] = []
var _rng := RandomNumberGenerator.new()
var _audio: AudioStreamPlayer
var _bass: AudioStreamPlayer
var _age := 2.0
var _center := Vector2.ZERO
var _forward := Vector2.RIGHT
var _damage := 0
var _warning_cells: Array[Vector2] = []
var _warning_age := 0.0
var _warning_surge := false


func _ready() -> void:
	_rng.randomize()
	_audio = AudioStreamPlayer.new()
	_audio.stream = HIT
	add_child(_audio)
	_bass = AudioStreamPlayer.new()
	_bass.stream = LOW
	add_child(_bass)
	set_process(false)


func _exit_tree() -> void:
	if _audio != null:
		_audio.stop()
	if _bass != null:
		_bass.stop()


func warn(points: Array[Vector2], surge := false) -> void:
	_warning_cells = points
	_warning_surge = surge
	set_process(not _warning_cells.is_empty() or not _specks.is_empty() or _age < 1.08)
	queue_redraw()


func spray(point: Vector2, incoming: Vector2, damage: int, wall: bool) -> void:
	_center = point
	_forward = incoming.normalized()
	_damage = damage
	_age = 0.0
	for i in range(54 if wall else 23):
		var mote := Speck.new()
		mote.p = point + _forward.orthogonal() * _rng.randf_range(-4.5, 4.5)
		var heading := -_forward.rotated(_rng.randf_range(-0.88, 0.88))
		mote.v = heading * _rng.randf_range(42.0, 174.0) + _forward.orthogonal() * _rng.randf_range(-18.0, 18.0)
		mote.tint = WATER[i % 3] if i % 4 == 0 else (DEBRIS[i % 3] if i % 3 == 0 or damage == 0 else BLOOD[i % 3])
		mote.dust = i % 9 == 0
		mote.extent = _rng.randf_range(1.0, 3.3) * (1.7 if mote.dust else 1.0)
		mote.spin = _rng.randf_range(-9.0, 9.0)
		mote.angle = mote.v.angle()
		mote.ttl = _rng.randf_range(0.35, 0.85)
		_specks.append(mote)
	while _specks.size() > 154:
		_specks.pop_front()
	if wall:
		_audio.pitch_scale = 0.80
		_audio.volume_db = -3.0
		_audio.play()
	_bass.pitch_scale = 0.67 if wall else 0.88
	_bass.volume_db = -6.0 if wall else -10.0
	_bass.play()
	set_process(true)
	queue_redraw()


func reset() -> void:
	_specks.clear()
	_warning_cells.clear()
	_age = 2.0
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	_warning_age = fposmod(_warning_age + delta, 30.0)
	for i in range(_specks.size() - 1, -1, -1):
		var p := _specks[i]
		p.ttl -= delta
		if p.ttl <= 0.0:
			_specks.remove_at(i)
			continue
		p.p += p.v * delta
		p.v *= exp(-4.6 * delta)
		p.angle += p.spin * delta
	if _specks.is_empty() and _warning_cells.is_empty() and _age >= 1.08:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for i in range(_warning_cells.size()):
		var point := _warning_cells[i]
		var pulse := 0.67 + 0.33 * sin(_warning_age * 8.0 - float(i) * 0.33)
		var tile := Rect2(point - Vector2.ONE * 13.5, Vector2.ONE * 27.0)
		var strength := 1.0 if _warning_surge else 0.48
		draw_rect(tile, Color(0.64, 0.17, 0.087, 0.17 * pulse * strength))
		draw_rect(tile, Color(0.91, 0.35, 0.16, 0.42 * pulse * strength), false, 1.0)
	for particle in _specks:
		var alpha := minf(1.0, particle.ttl * 3.8)
		var p := particle.p
		if particle.dust:
			draw_circle(p, particle.extent, Color(particle.tint, alpha * 0.40), true, -1.0, true)
		else:
			var u := Vector2.from_angle(particle.angle) * particle.extent
			var side := u.orthogonal() * 0.42
			draw_colored_polygon(PackedVector2Array([p + u, p + side, p - u, p - side]), Color(particle.tint, alpha))
	if _age < 0.18:
		var glow := Vector2(9, 8).lerp(Vector2(24, 21), _age / 0.18)
		draw_circle(_center, glow.length() * 0.68, Color(1.0, 0.63, 0.43, (0.18 - _age) * 1.9), true, -1.0, true)
	if _damage > 0 and _age < 1.0:
		var text := "−%d" % _damage
		var point := _center + Vector2(-14, -17.0 - 20.0 * _age) - _forward * 15.0
		var font := ThemeDB.fallback_font
		var alpha := minf(1.0, (1.0 - _age) * 3.8)
		draw_string_outline(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.14, 0.04, 0.08, alpha))
		draw_string(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.53, 0.53, alpha))
