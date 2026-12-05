class_name ProfessorProjectile
extends Control
## Painted light and fragments for either fighter's spell, including redirects.
## The arena owns travel and hit timing; the effect never advances the duel.

const INK := Color("#264bab")
const COBALT := Color("#288eff")
const SKY := Color("#65d6ff")
const FROST := Color("#c7f7ff")
const WHITE := Color("#f4ffff")
const MINT := Color("#a3ffe6")
const GOLD := Color("#ffcf85")
const RALLY_JADE := Color("#5ce9c0")
const RALLY_VIOLET := Color("#bb9bff")
const REDIRECT_BEAT := 0.28

var _glow: GradientTexture2D
var _source := Vector2.ZERO
var _bolt := Vector2.ZERO
var _forward := Vector2.LEFT
var _strength := 1.0
var _clock := 0.0
var _burst_age := -1.0
var _burst_slow_left := 0.0
var _intercepted := false
var _active := false
var _charging := false
var _charge_amount := 0.0
var _rally_depth := 0
var _style := "force"
var _redirect_age := REDIRECT_BEAT
var _redirect_at := Vector2.ZERO
var _redirect_in := Vector2.ZERO
var _redirect_out := Vector2.RIGHT
var _redirect_tail := 0.0
var _redirect_tint := SKY


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.16, 0.39, 0.67, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.84),
		Color(1.0, 1.0, 1.0, 0.43),
		Color(1.0, 1.0, 1.0, 0.15),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow = GradientTexture2D.new()
	_glow.width = 128
	_glow.height = 128
	_glow.gradient = ramp
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	set_process(_active or _burst_age >= 0.0 or _redirect_age < REDIRECT_BEAT)


func gather(at: Vector2, amount: float) -> void:
	if not _charging:
		_clock = 0.0
		_rally_depth = 0
		_redirect_age = REDIRECT_BEAT
	_charging = true
	_active = true
	_burst_age = -1.0
	_bolt = at
	_charge_amount = clampf(amount, 0.0, 1.0)
	_strength = 0.86
	set_process(true)
	queue_redraw()


func appear(source: Vector2, position: Vector2, strength: float = 1.0) -> void:
	var path := position - source
	# Follow the leg vector, not subpixel corrections of the hovering projectile.
	# In particular, resizing and the small slow-motion drift must not flip its tail.
	var travel := path if path.length_squared() > 2.0 else position - (_bolt if _active and not _charging else source)
	_charging = false
	_source = source
	_bolt = position
	_strength = clampf(strength, 0.60, 1.35)
	if travel.length_squared() > 2.0:
		_forward = travel.normalized()
	if not _active:
		_clock = 0.0
	_burst_age = -1.0
	_active = true
	set_process(true)
	queue_redraw()


func set_rally_depth(hops: int) -> void:
	# Presentation only. This never imposes a bounce cap or touches the duel.
	_rally_depth = maxi(hops, 0)
	queue_redraw()


func redirect(at: Vector2, outgoing: Vector2, hops: int) -> void:
	# Keep the old leg as a wake at the contact even as the core changes direction.
	var next_direction := outgoing.normalized() if outgoing.length_squared() > 0.0001 else -_forward
	var had_flight := _active and not _charging
	_redirect_at = at
	_redirect_in = _forward if had_flight else -next_direction
	_redirect_out = next_direction
	_redirect_tail = minf(110.0, maxf(31.0, at.distance_to(_source) * 0.67)) if had_flight else 54.0
	_redirect_tint = _flight_tint()
	_redirect_age = 0.0
	_forward = next_direction
	_source = at
	_bolt = at
	_active = true
	_charging = false
	_burst_age = -1.0
	_burst_slow_left = 0.0
	set_rally_depth(hops)
	set_process(true)


func set_style(style: String) -> void:
	_style = style


