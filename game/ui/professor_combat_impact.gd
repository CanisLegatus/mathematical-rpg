class_name ProfessorCombatImpact
extends Control
## Short, local contacts anchored in arena coordinates, under the caption layer.

const MAX_CONTACTS := 8
const MAX_STRENGTH := 1.4
const IVORY := Color("#fff0d6")
const AMBER := Color("#ffc574")
const BRASS := Color("#d38351")
const TEAL := Color("#aff4df")
const BLUE := Color("#6ab6fc")
const DEEP_BLUE := Color("#527bf1")
const SILVER := Color("#c4d2ec")
const FAINT := Color("#92a1bb")
const BLOOD := Color("#dc243b")
const BLOOD_LIGHT := Color("#ff4c61")
const BLOOD_EDGE := Color("#491321")
const DUST := Color("#c2a789")
const SOUNDS := {
	&"launch": preload("res://assets/sfx/force-release.wav"),
	&"wall_hit": preload("res://assets/sfx/door-impact.wav"),
	&"body_land": preload("res://assets/sfx/impact-body.wav"),
	&"palm": preload("res://assets/sfx/impact-body.wav"),
	&"book": preload("res://assets/sfx/impact-body.wav"),
	&"blade": preload("res://assets/sfx/impact-cut.wav"),
	&"block": preload("res://assets/sfx/impact-shield.wav"),
	&"steel_bash": preload("res://assets/sfx/impact-shield.wav"),
	&"force": preload("res://assets/sfx/professor-force.wav"),
	&"absorb": preload("res://assets/sfx/professor-absorb.wav"),
	&"reflect": preload("res://assets/sfx/professor-reflect.wav"),
	&"darkness": preload("res://assets/sfx/professor-force.wav"),
	&"mud": preload("res://assets/sfx/professor-book.wav"),
}

const SWISHES: Array[AudioStream] = [
	preload("res://assets/sfx/blade-swing-1.wav"),
	preload("res://assets/sfx/blade-swing-2.wav"),
	preload("res://assets/sfx/blade-swing-3.wav"),
]
const PHYSICAL_FOLEY := [&"palm", &"book", &"blade", &"block", &"steel_bash"]

class Mote:
	var motion: Vector2
	var drift: float
	var spin: float
	var radius: float
	var birth: float
	var tint: Color
	var shard: bool

class Contact:
	var point: Vector2
	var forward: Vector2
	var kind: StringName
	var strength: float
	var lifespan: float
	var age := 0.0
	var motes: Array[Mote] = []

var _contacts: Array[Contact] = []
var _sound: AudioStreamPlayer
var _swish_sound: AudioStreamPlayer
var _swish_index := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(not _contacts.is_empty())
	_rng.randomize()
	_sound = AudioStreamPlayer.new()
	_sound.max_polyphony = 2
	add_child(_sound)
	_swish_sound = AudioStreamPlayer.new()
	_swish_sound.volume_db = 0.5
	add_child(_swish_sound)


func play_swing() -> void:
	# Separate voice: contact does not cut off the swing's natural tail.
	if _swish_sound != null:
		_swish_sound.stream = SWISHES[_swish_index]
		_swish_index = (_swish_index + 1) % SWISHES.size()
		_swish_sound.play()


func strike(point: Vector2, incoming: Vector2, kind: StringName, strength: float = 1.0) -> void:
	var contact := Contact.new()
	contact.point = point
	contact.forward = incoming.normalized() if incoming.length_squared() > 0.001 else Vector2.RIGHT
	contact.kind = kind
	contact.strength = clampf(strength, 0.18, MAX_STRENGTH)
	contact.lifespan = _lifetime(kind)
	_spawn_motes(contact)
	if _contacts.size() >= MAX_CONTACTS:
		_contacts.pop_front()
	_contacts.append(contact)
	if _sound != null and SOUNDS.has(kind):
		_sound.stream = SOUNDS[kind]
		_sound.volume_db = linear_to_db(clampf(contact.strength, 0.4, 1.0)) - (8.0 if kind in [&"wall_hit", &"body_land"] else 3.0)
		_sound.pitch_scale = (1.09 if contact.forward.x > 0 else 0.92) if kind == &"launch" else _rng.randf_range(0.97, 1.04)
		if kind in PHYSICAL_FOLEY:
			# Preserve the auditioned mix on ordinary hits; open up only the
			# strong impacts, leaving headroom for parries and room reflections.
			_sound.volume_db = lerpf(-0.2, 1.9, inverse_lerp(0.55, 1.35, clampf(contact.strength, 0.55, 1.35)))
			_sound.pitch_scale = 1.0
		if kind == &"body_land":
			_sound.pitch_scale = lerpf(0.86, 0.72, inverse_lerp(0.80, 1.35, clampf(contact.strength, 0.80, 1.35)))
		_sound.play()
	set_process(true)
	queue_redraw()


