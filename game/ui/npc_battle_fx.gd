class_name NpcBattleFx
extends Node2D
## Presentation-only pulses for resolved field exchanges. Live markers and
## hits both obey the dungeon's current sight; memory never displays a fight.

const WINDUP := 0.045
const CONTACT := 0.097
const FREEZE := 0.043
const DURATION := 0.275
const MAX_TICK_HITS := 4
const GOLD := Color("#dab278")
const EDGE := Color("#18131d")
const BLUE := Color("#4eafff")
const CONTACT_SFX: AudioStream = preload("res://assets/sfx/impact-body.wav")
const FORCE_IMPACT: AudioStream = preload("res://assets/sfx/professor-force.wav")

var markers: Array[Vector2] = []
var shake := Vector2.ZERO
var exchange_count := 0
var _pending: Array[Dictionary] = []
var _current := {}
var _age := 0.0
var _clock := 0.0
var _source := Sprite2D.new()
var _target := Sprite2D.new()
var _original_modulates: Dictionary[Sprite2D, Color] = {}
var _sparks: Array[Vector2] = []
var _sight: Callable
var _sound := AudioStreamPlayer.new()
var _contact_played := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_target)
	add_child(_source)
	_sound.volume_db = -15.0
	_sound.max_polyphony = 2
	add_child(_sound)
	_target.hide()
	_source.hide()


func set_markers(positions: Array[Vector2]) -> void:
	markers.assign(positions)
	queue_redraw()


func play_exchange(frames: Array[Dictionary], can_see: Callable) -> void:
	_sight = can_see
	# Short turns must never accumulate a backlog of old flashes or shakes.
	_pending.clear()
	for frame in frames:
		if _pending.size() >= MAX_TICK_HITS:
			break
		if _visible_event(frame):
			_pending.append(frame)
	if not _current.is_empty() and not _visible_event(_current):
		_stop_hit()
	if _current.is_empty():
		_start_next()


func contact_point() -> Vector2:
	if _current.is_empty():
		return Vector2.INF
	var origin: Vector2 = _current["from"]
	return origin.lerp(_current["to"], 0.67)


func clear() -> void:
	_pending.clear()
	markers.clear()
	_stop_hit()
	queue_redraw()


func _visible_event(event: Dictionary) -> bool:
	return _sight.is_valid() and _sight.call(event["source_cell"]) and _sight.call(event["target_cell"])


func _start_next() -> void:
	while not _pending.is_empty():
		var candidate: Dictionary = _pending.pop_front()
		if not _visible_event(candidate):
			continue
		var src: Sprite2D = candidate.get("source_sprite")
		var dst: Sprite2D = candidate.get("target_sprite")
		if not is_instance_valid(src) or not is_instance_valid(dst):
			continue
		_current = candidate
		_age = 0.0
		_contact_played = false
		exchange_count += 1
		_copy_pose(src, _source, candidate["from"])
		_copy_pose(dst, _target, candidate["to"])
		var random := RandomNumberGenerator.new()
		random.seed = hash([candidate["source_cell"], candidate["target_cell"], candidate.get("step", 0)])
		_sparks.clear()
		for i in range(10):
			_sparks.append(Vector2.from_angle(random.randf_range(-1.78, 1.78)) * random.randf_range(24.0, 62.0))
		return


func _copy_pose(original: Sprite2D, proxy: Sprite2D, point: Vector2) -> void:
	if not _original_modulates.has(original):
		_original_modulates[original] = original.self_modulate
	original.self_modulate.a = 0.0
	proxy.texture = original.texture
	proxy.scale = original.scale
	proxy.offset = original.offset
	proxy.flip_h = original.flip_h
	proxy.self_modulate = _original_modulates[original]
	proxy.position = point
	proxy.rotation = 0.0
	proxy.show()


func _stop_hit() -> void:
	for sprite: Sprite2D in _original_modulates:
		if is_instance_valid(sprite):
			sprite.self_modulate = _original_modulates[sprite]
	_original_modulates.clear()
	_current.clear()
	_source.hide()
	_target.hide()
	shake = Vector2.ZERO
	queue_redraw()


func _process(delta: float) -> void:
	_clock = fposmod(_clock + delta, TAU * 10.0)
	if not _current.is_empty():
		_age += delta
		if _age >= DURATION or not _visible_event(_current):
			_stop_hit()
			_start_next()
		else:
			_pose()
	if not markers.is_empty() or not _current.is_empty() or not _original_modulates.is_empty():
		queue_redraw()