func _flight_tint() -> Color:
	if _style == "mud":
		return Color("#ba874b").lerp(RALLY_JADE, minf(0.52, float(_rally_depth) * 0.12))
	if _style == "darkness":
		return Color("#ba89ec").lerp(RALLY_VIOLET, minf(0.55, float(_rally_depth) * 0.13))
	if _rally_depth == 0:
		return SKY
	return RALLY_JADE.lerp(RALLY_VIOLET, clampf(float(_rally_depth - 1) / 3.0, 0.0, 1.0))


func burst(at: Vector2, intercepted: bool, slow_beat: float = 0.0) -> void:
	_active = false
	_charging = false
	_bolt = at
	_intercepted = intercepted
	_burst_age = 0.0
	_burst_slow_left = maxf(0.0, slow_beat)
	set_process(true)
	queue_redraw()


func clear() -> void:
	_active = false
	_charging = false
	_burst_age = -1.0
	_forward = Vector2.LEFT
	_burst_slow_left = 0.0
	_rally_depth = 0
	_redirect_age = REDIRECT_BEAT
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_redirect_age = minf(_redirect_age + delta, REDIRECT_BEAT)
	if _active:
		_clock += delta
	elif _burst_age >= 0.0:
		# Only shard flight slows; the arena, inputs, and deadlines retain real time.
		var slow_delta := minf(delta, _burst_slow_left)
		_burst_slow_left -= slow_delta
		_burst_age += delta - slow_delta * 0.58
		if _burst_age >= _burst_length():
			clear()
	queue_redraw()


func _burst_length() -> float:
	return 0.51 if _intercepted else 0.67


func _draw() -> void:
	if not _active and _burst_age < 0.0 and _redirect_age >= REDIRECT_BEAT:
		return
	var unit := clampf(minf(size.x, size.y) / 370.0, 0.73, 1.43) * _strength
	if _redirect_age < REDIRECT_BEAT:
		_draw_redirect(unit)
	if _charging:
		_draw_charge(unit)
	elif _active:
		_draw_flight(unit)
	elif _burst_age >= 0.0:
		_draw_burst(unit)


func _draw_glow(at: Vector2, radii: Vector2, tint: Color, opacity: float) -> void:
	if _glow != null:
		draw_texture_rect(_glow, Rect2(at - radii, radii * 2.0), false, Color(tint, opacity))


func _draw_charge(u: float) -> void:
	var a := smoothstep(0.0, 0.22, _charge_amount)
	var span := lerpf(8.0, 27.0, _charge_amount) * u
	var pulse := 0.92 + 0.08 * sin(_clock * 8.0)
	_draw_glow(_bolt, Vector2.ONE * (span + 16.0 * u), COBALT, 0.78 * a)
	_draw_glow(_bolt, Vector2.ONE * (span * 0.53), FROST, 0.88 * a)
	var core := PackedVector2Array()
	for i in range(4):
		core.append(_bolt + Vector2.from_angle(PI * (float(i) * 0.5 + 0.25) + _clock * 0.9) * span * 0.35 * pulse)
	draw_colored_polygon(core, Color(WHITE, a))
	for i in range(3):
		var angle := _clock * (1.7 if i != 1 else -2.05) + float(i) * TAU / 3.0
		draw_arc(_bolt, span * (0.72 + 0.15 * i), angle, angle + 1.22, 18, Color(SKY if i != 1 else FROST, 0.8 * a), 1.6 * u, true)
	for i in range(9):
		var progress := fposmod(_clock * 0.82 + i * 0.117, 1.0)
		var heading := Vector2.from_angle(float(i) * 2.4 + _clock * 0.42)
		var point := _bolt + heading * lerpf(2.0 * span, 0.28 * span, progress)
		draw_line(point, point + heading * 4.0 * u, Color(FROST, sin(progress * PI) * a), maxf(1.0, 1.25 * u), true)