func clear() -> void:
	_contacts.clear()
	if _sound != null:
		_sound.stop()
	if _swish_sound != null:
		_swish_sound.stop()
		_swish_index = 0
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	for i in range(_contacts.size() - 1, -1, -1):
		_contacts[i].age += delta
		if _contacts[i].age >= _contacts[i].lifespan:
			_contacts.remove_at(i)
	if _contacts.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for contact in _contacts:
		if contact.kind == &"darkness":
			var power := pow(maxf(0.0, 1.0 - contact.age / contact.lifespan), 1.58)
			var point := contact.point + Vector2.DOWN * 8.0
			var ceiling := Vector2(point.x, maxf(-3.0, point.y - 118.0 * _unit()))
			draw_line(ceiling, point, Color(0.17, 0.067, 0.23, power * 0.77), 29.0 * _unit(), true)
			draw_line(ceiling, point, Color(0.62, 0.32, 0.89, power * 0.74), 8.0 * _unit(), true)
			draw_line(ceiling, point, Color(0.94, 0.76, 1.0, power * 0.82), 2.2 * _unit(), true)
			draw_arc(point, (8.0 + 29.0 * (1.0 - power)) * _unit(), 0, TAU, 30, Color(0.71, 0.49, 0.94, power * 0.72), 2.0 * _unit(), true)
		else:
			_draw_contact(contact)
		_draw_motes(contact)


func _lifetime(kind: StringName) -> float:
	match kind:
		&"palm", &"book", &"blade", &"block", &"steel_bash": return 0.38
		&"captain_arc": return 0.27
		&"bone": return 0.49
		&"dodge", &"miss": return 0.26
		&"force", &"counter": return 0.54
		&"darkness": return 0.65
		&"mud": return 0.52
		&"launch": return 0.23
		&"absorb": return 0.38
		&"reflect": return 0.35
		&"blood": return 0.56
		&"dust", &"body_land": return 0.42
		&"wall_hit": return 0.43
		&"cast", &"breath": return 0.42
		&"fizzle": return 0.33
	return 0.32


func _unit() -> float:
	return clampf(minf(size.x, size.y) / 400.0, 0.72, 1.42)