func _pose() -> void:
	if not _contact_played and _age >= CONTACT:
		_contact_played = true
		if is_visible_in_tree() and DisplayServer.get_name() != "headless" and int(_current.get("damage", 0)) > 0:
			_sound.stream = FORCE_IMPACT if bool(_current.get("magic", false)) else CONTACT_SFX
			_sound.pitch_scale = 1.0 if bool(_current.get("magic", false)) else 0.94 + fmod(float(exchange_count) * 0.031, 0.10)
			_sound.play()
	var p: Vector2 = _current["from"]
	var q: Vector2 = _current["to"]
	var axis := p.direction_to(q)
	var side := axis.orthogonal()
	var sign_x := signf(axis.x) if absf(axis.x) > 0.25 else 1.0
	var reach := minf(13.0, p.distance_to(q) * 0.49)
	if bool(_current.get("magic", false)):
		reach *= 0.65
	var advance := 0.0
	var recoil := 0.0
	var impact := 0.0
	if _age < WINDUP:
		advance = -4.4 * smoothstep(0.0, WINDUP, _age)
	elif _age < CONTACT:
		advance = lerpf(-4.4, reach, smoothstep(WINDUP, CONTACT, _age))
	elif _age < CONTACT + FREEZE:
		advance = reach
		recoil = 3.2
		impact = 1.0 - (_age - CONTACT) / (FREEZE * 1.8)
	else:
		var settle := smoothstep(CONTACT + FREEZE, DURATION, _age)
		advance = reach * (1.0 - settle)
		recoil = sin(settle * PI) * 5.2 + 3.2 * (1.0 - settle)
		impact = (1.0 - settle) * 0.38
	_source.position = p + axis * advance
	_source.rotation = 0.15 * sign_x * (advance / 13.0)
	_target.position = q + axis * recoil
	_target.rotation = 0.21 * sign_x * (recoil / 7.0)
	if _current["kind"] == "withdraw":
		_target.position += axis * smoothstep(CONTACT, DURATION, _age) * 8.0
	_target.self_modulate = Color(1.0 - 0.25 * impact, 1.0 + 0.55 * impact, 1.0 + 1.70 * impact, 1.0)
	if bool(_current.get("out", false)) or _current["kind"] == "withdraw":
		_target.self_modulate.a = 1.0 - smoothstep(CONTACT + FREEZE, DURATION, _age)
	shake = (axis * cos((_age - CONTACT) * 107.0) + side * sin((_age - CONTACT) * 123.0) * 0.38) * impact * impact * 2.4


func _draw() -> void:
	for marker in markers:
		var bob := Vector2(0.0, sin(_clock * 5.0) * 1.1)
		var center := marker + bob + Vector2(0.0, -23.5)
		draw_circle(center + Vector2(0, 1), 9.0, Color(0.06, 0.04, 0.06, 0.92), true, -1.0, true)
		draw_arc(center, 8.5, 0.0, TAU, 22, Color("#e9b072c7"), 0.8, true)
		for angle: float in [-0.73, 0.73]:
			var blade := Vector2.UP.rotated(angle)
			var arm := blade.orthogonal()
			var base := center - blade * 3.5
			var tip := center + blade * 5.2
			draw_line(base, tip, EDGE, 3.0, true)
			draw_line(base, tip, Color("#f6ead0"), 1.4, true)
			draw_line(base - arm * 2.1, base + arm * 2.1, GOLD, 1.4, true)
			draw_line(base, base - blade * 2.0, GOLD, 1.45, true)
	if _current.is_empty():
		return
	var target: Vector2 = _current["to"]
	var origin: Vector2 = _current["from"]
	var axis := origin.direction_to(target)
	var impact := origin.lerp(target, 0.67) + Vector2(0, -3)
	if _age >= WINDUP and _age < CONTACT and bool(_current.get("magic", false)):
		var cast := smoothstep(WINDUP, CONTACT, _age)
		var pulse := origin.lerp(impact, cast)
		draw_line(pulse - axis * (3.0 + cast * 7.0), pulse, Color(0.31, 0.69, 1.0, 0.58), 3.6, true)
		draw_circle(pulse, 3.8, Color(0.15, 0.49, 1.0, 0.47), true, -1.0, true)
		draw_circle(pulse, 1.8, Color("#bbf1ff"), true, -1.0, true)
	elif _age >= WINDUP and _age < CONTACT + FREEZE:
		var slice := PackedVector2Array()
		var power := smoothstep(WINDUP, CONTACT, _age)
		for i in range(10):
			var angle := lerpf(-1.25, 1.33, float(i) / 9.0) + (power - 0.5) * 1.65
			slice.append(impact - axis * 5.0 + axis.rotated(angle) * 13.0)
		var opacity := 0.35 + power * 0.55
		draw_polyline(slice, Color(0.23, 0.59, 1.0, opacity * 0.42), 4.7, true)
		draw_polyline(slice, Color(0.78, 0.93, 1.0, opacity), 1.1, true)
	if _age < CONTACT:
		return
	var since := _age - CONTACT
	var fading := 1.0 - clampf(since / (DURATION - CONTACT), 0.0, 1.0)
	draw_circle(impact, 12.0 + since * 35.0, Color(0.12, 0.50, 1.0, fading * fading * 0.19), true, -1.0, true)
	draw_arc(impact, 4.0 + since * 72.0, 0.0, TAU, 24, Color(0.45, 0.77, 1.0, fading * 0.45), 1.3, true)
	if since < FREEZE:
		draw_circle(impact, 3.0 + 1.7 * fading, Color(0.81, 0.94, 1.0, fading), true, -1.0, true)
	for i in range(_sparks.size()):
		var v := _sparks[i].rotated(axis.angle())
		var pos := impact + v * (since + 0.028) + Vector2.DOWN * since * since * 90.0
		var shade := GOLD if i % 3 == 0 else BLUE.lerp(Color.WHITE, 0.48)
		shade.a = fading
		draw_line(pos - v.normalized() * (2.5 * fading + 1.0), pos, shade, 0.9 + fading * 0.7, true)