func _draw_redirect(u: float) -> void:
	var age := clampf(_redirect_age / REDIRECT_BEAT, 0.0, 1.0)
	var fade := (1.0 - age) * (1.0 - age)
	var flow := 1.0 - pow(1.0 - age, 2.3)
	var crossing := _redirect_out.orthogonal()
	var tint := _flight_tint()
	var pale := tint.lerp(WHITE, 0.66)
	var origin := _redirect_at
	# Old tail fades in place rather than flipping with the projectile.
	for i in range(10):
		var a := float(i) / 10.0
		var b := float(i + 1) / 10.0
		var intensity := fade * (1.0 - a) * (1.0 - a)
		var prev := origin - _redirect_in * (_redirect_tail * a * u)
		var next := origin - _redirect_in * (_redirect_tail * b * u)
		draw_line(prev, next, Color(_redirect_tint, intensity * 0.42), (2.0 + intensity * 3.2) * u, true)
		draw_line(prev, next, Color(FROST, intensity * 0.43), 1.2 * u, true)

	# A tilted four-sided focus stays at the contact; it is a mirror, not a detonation.
	var width := (6.0 + 10.0 * flow) * u
	var height := (18.0 + 21.0 * flow) * u
	var mirror := PackedVector2Array([
		origin - crossing * height + _redirect_out * width * 0.56,
		origin - _redirect_out * width,
		origin + crossing * height - _redirect_out * width * 0.56,
		origin + _redirect_out * width,
		origin - crossing * height + _redirect_out * width * 0.56,
	])
	_draw_glow(origin, Vector2(36.0, 37.0) * u, tint, fade * 0.57)
	draw_polyline(mirror, Color(tint, fade * 0.68), 4.0 * u, true)
	draw_polyline(mirror, Color(pale, fade * 0.92), 1.45 * u, true)
	draw_line(mirror[0], mirror[2], Color(pale, fade * 0.56), 1.0 * u, true)
	for x: float in [-1.0, 1.0]:
		var hook := origin + crossing * x * height * 0.58
		var axis := _redirect_out * (11.0 + 10.0 * flow) * u
		draw_line(hook - axis * 0.36, hook, Color(pale, fade * 0.7), 1.3 * u, true)
		draw_line(hook, hook + axis * 0.62 - crossing * x * 7.0 * u,
			Color(tint, fade * 0.76), 1.75 * u, true)

	for i in range(12):
		var lane := float(i % 6) / 5.0
		var direction := _redirect_out.rotated(lerpf(0.13, 1.11, lane) * (-1.0 if i < 6 else 1.0))
		var span := (12.0 + float((i * 11) % 18)) * u
		var spark := origin + direction * span * (0.25 + 1.66 * flow)
		var tail := direction * (4.0 + float(i % 4) + 2.0 * (1.0 - age)) * u
		draw_line(spark - tail, spark, Color(tint, fade * 0.83), 1.3 * u, true)
		draw_circle(spark, 1.05 * u, Color(pale, fade), true, -1.0, true)