func _spawn_motes(c: Contact) -> void:
	var count := 0
	match c.kind:
		&"palm": count = 10
		&"book": count = 15
		&"blade": count = 12
		&"block": count = 12
		&"steel_bash": count = 16
		&"captain_arc": count = 8
		&"bone": count = 8
		&"force": count = 24
		&"launch": count = 11
		&"absorb": count = 16
		&"reflect": count = 13
		&"blood": count = 6 if c.strength > 1.1 else 4
		&"dust", &"body_land": count = 8
		&"wall_hit": count = 14
		&"darkness": count = 26
		&"mud": count = 20
		&"counter": count = 17
		&"cast": count = 11
		&"breath": count = 6
		&"dodge", &"miss", &"fizzle": count = 5
		_: count = 8
	var scale_now := _unit() * c.strength
	for i in range(count):
		var m := Mote.new()
		var angle := _rng.randf_range(-1.04, 1.04)
		var heading := c.forward
		var fast := _rng.randf_range(42.0, 215.0)
		m.tint = AMBER if i % 3 != 0 else IVORY
		m.shard = i % 3 == 0
		match c.kind:
			&"book":
				m.tint = BRASS if i % 3 == 0 else AMBER
			&"block":
				heading = -c.forward
				angle *= 1.5
				m.tint = AMBER if i % 2 == 0 else IVORY
			&"launch":
				angle *= 0.56
				fast = _rng.randf_range(145.0, 320.0)
				m.tint = [BLUE, IVORY, TEAL][i % 3]
				m.shard = true
			&"force", &"counter":
				angle = _rng.randf_range(-PI, PI)
				m.tint = [BLUE, IVORY, TEAL][i % 3] if c.kind == &"counter" else [DEEP_BLUE, BLUE, IVORY][i % 3]
				m.shard = i % 2 == 0
				fast *= 1.52 if c.kind == &"force" else 1.13
			&"absorb":
				angle = _rng.randf_range(-PI, PI)
				m.tint = [BLUE, IVORY, TEAL][i % 3]
				m.shard = i % 2 == 0
				fast = _rng.randf_range(22.0, 62.0) # Initial distance, not speed.
			&"reflect":
				angle *= 0.54
				m.tint = [BLUE, IVORY, TEAL][i % 3]
				m.shard = true
				fast *= 1.6
			&"blood":
				heading = c.forward.rotated(-signf(c.forward.x) * 0.12)
				# Most momentum follows the hit, with a fan narrow enough to read as one burst.
				angle = lerpf(-0.48, 0.48, float(i) / float(count - 1)) + angle * 0.08
				m.tint = BLOOD_LIGHT if i == 0 or i == 3 else BLOOD
				m.shard = false
				fast = _rng.randf_range(235.0, 370.0)
			&"darkness":
				heading = Vector2.DOWN
				angle *= 0.75
				m.tint = [Color("#512473"), Color("#9c6ccc"), Color("#d6b3f2")][i % 3]
				fast = _rng.randf_range(70.0, 248.0)
			&"mud":
				angle = _rng.randf_range(-PI, PI)
				m.tint = [Color("#835639"), Color("#c38b54"), Color("#69452e")][i % 3]
				fast = _rng.randf_range(42.0, 169.0)
				m.shard = false
			&"bone":
				m.tint = IVORY if i % 3 == 0 else Color("#bcaa91")
				m.shard = true
				fast = _rng.randf_range(105.0, 220.0)
			&"steel_bash":
				m.tint = SILVER if i % 3 == 0 else AMBER
				fast *= 1.25
			&"wall_hit":
				fast = _rng.randf_range(70.0, 270.0)
				m.tint = DUST if i % 2 == 0 else Color("#8e7765")
				m.shard = true
			&"dust", &"body_land":
				heading = -c.forward
				angle = _rng.randf_range(-0.2, 0.2)
				fast = _rng.randf_range(28.0, 99.0)
				m.tint = DUST if i % 3 != 0 else BRASS
				m.shard = false
			&"cast":
				angle = _rng.randf_range(-PI, PI)
				m.tint = BLUE if i % 2 == 0 else SILVER
				fast *= 0.43
			&"breath":
				heading = Vector2.UP
				angle *= 0.7
				m.tint = TEAL if i % 2 == 0 else SILVER
				fast *= 0.37
				m.shard = false
			&"dodge", &"miss", &"fizzle":
				m.tint = SILVER if i % 2 == 0 else FAINT
				fast *= 0.52
				m.shard = false
		m.motion = heading.rotated(angle) * fast * scale_now
		m.drift = _rng.randf_range(62.0, 178.0) * scale_now
		m.spin = _rng.randf_range(-12.0, 12.0)
		m.radius = _rng.randf_range(0.65, 2.45) * scale_now
		m.birth = _rng.randf_range(0.0, 0.055)
		match c.kind:
			&"blood":
				# Keep a readable minimum at phone scale, without spawning extra drops.
				m.radius = lerpf(3.55, 2.40, float(i % 4) / 3.0) * clampf(scale_now, 0.90, 1.30)
				m.drift = _rng.randf_range(12.0, 32.0) * scale_now
				m.birth *= 0.20
			&"dust", &"body_land":
				m.radius = _rng.randf_range(1.9, 4.5) * scale_now
				m.drift = -_rng.randf_range(22.0, 55.0) * scale_now
			&"absorb":
				m.birth *= 0.65
			&"launch":
				m.birth *= 0.30
				m.drift *= 0.25
		c.motes.append(m)


