class_name KnowledgeSpellFX
extends Node2D
## Short, deterministic canvas effects. No textures from disk; the same radial
## falloff is batched for every glow and each burst has a fixed draw budget.

signal meteor_impact(index: int, point: Vector2)

const HEAL_SECONDS := 1.30
const METEOR_SECONDS := 1.55
const METEOR_FIRST_CONTACT := 0.32
const METEOR_LAST_CONTACT := 0.78
const METEOR_FLIGHT_SECONDS := 0.19
const METEOR_DESCENT: AudioStream = preload("res://assets/sfx/starfall-descent.wav")
const METEOR_IMPACT: AudioStream = preload("res://assets/sfx/starfall-impact.wav")
const METEOR_IMPACT_GAP := 0.075
const METEOR_VOICES := 3
const _GLOW_CORE := Color("#deffc8")
const _HEAL_GREEN := Color("#76f37c")
const _HEAL_DEEP := Color("#17ae79")
const _METEOR_CORE := Color("#fff1c3")
const _METEOR_GOLD := Color("#ffa749")
const _METEOR_HOT := Color("#ff5626")
const _METEOR_DUSK := Color("#8c4840")
const _TRAIL_COLORS := [_METEOR_HOT, _METEOR_GOLD, _METEOR_CORE]

enum _Kind { NONE, HEAL, METEOR }

var _kind := _Kind.NONE
var _elapsed := 0.0
var _scale := 1.0
var _origin := Vector2.ZERO
var _points := PackedVector2Array()
var _landings := PackedFloat32Array()
var _beams := PackedVector2Array()
var _density_gain := PackedFloat32Array()
var _next_impact := 0
var _generation := 0
var _radial: GradientTexture2D
var _descent_sound: AudioStreamPlayer
var _impact_sounds: Array[AudioStreamPlayer] = []
var _impact_voice := 0
var _descent_started := false
var _last_impact_audio := -1.0


func _ready() -> void:
	_descent_sound = _audio_player("MeteorDescent", METEOR_DESCENT, -8.0)
	for i in METEOR_VOICES:
		_impact_sounds.append(_audio_player("MeteorImpact%d" % i, METEOR_IMPACT, -6.0))
	var glow := Gradient.new()
	glow.offsets = PackedFloat32Array([0.0, 0.18, 0.42, 0.72, 1.0])
	glow.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.78), Color(1, 1, 1, 0.30),
		Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.0),
	])
	_radial = GradientTexture2D.new()
	_radial.width = 64
	_radial.height = 64
	_radial.gradient = glow
	_radial.fill = GradientTexture2D.FILL_RADIAL
	_radial.fill_from = Vector2(0.5, 0.5)
	_radial.fill_to = Vector2(1.0, 0.5)
	var light_pass := CanvasItemMaterial.new()
	light_pass.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = light_pass
	set_process(_kind != _Kind.NONE)


func _audio_player(label: String, clip: AudioStream, level: float) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = label
	voice.stream = clip
	voice.volume_db = level
	add_child(voice)
	return voice


func heal(point: Vector2, width_scale: float = 1.0) -> void:
	clear()
	_origin = point
	_scale = clampf(width_scale, 0.45, 2.2)
	_kind = _Kind.HEAL
	set_process(true)
	queue_redraw()


func meteor(points: Array[Vector2], width_scale: float = 1.0) -> void:
	clear()
	if points.is_empty():
		return
	_scale = clampf(width_scale, 0.45, 2.2)
	_points = PackedVector2Array(points)
	var gap := minf(0.09, (METEOR_LAST_CONTACT - METEOR_FIRST_CONTACT) / float(maxi(1, points.size() - 1)))
	for i in points.size():
		_landings.append(METEOR_FIRST_CONTACT + gap * i)
		# Distinct start positions are all outside the top-left corner of the
		# arena; every visible streak travels down and right into its anchor.
		var launch := Vector2(-34.0 - 20.0 * _rand(i * 3 + 151), -25.0 - 32.0 * _rand(i * 3 + 52))
		_beams.append(launch * _scale)
		var neighbors := 1.0
		for j in points.size():
			if i != j:
				neighbors += 1.0 - smoothstep(0.0, 62.0 * _scale, points[i].distance_to(points[j]))
		_density_gain.append(1.0 / sqrt(neighbors))
	_kind = _Kind.METEOR
	set_process(true)
	queue_redraw()


