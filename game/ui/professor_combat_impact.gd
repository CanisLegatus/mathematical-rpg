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
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(not _contacts.is_empty())
	_rng.randomize()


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
	set_process(true)
	queue_redraw()


func clear() -> void:
	_contacts.clear()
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
		_draw_contact(contact)
		_draw_motes(contact)


func _lifetime(kind: StringName) -> float:
	match kind:
		&"book", &"blade", &"block": return 0.38
		&"dodge", &"miss": return 0.26
		&"force", &"counter": return 0.54
		&"cast", &"breath": return 0.42
		&"fizzle": return 0.33
	return 0.32


func _unit() -> float:
	return clampf(minf(size.x, size.y) / 400.0, 0.72, 1.42)


func _spawn_motes(c: Contact) -> void:
	var count := 0
	match c.kind:
		&"book": count = 15
		&"blade": count = 12
		&"block": count = 12
		&"force": count = 20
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
			&"force", &"counter":
				angle = _rng.randf_range(-PI, PI)
				m.tint = [BLUE, IVORY, TEAL][i % 3] if c.kind == &"counter" else [DEEP_BLUE, BLUE, IVORY][i % 3]
				m.shard = i % 2 == 0
				fast *= 1.52 if c.kind == &"force" else 1.13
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
		c.motes.append(m)


func _draw_contact(c: Contact) -> void:
	var p := c.point
	var f := c.forward
	var speed := pow(clampf(c.age / c.lifespan, 0.0, 1.0), 0.57)
	var alpha := pow(1.0 - clampf(c.age / c.lifespan, 0.0, 1.0), 2.5)
	var u := _unit() * c.strength
	var kick := pow(maxf(0.0, 1.0 - c.age / 0.14), 2.1)
	match c.kind:
		&"book":
			_bloom(p, (10.0 + speed * 14.0) * u, BRASS, alpha * 0.80)
			_ribbon(p + f * 3.0 * u, f, u * (1.0 + speed * 0.26), alpha, AMBER, false)
			_ellipse(p, f, (6.0 + speed * 28.0) * u, 0.82, BRASS, alpha * 0.62, 1.2 * u)
		&"blade":
			_bloom(p, (10.0 + speed * 10.0) * u, IVORY, alpha * 0.52)
			_ribbon(p, f, u * (1.0 + speed * 0.30), alpha, IVORY, true)
		&"block":
			_bloom(p, (10.0 + speed * 10.0) * u, AMBER, alpha * 0.60)
			_guard(p, -f, u * (1.0 + speed * 0.20), alpha)
		&"force":
			_bloom(p, (23.0 + speed * 29.0) * u, BLUE, alpha * 0.90)
			_ellipse(p + f * speed * 10.0 * u, f, (8.0 + speed * 61.0) * u, 0.64, BLUE, alpha * 0.66, 3.0 * u)
			_ellipse(p, f, (11.0 + speed * 44.0) * u, 0.84, IVORY, alpha * 0.69, 1.3 * u)
			_burst_rays(p, f, 8, (11.0 + speed * 48.0) * u, alpha * 0.54, BLUE)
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