func _draw_contact(c: Contact) -> void:
	var p := c.point
	var f := c.forward
	var speed := pow(clampf(c.age / c.lifespan, 0.0, 1.0), 0.57)
	var alpha := pow(1.0 - clampf(c.age / c.lifespan, 0.0, 1.0), 2.5)
	var u := _unit() * c.strength
	var kick := pow(maxf(0.0, 1.0 - c.age / 0.14), 2.1)
	match c.kind:
		&"palm":
			_bloom(p, (8.0 + speed * 13.0) * u, BRASS, alpha * 0.62)
			_ellipse(p, f, (4.0 + speed * 29.0) * u, 0.48, IVORY, alpha * 0.72, 1.8 * u)
		&"book":
			_bloom(p, (10.0 + speed * 14.0) * u, BRASS, alpha * 0.80)
			_ribbon(p + f * 3.0 * u, f, u * (1.0 + speed * 0.26), alpha, AMBER, false)
			_ellipse(p, f, (6.0 + speed * 28.0) * u, 0.82, BRASS, alpha * 0.62, 1.2 * u)
		&"steel_bash":
			_bloom(p, (12.0 + speed * 14.0) * u, SILVER, alpha * 0.73)
			_ellipse(p, f, (6.0 + speed * 35.0) * u, 0.56, AMBER, alpha * 0.8, 2.0 * u)
		&"blade":
			_bloom(p, (10.0 + speed * 10.0) * u, IVORY, alpha * 0.52)
			_ribbon(p, f, u * (1.0 + speed * 0.30), alpha, IVORY, true)
		&"captain_arc":
			# Thin, low arc follows the fists rather than covering the sprite.
			_ellipse(p + f * (12.0 + 24.0 * speed) * u, f, (25.0 + 20.0 * speed) * u, 0.30, BRASS, alpha * 0.75, 4.0 * u)
			_ribbon(p + f * 18.0 * u, f, u * 1.35, alpha * 0.84, IVORY, true)
		&"wall_hit":
			_bloom(p, (12.0 + speed * 22.0) * u, DUST, alpha * 0.62)
			_burst_rays(p + f * 3.0 * u, f, 5, (8.0 + speed * 25.0) * u, alpha * 0.61, DUST)
		&"block":
			_bloom(p, (10.0 + speed * 10.0) * u, AMBER, alpha * 0.60)
			_guard(p, -f, u * (1.0 + speed * 0.20), alpha)
		&"launch":
			var burst := maxf(0.0, 1.0 - c.age / 0.1)
			_bloom(p + f * 4.0 * u, (9.0 + 14.0 * speed) * u, TEAL, alpha * 0.75)
			_ellipse(p, f, (6.0 + 29.0 * speed) * u, 0.39, BLUE, alpha * 0.95, 1.65 * u)
			var side := f.orthogonal()
			var points := PackedVector2Array([p - f * 3.0 * u, p + side * 4.0 * u,
				p + f * (23.0 + 8.0 * speed) * u, p - side * 4.0 * u])
			draw_colored_polygon(points, Color(IVORY, burst * burst * 0.82))
			_burst_rays(p + f * 4.0 * u, f, 5, (8.0 + 26.0 * speed) * u, alpha * 0.62, TEAL)
		&"force":
			_bloom(p, (23.0 + speed * 29.0) * u, BLUE, alpha * 0.90)
			_ellipse(p + f * speed * 10.0 * u, f, (8.0 + speed * 61.0) * u, 0.64, BLUE, alpha * 0.66, 3.0 * u)
			_ellipse(p, f, (11.0 + speed * 44.0) * u, 0.84, IVORY, alpha * 0.69, 1.3 * u)
			_burst_rays(p, f, 8, (11.0 + speed * 48.0) * u, alpha * 0.54, BLUE)
			# A brief hot core marks the exact impact, not the entire viewport.
			draw_circle(p, (5.0 + 13.0 * kick) * u, Color(IVORY, kick * 0.94), true, -1.0, true)
		&"absorb":
			var closing := 1.0 - smoothstep(0.02, 0.79, c.age / c.lifespan)
			_bloom(p, (3.0 + 25.0 * closing) * u, TEAL, alpha * 0.85)
			_ellipse(p, f, (1.3 + 30.0 * closing) * u, 0.78, TEAL, 0.78 * closing, 1.6 * u)
			_rotating_seal(p, (1.4 + 19.0 * closing) * u, -c.age * 6.0, TEAL, 0.94 * closing, 5)
		&"reflect":
			var snap := clampf(c.age / 0.15, 0.0, 1.0)
			_bloom(p, (10.0 + speed * 13.0) * u, TEAL, alpha * 0.76)
			_ellipse(p, f, (12.0 + 24.0 * speed) * u, 0.25 + 0.6 * snap, IVORY, alpha * 0.85, 2.4 * u)
			for i in range(-2, 3):
				var side := f.orthogonal() * float(i) * 5.0 * u
				var lead := p + side + f * (13.0 + speed * 54.0 - 4.0 * absi(i)) * u
				draw_line(p + side * 0.7, lead, Color(TEAL if i != 0 else IVORY, alpha * (0.50 if i != 0 else 0.94)), 2.0 * u, true)
		&"counter":
			_bloom(p, (16.0 + speed * 21.0) * u, TEAL, alpha * 0.65)
			_rotating_seal(p, (7.0 + speed * 33.0) * u, c.age * 3.4, TEAL, alpha * 0.80, 5)
			_ellipse(p, f, (13.0 + speed * 46.0) * u, 1.0, TEAL, alpha * 0.47, 1.3 * u)
		&"cast":
			_bloom(p, (8.0 + speed * 18.0) * u, BLUE, alpha * 0.52)
			_rotating_seal(p, (11.0 + speed * 22.0) * u, -c.age * 4.0, BLUE, alpha * 0.72, 4)
		&"breath":
			_ellipse(p + Vector2.UP * speed * 5.0 * u, Vector2.UP, (7.0 + speed * 28.0) * u, 0.57, TEAL, alpha * 0.64, 1.4 * u)
		&"dodge", &"miss":
			_slip(p, f, u, alpha, speed)
		&"fizzle":
			_rotating_seal(p, (14.0 - speed * 8.0) * u, c.age * 3.0, FAINT, alpha * 0.77, 3)
	if kick > 0.0 and c.kind in [&"book", &"blade", &"block", &"force", &"counter"]:
		draw_circle(p, (1.3 + 2.0 * kick) * u, Color(IVORY, kick * 0.81), true, -1.0, true)