func _draw_flight(u: float) -> void:
	var side := _forward.orthogonal()
	var tint := _flight_tint()
	if _style == "mud":
		_draw_mud(u, tint)
		return
	var pulse_tint := COBALT.lerp(tint, 0.42) if _rally_depth > 0 else COBALT
	var bright := FROST.lerp(tint, 0.32) if _rally_depth > 0 else FROST
	if _style != "force":
		pulse_tint = tint.darkened(0.45)
		bright = tint.lightened(0.32)
	var beat := 0.94 + 0.06 * sin(_clock * 8.0)
	var tail := minf(111.0 * u, _bolt.distance_to(_source) + 10.0 * u)
	_draw_glow(_bolt - _forward * 7.0 * u, Vector2(55, 53) * u, pulse_tint, 0.73)
	_draw_glow(_bolt - _forward * minf(tail * 0.45, 28.0 * u), Vector2(39, 36) * u, INK, 0.43)
	for segment in range(13, 0, -1):
		var a := float(segment) / 13.0
		var b := float(segment - 1) / 13.0
		var fading := pow(1.0 - a, 0.58)
		var prev := _bolt - _forward * (a * tail)
		var end := _bolt - _forward * (b * tail)
		draw_line(prev, end, Color(pulse_tint, 0.33 * fading), (4.0 + 5.2 * fading) * u, true)
		draw_line(prev, end, Color(bright, 0.50 * fading), (0.65 + 1.55 * fading) * u, true)
	for strand in range(3):
		var offset := float(strand) * TAU / 3.0
		for i in range(17):
			var a := float(i) / 17.0
			var b := float(i + 1) / 17.0
			var radius := sin(a * PI) * (8.0 + 2.0 * float(strand))
			var next_radius := sin(b * PI) * (8.0 + 2.0 * float(strand))
			var wave := sin(_clock * 6.0 + a * 11.0 + offset)
			var next_wave := sin(_clock * 6.0 + b * 11.0 + offset)
			var start := _bolt - _forward * tail * a + side * (wave * radius * u)
			var end := _bolt - _forward * tail * b + side * (next_wave * next_radius * u)
			draw_line(start, end, Color(tint if strand < 2 else WHITE, (1.0 - a) * (0.58 if strand < 2 else 0.42)), (1.6 - 0.65 * a) * u, true)
	for i in range(11):
		var progress := fposmod(_clock * (0.47 + float(i % 4) * 0.06) + float(i) * 0.103, 1.0)
		var lateral := cos(float(i) * 3.5 + _clock * 4.0) * (4.0 + 13.0 * progress) * u
		var spark := _bolt - _forward * (tail * progress) + side * lateral
		var alpha := (1.0 - progress) * sin(progress * PI) * 0.94
		draw_line(spark, spark - _forward * ((2.0 + float(i % 4)) * u), Color(bright, alpha), 1.3 * u, true)

	# Solid luminous core, clearest silhouette even against bright braziers.
	var core := u * beat
	var nose := _bolt + _forward * (20.0 * core)
	var back := _bolt - _forward * (24.0 * core)
	var up := _bolt - _forward * (2.0 * core) + side * (12.5 * core)
	var down := _bolt - _forward * (2.0 * core) - side * (12.5 * core)
	draw_colored_polygon(PackedVector2Array([nose, up, back, down]), Color(pulse_tint, 0.81))
	var tip := _bolt + _forward * (16.2 * core)
	var start_core := _bolt - _forward * (17.0 * core)
	var high := _bolt + side * (8.0 * core)
	var low := _bolt - side * (8.0 * core)
	draw_colored_polygon(PackedVector2Array([tip, high, start_core, low]), tint)
	draw_colored_polygon(PackedVector2Array([tip, high, start_core, _bolt]), bright)
	draw_colored_polygon(PackedVector2Array([tip, low, _bolt]), Color("#7dbdf6"))
	_draw_glow(_bolt + _forward * (3.0 * u), Vector2(23, 23) * u, tint, 0.83)
	draw_colored_polygon(PackedVector2Array([tip, _bolt + side * (4.6 * core), start_core, _bolt - side * (4.6 * core)]), WHITE)

	# Thin rotating meridians and slots make this look like a spell, not a meteor.
	for ring in range(3 if _rally_depth >= 2 else 2):
		var phase := _clock * (2.75 if ring == 0 else -2.05) + float(ring) * PI * 0.58
		var radius := (21.0 + 6.0 * ring) * core
		var shell := PackedVector2Array()
		for i in range(19):
			var angle := phase + float(i) * 0.107
			shell.append(_bolt + _forward * cos(angle) * radius + side * sin(angle) * radius * 0.73)
		draw_polyline(shell, Color(bright if ring == 0 else tint, 0.71 if ring < 2 else 0.44), (1.65 if ring == 0 else 1.25) * u, true)
		for edge: Vector2 in [shell[0], shell[-1]]:
			draw_circle(edge, 1.8 * u, Color(bright, 0.91), true, -1.0, true)


