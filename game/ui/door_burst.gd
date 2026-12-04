class_name DoorBurst
extends Node2D
## Disposable presentation only: the door's logical state is already BROKEN.

signal impacted

const WINDUP := 0.170
const CONTACT_HOLD := 0.045
const FLIGHT_TO_SHATTER := 0.13
const SHATTER_AT := WINDUP + CONTACT_HOLD + FLIGHT_TO_SHATTER
const IMPACT_SFX: AudioStream = preload("res://assets/sfx/door-impact.wav")
const LAUNCH_SPEED := 880.0
const FALL := 870.0
const MAX_LIFE := 2.20

var _art: Texture2D
var _row: int
var _forward: Vector2
var _cross: Vector2
var _up: Vector2
var _age := 0.0
var _hit := false
var _fragments: Array[Dictionary] = []


func setup(art: Texture2D, row: int, forward: Vector2, art_rotation: float, variation: int) -> void:
	_art = art
	_row = row
	_forward = forward.normalized()
	_cross = _forward.orthogonal()
	_up = Vector2.UP.rotated(-art_rotation)
	var rng := RandomNumberGenerator.new()
	rng.seed = variation
	var palette := [Color("#da9b52"), Color("#a65c31"), Color("#6a3724"), Color("#e8bf7c")]
	if row == 2:
		palette = [Color("#bbc6ca"), Color("#7d8992"), Color("#475766"), Color("#b98544")]
	# Individual textured shards are cut out of the original door artwork.
	var splits := [[-51.0, -32.0, -13.0, 9.0, 30.0, 50.0],
			[-51.0, -25.0, -19.0, 16.0, 24.0, 50.0]]
	for i in range(5):
		var a := Vector2(splits[0][i], -11)
		var b := Vector2(splits[0][i + 1], -11)
		var c := Vector2(splits[1][i], 11)
		var d := Vector2(splits[1][i + 1], 11)
		_add_shard(PackedVector2Array([a, b, c]), rng, Color.WHITE, true, i * 2, 10)
		_add_shard(PackedVector2Array([b, d, c]), rng, Color.WHITE, true, i * 2 + 1, 10)
	for i in range(23):
		var span := rng.randf_range(3.0, 12.0)
		var width := rng.randf_range(1.0, 3.2)
		var origin := Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-7.0, 7.0))
		_add_shard(PackedVector2Array([origin + Vector2(-span, 0), origin + Vector2(1, -width),
				origin + Vector2(span, width * 0.5), origin + Vector2(-2, width)]),
				rng, palette[i % palette.size()], false, i, 23)


func _add_shard(polygon: PackedVector2Array, rng: RandomNumberGenerator, tint: Color,
		textured: bool, ordinal: int, fan_count: int) -> void:
	var center := Vector2.ZERO
	for point in polygon:
		center += point
	center /= polygon.size()
	var shape := PackedVector2Array()
	var uv := PackedVector2Array()
	for point in polygon:
		shape.append(point - center)
		uv.append((Vector2(192, _row * 128 + 64) + point) / _art.get_size())
	var throw_up := rng.randf_range(87.0, 236.0)
	var height := _lift(FLIGHT_TO_SHATTER)
	var landing := (throw_up + sqrt(throw_up * throw_up + 2.0 * FALL * height)) / FALL
	# Spread radially from the contact, not as a rectangular spray. Big
	# fragments carry forward; light shards travel further and peel wider.
	var across := float(ordinal) / float(fan_count - 1) * 2.0 - 1.0
	var half_angle := 0.79 if textured else 1.04
	var angle := across * half_angle + rng.randf_range(-0.085, 0.085)
	var speed := rng.randf_range(265.0, 505.0) if textured else rng.randf_range(390.0, 670.0)
	_fragments.append({
		"center": center, "shape": shape, "uv": uv, "tint": tint, "textured": textured,
		"velocity": _forward.rotated(angle) * speed,
		"spin": rng.randf_range(-14.0, 14.0), "up": throw_up, "land": landing,
		"fade_at": landing + rng.randf_range(0.10, 0.35), "fade_duration": rng.randf_range(0.50, 0.85)
	})


func _process(delta: float) -> void:
	_age += delta
	if not _hit and _age >= WINDUP:
		_hit = true
		var sound := AudioStreamPlayer.new()
		sound.stream = IMPACT_SFX
		sound.volume_db = -2.0
		add_child(sound)
		sound.finished.connect(sound.queue_free)
		sound.play()
		impacted.emit()
	if _age >= MAX_LIFE:
		queue_free()
	else:
		queue_redraw()