func _draw_motes(c: Contact) -> void:
	for m in c.motes:
		var age := c.age - m.birth
		if age < 0.0:
			continue
		var t := clampf(age / (c.lifespan - m.birth), 0.0, 1.0)
		var alpha := (1.0 - t) * (1.0 - t) * 0.96
		var drag := (1.0 - exp(-5.3 * age)) / 5.3
		var tail := maxf(0.0, age - 0.041)
		var tail_drag := (1.0 - exp(-5.3 * tail)) / 5.3
		var p := c.point + m.motion * drag + Vector2.DOWN * (m.drift * age * age)
		if c.kind == &"absorb":
			var flux := pow(1.0 - smoothstep(0.0, 0.86, t), 1.35)
			var radial := m.motion.rotated(age * m.spin * 0.62)
			var outer := c.point + radial * minf(1.05, flux + 0.16)
			p = c.point + radial * flux
			var glow := alpha * smoothstep(0.0, 0.13, flux)
			draw_line(outer, p, Color(m.tint, glow * 0.63), maxf(1.0, m.radius * 0.9), true)
			draw_circle(p, m.radius * (0.25 + flux * 0.75), Color(m.tint, glow), true, -1.0, true)
			continue
		if c.kind == &"blood":
			var opacity := 1.0 - smoothstep(0.27, 1.0, t)
			var radius := m.radius * lerpf(1.0, 0.72, t)
			var blood_drag := (1.0 - exp(-3.8 * age)) / 3.8
			var blood_tail := (1.0 - exp(-3.8 * tail)) / 3.8
			p = c.point + m.motion * blood_drag + Vector2.DOWN * (m.drift * age * age)
			var previous := c.point + m.motion * blood_tail + Vector2.DOWN * (m.drift * tail * tail)
			draw_line(previous, p, Color(BLOOD_EDGE, opacity * 0.87), radius * 1.48, true)
			draw_line(previous, p, Color(m.tint, opacity * 0.78), radius * 0.84, true)
			draw_circle(p, radius + 0.8, Color(BLOOD_EDGE, opacity * 0.95), true, -1.0, true)
			draw_circle(p, radius, Color(m.tint, opacity), true, -1.0, true)
			continue
		if c.kind in [&"dust", &"body_land"]:
			var opa := sin(t * PI) * (1.0 - t) * 0.52
			draw_circle(p, m.radius * (0.65 + 1.7 * t), Color(m.tint, opa), true, -1.0, true)
			continue
		if m.shard:
			var direction := Vector2.from_angle(m.motion.angle() + m.spin * age)
			var wing := direction.orthogonal() * m.radius * 0.61
			draw_colored_polygon(PackedVector2Array([p + direction * m.radius * 1.7, p + wing, p - direction * m.radius, p - wing]), Color(m.tint, alpha))
		else:
			var previous := c.point + m.motion * tail_drag + Vector2.DOWN * (m.drift * tail * tail)
			draw_line(previous, p, Color(m.tint, alpha * 0.59), maxf(1.0, m.radius * 0.86), true)
			draw_circle(p, m.radius * (1.0 - t * 0.55), Color(m.tint, alpha), true, -1.0, true)