func _draw_mud(u: float, tint: Color) -> void:
	var shape := PackedVector2Array()
	for i in range(9):
		var angle := TAU * float(i) / 9.0 + _clock * 8.0
		var radius := (9.5 + float(posmod(i * 5, 6))) * u * _strength
		shape.append(_bolt + Vector2.from_angle(angle) * radius)
	draw_colored_polygon(shape, Color("#794d35"))
	var edge := shape.duplicate()
	edge.append(shape[0])
	draw_polyline(edge, tint, 1.8 * u, true)
	for i in range(5):
		var f := fposmod(_clock * 7.0 + float(i) * 0.29, 1.0)
		var point := _bolt - _forward * (9.0 + f * 26.0) * u + _forward.orthogonal() * sin(float(i) * 4.2 + f) * 8.0 * u
		draw_circle(point, (1.0 - f) * 4.0 * u, Color(tint, 0.84 * (1.0 - f)), true, -1.0, true)


func _draw_burst(u: float) -> void:
	var t := clampf(_burst_age / _burst_length(), 0.0, 1.0)
	var fade := pow(1.0 - t, 1.4)
	var rush := 1.0 - pow(1.0 - t, 2.3)
	var radius := (9.0 + (65.0 if _intercepted else 97.0) * rush) * u
	var cold := MINT if _intercepted else (COBALT if _style == "force" else _flight_tint().darkened(0.27))
	var highlight := FROST if _intercepted else (GOLD if _style == "force" else _flight_tint().lightened(0.24))
	var center_intensity := clampf(1.0 - t * 2.8, 0.0, 1.0)
	var light_span := (42.0 + radius * 0.37) * u
	_draw_glow(_bolt, Vector2(light_span, light_span), cold, fade * 0.85)
	_draw_glow(_bolt, Vector2(29, 27) * u * (1.0 + rush), highlight, center_intensity * 0.78)
	if center_intensity > 0.0:
		draw_circle(_bolt, (14.0 - 8.0 * rush) * u, Color(WHITE, center_intensity * 0.90), true, -1.0, true)
	if not _intercepted:
		draw_arc(_bolt, radius * 0.77, -PI, PI, 38, Color(GOLD, fade * 0.66), u * 2.2, true)
	for i in range(5):
		var start := float(i) * TAU / 5.0 + t * (0.33 if _intercepted else -0.46)
		draw_arc(_bolt, radius, start, start + (0.78 if _intercepted else 0.99), 13, Color(cold, fade), (1.25 + 2.7 * fade) * u, true)
		draw_arc(_bolt, radius * 0.90, start + 0.05, start + 0.36, 7, Color(highlight, fade * 0.56), 1.25 * u, true)
	for i in range(18 if _intercepted else 22):
		var angle := float(i) * 2.39996323
		var ray := Vector2.from_angle(angle)
		var length := radius * (0.32 + float((i * 7) % 13) / 17.0)
		var throw := 0.0 if _intercepted else rush * 24.0 * u
		var at := _bolt + ray * length + _forward * throw
		var spark := (2.5 + float((i * 3) % 7)) * u * (0.60 + fade * 0.40)
		if i % 3 == 0:
			var spin := ray.rotated(t * (6.0 if i % 2 == 0 else -4.5))
			var across := spin.orthogonal()
			draw_colored_polygon(PackedVector2Array([at + spin * spark, at + across * spark * 0.3, at - spin * spark * 0.7, at - across * spark * 0.24]), Color(highlight, fade))
		else:
			draw_line(at, at - ray * spark, Color(cold, fade * 0.92), 2.0 * u, true)
			draw_circle(at, 1.05 * u, Color(highlight, fade), true, -1.0, true)