func clear() -> void:
	_generation += 1
	_kind = _Kind.NONE
	_elapsed = 0.0
	_points.clear()
	_landings.clear()
	_beams.clear()
	_density_gain.clear()
	_next_impact = 0
	_descent_started = false
	_last_impact_audio = -1.0
	_impact_voice = 0
	if _descent_sound != null:
		_descent_sound.stop()
	for voice in _impact_sounds:
		voice.stop()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if _kind == _Kind.METEOR:
		var generation := _generation
		if not _descent_started and _elapsed >= _landings[0] - METEOR_FLIGHT_SECONDS:
			_descent_started = true
			_descent_sound.play()
		var sounded := false
		while _next_impact < _landings.size() and _elapsed >= _landings[_next_impact]:
			var index := _next_impact
			_next_impact += 1
			var landing := float(_landings[index])
			if not sounded and landing - _last_impact_audio >= METEOR_IMPACT_GAP:
				var voice := _impact_sounds[_impact_voice]
				_impact_voice = (_impact_voice + 1) % METEOR_VOICES
				_last_impact_audio = landing
				voice.pitch_scale = [0.96, 1.05, 0.90, 1.02][index % 4]
				voice.volume_db = -4.5 if index == 0 else -8.0
				voice.play()
				sounded = true
			meteor_impact.emit(index, _points[index])
			if generation != _generation:
				return
		if _elapsed >= METEOR_SECONDS:
			clear()
			return
	elif _kind == _Kind.HEAL and _elapsed >= HEAL_SECONDS:
		clear()
		return
	queue_redraw()


func _draw() -> void:
	match _kind:
		_Kind.HEAL:
			_draw_heal()
		_Kind.METEOR:
			for i in _points.size():
				var time := _elapsed - _landings[i]
				if time < 0.0:
					_draw_meteor(i, time)
				else:
					_draw_impact(i, time)


func _draw_heal() -> void:
	var t := _elapsed
	var visibility := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.83, HEAL_SECONDS, t))
	if visibility < 0.005:
		return
	var floor := _origin + Vector2.UP * _scale * 2.0
	var center := _origin + Vector2.UP * _scale * 48.0
	var burst := smoothstep(0.14, 0.40, t) * (1.0 - smoothstep(0.50, 0.90, t))
	_glow(center, Vector2(130.0, 162.0) * _scale, _tone(_HEAL_DEEP, visibility * 0.28))
	_glow(floor, Vector2(154.0, 47.0) * _scale, _tone(_HEAL_GREEN, visibility * 0.46))
	_glow(center + Vector2.UP * 5.0 * _scale, Vector2(92.0, 127.0) * _scale, _tone(_HEAL_GREEN, burst * 0.29))
	_ring(floor, (28.0 + 29.0 * smoothstep(0.0, 0.65, t)) * _scale, 0.30,
		_tone(_HEAL_GREEN, visibility * 0.70), 1.5 * _scale, t * 1.5)
	_ring(floor, (13.0 + 52.0 * smoothstep(0.22, 0.97, t)) * _scale, 0.32,
		_tone(_GLOW_CORE, burst * 0.52), 1.3 * _scale, -t, 0.76)
	# Opposite helices use short segments so the luminous part visibly rolls
	# around the target rather than painting an opaque coil over the sprite.
	for band in 2:
		for step in 33:
			var u := float(step) / 33.0
			var v := float(step + 1) / 33.0
			var rotation := t * (10.4 if band == 0 else -8.7) + float(band) * 2.9
			var a := rotation + u * TAU * (1.33 if band == 0 else -1.63)
			var b := rotation + v * TAU * (1.33 if band == 0 else -1.63)
			var alpha := (0.25 + 0.75 * smoothstep(-0.15, 0.85, sin((a + b) * 0.5))) * visibility
			alpha *= sin(PI * (u * 0.86 + 0.07)) * (1.0 if band == 0 else 0.64)
			var p := _helix_point(floor, a, u)
			var q := _helix_point(floor, b, v)
			draw_line(p, q, _tone(_HEAL_DEEP, alpha * 0.50), 8.0 * _scale, true)
			draw_line(p, q, _tone(_HEAL_GREEN, alpha * 0.75), 3.2 * _scale, true)
			draw_line(p, q, _tone(_GLOW_CORE, alpha * 0.72), 1.05 * _scale, true)
	for i in 84:
		var release := _rand(i * 7 + 4)
		var age := (t - release * 0.57) / (0.34 + 0.37 * _rand(i * 7 + 5))
		if age <= 0.0 or age >= 1.0:
			continue
		var radius := lerpf(11.0, 49.0, _rand(i * 7 + 8)) * (0.74 + 0.34 * age)
		var angle := TAU * _rand(i * 7 + 6) + age * (3.0 + 4.7 * release)
		var elevation := age * (48.0 + 85.0 * _rand(i * 7 + 7))
		var there := floor + Vector2(cos(angle) * radius, sin(angle) * radius * 0.23 - elevation) * _scale
		var alpha := sin(age * PI) * visibility * lerpf(0.39, 0.91, _rand(i * 7 + 9))
		var spark := _tone(_HEAL_GREEN.lerp(_GLOW_CORE, release * release), alpha)
		var size := (0.75 + release * 1.45) * _scale
		if i % 9 == 0:
			_cross(there, size * 2.25, spark)
		elif i % 4 == 0:
			var motion := Vector2(-sin(angle) * 0.82, -0.78) * size * 2.9
			draw_line(there - motion, there, spark, size * 0.75, true)
		else:
			draw_circle(there, size, spark, true, -1.0, true)