func _bloom(p: Vector2, radius: float, tint: Color, alpha: float) -> void:
	for i in range(6, 0, -1):
		var fraction := float(i) / 6.0
		draw_circle(p, radius * fraction, Color(tint, alpha * (0.017 + 0.07 * (1.0 - fraction))), true, -1.0, true)


func _ellipse(p: Vector2, axis: Vector2, r: float, ratio: float, tint: Color, alpha: float, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(33):
		var angle := TAU * float(i) / 32.0
		pts.append(p + axis * cos(angle) * r * ratio + axis.orthogonal() * sin(angle) * r)
	draw_polyline(pts, Color(tint, alpha), maxf(1.0, width), true)


func _ribbon(p: Vector2, axis: Vector2, u: float, alpha: float, tint: Color, sharp: bool) -> void:
	var normal := axis.orthogonal()
	if sharp:
		normal = normal.rotated(-0.45)
	var pts := PackedVector2Array()
	for i in range(15):
		var step := float(i) / 14.0
		pts.append(p + axis * sin(step * PI) * 7.0 * u + normal * (step - 0.5) * (53.0 if sharp else 32.0) * u)
	draw_polyline(pts, Color(tint, alpha * 0.21), 6.0 * u, true)
	draw_polyline(pts, Color(tint, alpha * 0.90), maxf(1.0, (1.35 if sharp else 2.4) * u), true)


func _guard(p: Vector2, axis: Vector2, u: float, alpha: float) -> void:
	for i in range(2):
		var arc := PackedVector2Array()
		for j in range(19):
			var angle := lerpf(-1.08, 1.08, float(j) / 18.0)
			arc.append(p + axis.rotated(angle) * ((14.0 + 5.0 * float(i)) * u))
		draw_polyline(arc, Color(AMBER if i == 0 else IVORY, alpha * (0.84 if i == 0 else 0.48)), (3.0 if i == 0 else 1.3) * u, true)


func _slip(p: Vector2, axis: Vector2, u: float, alpha: float, speed: float) -> void:
	for i in range(3):
		var start := p + axis.orthogonal() * (float(i) - 1.0) * 7.0 * u
		draw_line(start - axis * (21.0 - speed * 11.0) * u, start + axis * (4.0 + speed * 17.0 - absf(float(i) - 1.0) * 9.0) * u, Color(SILVER, alpha * (0.58 - absf(float(i) - 1.0) * 0.20)), maxf(1.0, 1.8 * u), true)


func _burst_rays(p: Vector2, axis: Vector2, count: int, reach: float, alpha: float, tint: Color) -> void:
	for i in range(count):
		var heading := axis.rotated(TAU * float(i) / float(count))
		draw_line(p + heading * reach * 0.42, p + heading * reach * (1.0 if i % 2 == 0 else 0.76), Color(tint, alpha), 1.4, true)


func _rotating_seal(p: Vector2, radius: float, angle: float, tint: Color, alpha: float, corners: int) -> void:
	var pts := PackedVector2Array()
	for i in range(corners + 1):
		pts.append(p + Vector2.from_angle(angle + TAU * float(i) / float(corners)) * radius)
	draw_polyline(pts, Color(tint, alpha), 1.6, true)
	for i in range(corners):
		var ray := Vector2.from_angle(angle + TAU * (float(i) + 0.5) / float(corners))
		draw_line(p + ray * radius * 0.91, p + ray * radius * 1.16, Color(tint, alpha * 0.71), 1.15, true)