func _lift(time: float) -> float:
	return 215.0 * time - 200.0 * time * time


func _draw() -> void:
	if _art == null:
		return
	var angle_sign := 1.0 if _forward.y > 0 else -1.0
	var hit_age := _age - WINDUP
	var launch_t := clampf(hit_age - CONTACT_HOLD, 0.0, FLIGHT_TO_SHATTER)
	# A braced door does not telegraph the hit: its leaf is still until
	# contact. It compresses there before releasing into a fast throw.
	var kick := pow(launch_t / FLIGHT_TO_SHATTER, 0.72) * LAUNCH_SPEED * FLIGHT_TO_SHATTER
	var ground := _forward * kick
	var tilt := launch_t * 4.4 * angle_sign
	if _age < SHATTER_AT:
		_shadow(ground, 37.0, 0.24)
		var crush := 1.0 - 0.31 * (1.0 - smoothstep(0.0, 0.06, hit_age)) if hit_age >= 0.0 else 1.0
		draw_set_transform(ground + _up * _lift(launch_t), tilt, Vector2(1.0, crush))
		draw_texture_rect_region(_art, Rect2(-64, -64, 128, 128), Rect2(128, _row * 128, 128, 128))
		draw_set_transform(Vector2.ZERO)
		_draw_impact(hit_age)
		return
	var t := _age - SHATTER_AT
	for bit in _fragments:
		var alpha := 1.0 - smoothstep(float(bit.fade_at), float(bit.fade_at) + float(bit.fade_duration), t)
		if alpha <= 0.0:
			continue
		var air := minf(t, float(bit.land))
		var slide := minf(maxf(t - float(bit.land), 0.0), 0.18)
		var travel := air - air * air * 0.43 + slide * (0.34 - slide * 0.94)
		var position_on_floor: Vector2 = ground + bit.center.rotated(tilt) + bit.velocity * travel
		var height := maxf(_lift(FLIGHT_TO_SHATTER) + float(bit.up) * air - FALL * air * air * 0.5, 0.0)
		if bit.textured:
			height += 4.0 * sin(PI * (slide / 0.18))
		_shadow(position_on_floor, 8.0 if bit.textured else 3.5, alpha * 0.28)
		draw_set_transform(position_on_floor + _up * height,
				tilt + float(bit.spin) * (air + slide * 0.35), Vector2.ONE)
		var color: Color = bit.tint
		color.a = alpha
		if bit.textured:
			draw_polygon(bit.shape, PackedColorArray([color]), bit.uv, _art)
		else:
			draw_colored_polygon(bit.shape, color)
	draw_set_transform(Vector2.ZERO)
	_draw_impact(hit_age)


func _draw_impact(t: float) -> void:
	if t < 0.0 or t > 0.25:
		return
	var opacity := 1.0 - smoothstep(0.0, 0.25, t)
	# A short, warm fracture flash stays on the door, never the whole screen.
	if t < 0.08:
		var white := Color(1.0, 0.89, 0.61, 0.95 * (1.0 - t / 0.08))
		draw_line(-_cross * 45, _cross * 45, white, 3.5, true)
		draw_line(-_forward * 28, _forward * 32, white, 7.0, true)
	# Two displaced dust wings, and tight sparks pushed down the corridor.
	for i in range(12):
		var side := 1.0 if i % 2 == 0 else -1.0
		var spread := 25.0 + 5.0 * (i % 6)
		var center := _forward * t * (140.0 + 22.0 * float(i % 4)) + _cross * side * (spread + 110.0 * t)
		draw_circle(center, 3.4 + t * 31 + float(i % 3), Color(0.72, 0.56, 0.42, 0.16 * opacity), true, -1.0, true)
		if i % 3 != 0:
			var hue := Color(1.0, 0.53, 0.24, 0.78 * opacity)
			draw_line(center, center + _forward * (6.0 + 11.0 * opacity), hue, 1.3, true)


func _shadow(center: Vector2, radius: float, alpha: float) -> void:
	draw_set_transform(center + Vector2(3, 5), 0.0, Vector2(1, 0.29))
	draw_circle(Vector2.ZERO, radius, Color(0.03, 0.025, 0.024, alpha), true, -1.0, true)