func _helix_point(floor: Vector2, angle: float, height: float) -> Vector2:
	var radius := 47.0 - 24.0 * height + 4.0 * sin(height * TAU)
	return floor + Vector2(cos(angle) * radius, sin(angle) * radius * 0.25 - height * 103.0) * _scale


func _draw_meteor(index: int, time: float) -> void:
	if time < -METEOR_FLIGHT_SECONDS:
		return
	var point := _points[index]
	var launch := _beams[index]
	var direction := (point - launch).normalized()
	var progress := clampf(1.0 + time / METEOR_FLIGHT_SECONDS, 0.0, 1.0)
	var head := launch.lerp(point, lerpf(progress, progress * progress, 0.28))
	var opacity := smoothstep(0.0, 0.30, progress)
	var length := minf((head - launch).length(), (59.0 + 92.0 * progress) * _scale)
	var width := (5.0 + 4.0 * progress) * _scale
	_trail(head, direction, length, width, opacity)
	_glow(head, Vector2(52.0, 46.0) * _scale, _tone(_METEOR_HOT, opacity * 0.49))
	_glow(head, Vector2(29.0, 27.0) * _scale, _tone(_METEOR_GOLD, opacity * 0.74))
	draw_line(head - direction * width * 0.64, head, _tone(_METEOR_CORE, opacity), width * 0.48, true)
	# Broken pieces along the wake taper to pinpoints rather than a solid beam.
	for i in 11:
		var u := float(i + 1) / 12.0
		var side := (_rand(index * 31 + i * 7) - 0.5) * 15.0 * u * _scale
		var at := head - direction * (length * u) + direction.orthogonal() * side
		var spark := _tone(_METEOR_GOLD, opacity * (1.0 - u) * 0.60)
		draw_line(at - direction * (4.0 + 17.0 * u) * _scale, at, spark, 1.1 * _scale, true)
	# Ground rune shows where the mass is going a split second before contact.
	_ring(point, (31.0 - 12.0 * progress) * _scale, 0.30, _tone(_METEOR_GOLD, opacity * 0.45), 1.0 * _scale)


func _trail(head: Vector2, direction: Vector2, length: float, width: float, opacity: float) -> void:
	var normal := direction.orthogonal()
	for layer in 3:
		var ratio := 1.0 - float(layer) * 0.27
		var radius := width * (1.0 - float(layer) * 0.29)
		var tail := head - direction * length * ratio
		var neck := head - direction * length * 0.19
		var tint: Color = _TRAIL_COLORS[layer]
		var points := PackedVector2Array([
			tail, neck + normal * radius, head + normal * radius * 0.31,
			head + direction * radius * 0.58, head - normal * radius * 0.31,
			neck - normal * radius,
		])
		var colors := PackedColorArray([
			_tone(tint, 0.0), _tone(tint, opacity * 0.44), _tone(tint, opacity * 0.94),
			_tone(tint, opacity * 0.86), _tone(tint, opacity * 0.95), _tone(tint, opacity * 0.48),
		])
		draw_polygon(points, colors)


func _draw_impact(index: int, t: float) -> void:
	if t >= 0.75:
		return
	var point := _points[index]
	var quantity := _points.size()
	# Dense battles trade per-anchor debris for a fuller, overlapping volley.
	var budget := maxi(13, mini(47, floori(215.0 / float(quantity))))
	var strength := lerpf(1.0, 0.73, clampf(float(quantity - 1) / 11.0, 0.0, 1.0))
	var unit := _scale * strength
	var age := t / 0.75
	var pop := (1.0 - smoothstep(0.005, 0.23, t)) * strength * _density_gain[index]
	var afterglow := (1.0 - smoothstep(0.10, 0.57, t)) * strength * _density_gain[index]
	var growth := 1.0 - pow(1.0 - clampf(t / 0.41, 0.0, 1.0), 2.25)
	var direction := (point - _beams[index]).normalized()
	if t < 0.12:
		var remnant := 1.0 - smoothstep(0.025, 0.12, t)
		_trail(point, direction, 84.0 * unit * remnant, 9.0 * unit, remnant * 0.56)
	_glow(point, Vector2(128.0, 52.0) * unit, _tone(_METEOR_HOT, 0.67 * afterglow))
	_glow(point + Vector2.UP * (16.0 + 34.0 * growth) * unit, Vector2(59.0, 93.0) * unit,
		_tone(_METEOR_GOLD, 0.75 * pop))
	_glow(point + Vector2.UP * 11.0 * unit, Vector2(45.0, 42.0) * unit, _tone(_METEOR_CORE, 0.87 * pop))
	_ring(point, (12.0 + 60.0 * growth) * unit, 0.30, _tone(_METEOR_GOLD, 0.76 * afterglow), 2.4 * unit, float(index))
	var second_ring := smoothstep(0.042, 0.35, t)
	_ring(point, (5.0 + 54.0 * second_ring) * unit, 0.32,
		_tone(_METEOR_CORE, 0.45 * smoothstep(0.015, 0.12, t) * afterglow), 1.15 * unit, -2.0, 0.83)
	if pop > 0.03:
		var radius := (17.0 + 33.0 * growth) * unit
		for i in 7:
			var angle := lerpf(-PI + 0.20, -0.20, float(i) / 6.0)
			var lance := Vector2.from_angle(angle)
			var skew := _rand(index * 47 + i)
			var end := point + lance * radius * lerpf(0.57, 1.5, skew)
			var side := lance.orthogonal() * unit * (3.0 + 4.0 * skew)
			var hot := point + lance * radius * 0.25
			draw_polygon(PackedVector2Array([point - side, hot - side, end, hot + side, point + side]),
				PackedColorArray([_tone(_METEOR_HOT, 0.0), _tone(_METEOR_GOLD, pop * 0.63),
					_tone(_METEOR_GOLD, 0.0), _tone(_METEOR_CORE, pop * 0.50), _tone(_METEOR_HOT, 0.0)]))
	for i in budget:
		var seed_id := i * 11 + index * 149
		var lifetime := 0.26 + 0.44 * _rand(seed_id + 4)
		if t > lifetime:
			continue
		var phase := t / lifetime
		var angle := TAU * _rand(seed_id + 6)
		var front := i % 4 == 0
		var radius := (19.0 + 84.0 * _rand(seed_id + 5)) * unit * (1.0 - pow(1.0 - phase, 2.35))
		var ceiling := (13.0 + 27.0 * _rand(seed_id + 3)) if front else (26.0 + 76.0 * _rand(seed_id + 3))
		var elevation := ceiling * unit * 4.0 * phase * (1.0 - phase)
		var at := point + Vector2(cos(angle) * radius, sin(angle) * radius * 0.34 - elevation)
		var value := (1.0 - smoothstep(0.35, 1.0, phase)) * strength
		var tint := _METEOR_CORE.lerp(_METEOR_GOLD, smoothstep(0.0, 0.48, phase)).lerp(
			_METEOR_HOT, smoothstep(0.25, 0.92, phase))
		var size := (0.7 + 2.4 * _rand(seed_id + 10)) * unit
		if front or i % 3 == 0:
			var drift := Vector2(cos(angle) * (1.40 if front else 0.83), sin(angle) * 0.28 - (1.0 - 2.0 * phase) * (0.25 if front else 0.90))
			draw_line(at - drift * size * (4.4 - 2.1 * phase), at, _tone(tint, value * 0.86), size * 0.67, true)
		else:
			draw_circle(at, size, _tone(tint, value * 0.75), true, -1.0, true)
	# Low smoldering dust is drawn mainly after the core and never covers limbs.
	if age > 0.13:
		for i in mini(9, floori(float(budget) / 3.0)):
			var dir := -1.0 if i % 2 == 0 else 1.0
			var x := dir * lerpf(9.0, 53.0, _rand(index * 19 + i + 25)) * unit * growth
			var y := (5.0 + 21.0 * _rand(index * 23 + i + 219)) * unit * age
			_glow(point + Vector2(x, -y), Vector2(37.0, 18.0) * unit,
				_tone(_METEOR_DUSK, 0.20 * (1.0 - age) * strength))


func _cross(point: Vector2, radius: float, color: Color) -> void:
	draw_line(point + Vector2.LEFT * radius, point + Vector2.RIGHT * radius, color, 1.1 * _scale, true)
	draw_line(point + Vector2.UP * radius, point + Vector2.DOWN * radius, color, 1.1 * _scale, true)


func _ring(point: Vector2, radius: float, squash: float, color: Color,
		width: float, offset: float = 0.0, span: float = 1.0) -> void:
	var arc := PackedVector2Array()
	for i in 31:
		var angle := offset + TAU * span * float(i) / 30.0
		arc.append(point + Vector2(cos(angle), sin(angle) * squash) * radius)
	draw_polyline(arc, color, maxf(0.70, width), true)


func _glow(point: Vector2, size: Vector2, color: Color) -> void:
	if _radial != null and color.a > 0.008:
		draw_texture_rect(_radial, Rect2(point - size * 0.5, size), false, color)


static func _rand(value: int) -> float:
	return float((value * 22691 + value * value * 839 + 4421) % 10007) / 10007.0


static func _tone(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))
