class_name ShieldSkeletonAnimator
extends Control
## Cutout woodblock rig. Contact timing, bone impacts and snap-back are visual;
## turn resolution and world position stay with the combat controller.
signal impact(state: StringName)
signal swing_releasing(state: StringName)
signal force_released(state: StringName)
signal finished(state: StringName)
signal shatter_finished
signal wall_impact(scene_point: Vector2, incoming: Vector2)
signal reassembly_started

const PARTS := "res://assets/woodcut/skeleton/parts.webp"
const POSES := "res://assets/woodcut/skeleton/battle-poses.webp"
const POSE_BOX := Vector2(560, 500)
const POSE_PIVOT := Vector2(350, 465)
const COLUMNS := 4
const ROWS := 5
const JAW := 16
const STEP := 1.0 / 120.0
const FALL_TIME := 0.94
const RETURN_TIME := 1.48
# Recovery clock: settle, lift feet/pelvis, fit rib cage, attach arms,
# then socket the jaw and skull. Each part keeps the pose it landed in.
const REJOIN := [
	Vector2(0.90, 1.37), Vector2(0.34, 0.94), Vector2(0.13, 0.66), Vector2(0.53, 1.14),
	Vector2(0.54, 1.00), Vector2(0.66, 1.10), Vector2(0.56, 1.05), Vector2(0.69, 1.15),
	Vector2(0.12, 0.58), Vector2(0.03, 0.46), Vector2(0.17, 0.64), Vector2(0.07, 0.50),
	Vector2(0.78, 1.23), Vector2(0.81, 1.28), Vector2(0.43, 0.99), Vector2(0.25, 0.74), Vector2(0.98, 1.40),
]
const GRAVITY := 1630.0
const DURATION := {&"sword": 0.72, &"shield_bash": 0.66, &"blockade": 0.42, &"ram": 0.92, &"hurt": 0.42}
const CONTACT := {&"sword": 0.35, &"shield_bash": 0.29, &"ram": 0.47}
# Painter order: cape/behind limbs, pelvis, torso, skull, front arm, held items.
const ORDER := [3, 10, 11, 6, 7, 8, 9, 2, 1, 0, JAW, 4, 5, 12, 13]
const HOME := [
	Vector3(-1, -320, -0.18), Vector3(9, -246, -0.12), Vector3(19, -168, 0.06), Vector3(57, -207, -0.08),
	Vector3(-29, -243, 0.30), Vector3(-56, -208, 0.77), Vector3(42, -239, -0.11), Vector3(37, -202, 0.65),
	Vector3(-9, -123, -0.07), Vector3(-19, -45, 0.08), Vector3(39, -112, -0.15), Vector3(55, -34, -0.22),
	Vector3(-100, -244, -0.25), Vector3(-1, -190, -0.13),
	Vector3(1, -242, 0.13), Vector3(33, -147, -0.11), Vector3(0, -324, -0.07),
]
const HEIGHTS := [112.0, 117.0, 102.0, 208.0, 69.0, 78.0, 67.0, 77.0, 94.0, 106.0, 94.0, 103.0,
	166.0, 160.0, 23.0, 24.0, 42.0]
const WIDTH_CAP := [92.0, 108.0, 87.0, 148.0, 45.0, 53.0, 57.0, 51.0, 53.0, 60.0, 54.0, 57.0,
	96.0, 119.0, 39.0, 36.0, 34.0]
const BONE_GLOW := Color("#b4dbff")

class Fragment:
	var pos: Vector2
	var vel: Vector2
	var angle: float
	var spin: float
	var floor_y: float
	var edge_radius: float
	var wall_hits := 0

var book_advance := 0.0
var manual_force_impact := false
var _sheet: Texture2D
var _drawn_poses: Texture2D
var _regions: Array[Rect2] = []
var _sprite_sizes: Array[Vector2] = []
var _fragments: Array[Fragment] = []
var _rng := RandomNumberGenerator.new()
var _state: StringName = &"idle"
var _time := 0.0
var _clock := 0.0
var _pause := 0.0
var _blocked := false
var _sent := false
var _swing_sent := false
var _alive := true
var _breaking := false
var _returns := true
var _scatter_sign := 1.0
var _fracture_time := 0.0
var _carry := 0.0
var _reported_wall := false
var _rebuilding := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_drawn_poses = load(POSES) as Texture2D if ResourceLoader.exists(POSES) else null
	_sheet = load(PARTS) as Texture2D if ResourceLoader.exists(PARTS) else null
	if _sheet == null:
		return
	var source := _sheet.get_image()
	var box := source.get_size() / Vector2i(COLUMNS, ROWS)
	for i in range(HOME.size()):
		var region := Rect2i(Vector2i(i % COLUMNS, i / COLUMNS) * box, box)
		var used := source.get_region(region).get_used_rect()
		if used.has_area():
			used.position += region.position
		_regions.append(Rect2(used))
		var h: float = HEIGHTS[i]
		var w := h * float(used.size.x) / maxf(1.0, float(used.size.y))
		if w > WIDTH_CAP[i]:
			h *= WIDTH_CAP[i] / w
			w = WIDTH_CAP[i]
		_sprite_sizes.append(Vector2(w, h))


func reset() -> void:
	_alive = true
	_breaking = false
	_fracture_time = 0.0
	_carry = 0.0
	_fragments.clear()
	play(&"idle")


func play(state: StringName, hold_at_windup: bool = false) -> void:
	if state == &"down":
		_begin_shatter(Vector2.RIGHT, false, 0.20)
		return
	_state = state if DURATION.has(state) or state == &"brace" else &"idle"
	_time = 0.0
	_pause = 0.0
	_sent = false
	_swing_sent = false
	_blocked = hold_at_windup
	queue_redraw()


func resume() -> void:
	_blocked = false


func hold_contact(seconds: float) -> void:
	_pause = maxf(_pause, seconds)


func pose_unit() -> float:
	return maxf(0.01, minf(size.y / 392.0, size.x / 227.0))


func pose_origin() -> Vector2:
	return Vector2(size.x * 0.57, size.y * 0.965)


func body_contact() -> Vector2:
	return pose_origin() + Vector2(0, -235) * pose_unit()


func book_displacement() -> float:
	return -_root_pose().x * pose_unit()


func shatter(direction: Vector2, survives: bool) -> void:
	_begin_shatter(direction, survives, 1.0)


func _fracture_part_count() -> int:
	return HOME.size()


func _begin_shatter(direction: Vector2, survives: bool, impulse: float) -> void:
	if not _alive or _breaking:
		return
	_breaking = true
	_returns = survives
	_fracture_time = 0.0
	_carry = 0.0
	_fragments.clear()
	_reported_wall = false
	_rebuilding = false
	_scatter_sign = -1.0 if direction.x < 0.0 else 1.0
	for i in range(_fracture_part_count()):
		var p := _part_pose(i)
		var f := Fragment.new()
		f.pos = Vector2(p.x, p.y)
		f.angle = p.z
		var speed := _rng.randf_range(70.0, 244.0)
		var lift := _rng.randf_range(-230.0, -70.0)
		if impulse >= 0.5:
			# The force blast throws a directional fan, not a vertical fountain.
			# The skull leads; the heavy shield and sword hit half a beat later.
			var scene := get_parent() as Control
			var width := scene.size.x if scene != null else 440.0
			var wall := width * (0.945 if _scatter_sign > 0 else 0.055)
			var to_wall := absf((wall - position.x - pose_origin().x) / pose_unit() - p.x)
			var flight := _rng.randf_range(0.14, 0.28)
			if i == 0:
				flight = 0.125
			elif i in [12, 13]:
				flight += 0.07
			speed = clampf(to_wall / flight * 1.12, 340.0, 3300.0)
			lift = _rng.randf_range(-260.0, -90.0) if i not in [8, 9, 10, 11] else _rng.randf_range(-360.0, -210.0)
		f.vel = Vector2(_scatter_sign * speed * impulse, lift * impulse)
		if impulse < 0.5:
			f.vel.x += _rng.randf_range(-18.0, 25.0)
		f.spin = _rng.randf_range(8.0, 19.0) * (-1.0 if i % 2 == 0 else 1.0) * lerpf(0.48, 1.0, impulse)
		f.edge_radius = clampf(_sprite_size(i).x * 0.30, 7.0, 29.0)
		f.floor_y = -maxf(5.0, minf(26.0, _sprite_size(i).length() * 0.16)) + _rng.randf_range(-4.0, 10.0)
		_fragments.append(f)
	play(&"idle")


func _simulate_fragments(dt: float) -> void:
	var scene := get_parent() as Control
	var unit := pose_unit()
	var origin_x := position.x + pose_origin().x
	# Keep the spray in the arena. Bones that reach the side of the scene
	# ricochet; they do not get teleported back at the start of reassembly.
	var left_edge := (scene.size.x * 0.055 - origin_x) / unit if scene != null else -600.0
	var right_edge := (scene.size.x * 0.945 - origin_x) / unit if scene != null else 600.0
	for f in _fragments:
		f.vel.y += GRAVITY * dt
		f.pos += f.vel * dt
		f.angle += f.spin * dt
		f.vel.x *= exp(-1.6 * dt)
		f.spin *= exp(-1.2 * dt)
		var lower := left_edge + f.edge_radius
		var upper := right_edge - f.edge_radius
		var side := 1.0 if f.pos.x > upper and f.vel.x > 0.0 else (-1.0 if f.pos.x < lower and f.vel.x < 0.0 else 0.0)
		if side != 0.0:
			var hit_speed := absf(f.vel.x)
			var wall := right_edge if side > 0.0 else left_edge
			f.pos.x = upper if side > 0.0 else lower
			f.vel.x = -side * minf(hit_speed * 0.51, 620.0)
			f.vel.y = clampf(f.vel.y + 38.0, -220.0, 350.0)
			f.spin *= -0.73
			f.wall_hits += 1
			if not _reported_wall and hit_speed >= 285.0:
				_reported_wall = true
				wall_impact.emit(position + pose_origin() + Vector2(wall, f.pos.y) * unit, Vector2(side, 0.0))
		if f.pos.y >= f.floor_y and f.vel.y > 0.0:
			f.pos.y = f.floor_y
			if f.vel.y > 32.0:
				f.vel.y *= -0.37
				f.vel.x *= 0.72
				f.spin *= -0.46
			else:
				f.vel.y = 0.0
				f.vel.x *= exp(-13.0 * dt)
				f.spin *= exp(-12.0 * dt)


func _release_swing(contact_time: float) -> void:
	if not _swing_sent and _state in [&"sword", &"sweep"] and _time >= contact_time - 0.15:
		_swing_sent = true
		swing_releasing.emit(_state)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _alive:
		return
	_clock = fposmod(_clock + delta, 40.0)
	if _breaking:
		var previous_time := _fracture_time
		_fracture_time += delta
		var physical_delta := delta if not _returns else clampf(FALL_TIME - previous_time, 0.0, delta)
		if physical_delta > 0.0:
			_carry += minf(0.08, physical_delta)
			while _carry >= STEP:
				_simulate_fragments(STEP)
				_carry -= STEP
		if _returns and not _rebuilding and _fracture_time >= FALL_TIME:
			_rebuilding = true
			reassembly_started.emit()
		if _fracture_time >= FALL_TIME + (RETURN_TIME if _returns else 0.48):
			_alive = _returns
			_breaking = false
			if _returns:
				_fragments.clear()
			shatter_finished.emit()
		queue_redraw()
		return
	if DURATION.has(_state):
		var effective := maxf(0.0, delta - _pause)
		_pause = maxf(0.0, _pause - delta)
		if not (_blocked and _time >= 0.18):
			_time += effective
		if CONTACT.has(_state):
			_release_swing(float(CONTACT[_state]))
		if not _sent and CONTACT.has(_state) and _time >= CONTACT[_state]:
			_sent = true
			impact.emit(_state)
		if _time >= DURATION[_state]:
			var previous := _state
			_state = &"brace" if previous == &"blockade" else &"idle"
			_time = 0.0
			finished.emit(previous)
	queue_redraw()


static func _smooth(at: float, left: float, right: float) -> float:
	return smoothstep(left, right, at)


func _root_pose() -> Vector3:
	var t := _time
	var advance := clampf(book_advance / pose_unit(), 0.0, 750.0)
	match _state:
		&"sword":
			var load_up := _smooth(t, 0, 0.20) * (1.0 - _smooth(t, 0.23, 0.35))
			var release := _smooth(t, 0.23, 0.35) * (1.0 - _smooth(t, 0.40, 0.72))
			return Vector3(23 * load_up - (52.0 + advance * 0.28) * release, 12 * load_up - 23 * release, 0.13 * load_up - 0.17 * release)
		&"shield_bash":
			var load_up := _smooth(t, 0, 0.14) * (1.0 - _smooth(t, 0.16, 0.29))
			var release := _smooth(t, 0.17, 0.29) * (1.0 - _smooth(t, 0.36, 0.66))
			return Vector3(14 * load_up - (73.0 + advance * 0.35) * release, 23 * load_up - 12 * release, 0.14 * load_up - 0.20 * release)
		&"blockade", &"brace":
			var raise := _smooth(t, 0, 0.42) if _state == &"blockade" else 1.0
			return Vector3(-15 * raise, 22 * raise, -0.16 * raise)
		&"ram":
			var wind := 1.0 - _smooth(t, 0.09, 0.21)
			var surge := _smooth(t, 0.14, 0.47) * (1.0 - _smooth(t, 0.61, 0.92))
			return Vector3(25 * wind - (104.0 + advance * 0.87) * surge, 22 * wind - 12 * surge, -0.14 * wind - 0.31 * surge)
		&"hurt":
			var flinch := _smooth(t, 0, 0.09) * (1.0 - _smooth(t, 0.10, 0.42))
			return Vector3(25 * flinch, -5 * flinch, 0.21 * flinch)
	return Vector3.ZERO


func _part_pose(i: int) -> Vector3:
	if i == JAW:
		var head := _part_pose(0)
		var head_scale := _sprite_size(0).y / 112.0
		var clack := 0.022 * sin(_clock * 2.43)
		if _state in [&"sword", &"shield_bash", &"ram"]:
			clack += 0.24 * sin(PI * clampf(_time / float(DURATION[_state]), 0.0, 1.0))
		var jaw := Vector2(head.x, head.y) + Vector2(0, 26.0 * head_scale).rotated(head.z)
		return Vector3(jaw.x, jaw.y, head.z - clack)
	var base: Vector3 = HOME[i]
	var p := Vector2(base.x, base.y)
	var angle := base.z
	var root := _root_pose()
	var amplitude := 1.0 if _state == &"idle" else (0.37 if _state in [&"brace", &"blockade"] else 0.0)
	var breath := sin(_clock * 2.43) * amplitude
	var sway := sin(_clock * 1.82) * 2.3 * amplitude
	if i <= 7 or i >= 12:
		p += Vector2(sway, breath * 2.4)
		angle += (0.008 if i == 1 else 0.018) * breath
	if i in [4, 5, 6, 7, 12, 13]:
		var blade_arm := i in [4, 5, 12]
		var shoulder := (Vector2(-28, -267) if blade_arm else Vector2(44, -267)) + Vector2(sway, breath * 2.4)
		var upper_angle := 0.30 if blade_arm else -0.07
		var lower_angle := 0.62 if blade_arm else 0.83
		var blade_angle := 0.62
		var shield_angle := -0.14
		if _state == &"sword" and blade_arm:
			var wind := _smooth(_time, 0.00, 0.20) * (1.0 - _smooth(_time, 0.22, 0.35))
			var swing := _smooth(_time, 0.21, 0.35) * (1.0 - _smooth(_time, 0.39, 0.72))
			upper_angle += -2.43 * wind + 0.99 * swing
			lower_angle += -2.23 * wind + 1.03 * swing
			blade_angle += -2.45 * wind + 0.92 * swing
		if _state in [&"shield_bash", &"blockade", &"brace", &"ram"] and not blade_arm:
			var raised := 1.0
			if _state == &"shield_bash":
				raised = _smooth(_time, 0.00, 0.12) * (1.0 - _smooth(_time, 0.38, 0.66))
			elif _state == &"blockade":
				raised = _smooth(_time, 0.00, 0.36)
			elif _state == &"ram":
				raised = 1.0 - _smooth(_time, 0.62, 0.92)
			upper_angle += 0.83 * raised
			lower_angle += 1.27 * raised
			shield_angle -= 0.27 * raised
		var elbow := shoulder + Vector2.DOWN.rotated(upper_angle) * 52.0
		var wrist := elbow + Vector2.DOWN.rotated(lower_angle) * 57.0
		if i in [4, 6]:
			p = shoulder.lerp(elbow, 0.48)
			angle = upper_angle
		elif i in [5, 7]:
			p = elbow.lerp(wrist, 0.50)
			angle = lower_angle
		elif i == 12:
			var blade := _sprite_size(12)
			var grip := Vector2(0.0, -blade.y * 0.36)
			p = wrist - grip.rotated(blade_angle)
			angle = blade_angle
		else:
			p = wrist + Vector2(16.0, 8.0)
			angle = shield_angle
	elif i in [8, 9, 10, 11]:
		var near := i in [8, 9]
		var hip := Vector2(-6, -159) if near else Vector2(38, -153)
		var stride := sin(_time * (28.0 if _state == &"ram" else 14.0)) * clampf(absf(root.x) / 58.0, 0.0, 1.0) * (1.0 if near else -1.0)
		var thigh := (0.14 if near else -0.11) + 0.34 * stride
		var calf := (0.02 if near else -0.12) - 0.43 * stride
		var knee := hip + Vector2.DOWN.rotated(thigh) * 77.0
		var ankle := knee + Vector2.DOWN.rotated(calf) * (79.0 if near else 74.0)
		if i in [8, 10]:
			p = hip.lerp(knee, 0.48)
			angle = thigh
		else:
			p = knee.lerp(ankle, 0.37)
			angle = calf
	if i == 3:
		angle += absf(root.x) * 0.0015
		p.x += absf(root.x) * 0.085
	var pivot := Vector2(11, -122)
	p = pivot + (p - pivot).rotated(root.z) + Vector2(root.x, root.y)
	return Vector3(p.x, p.y, angle + root.z)

func _sprite_size(i: int) -> Vector2:
	return _sprite_sizes[i] if i < _sprite_sizes.size() else Vector2(30, 60)


func _draw_piece(i: int, p: Vector2, angle: float, alpha := 1.0) -> void:
	if _sheet == null or i >= _regions.size() or not _regions[i].has_area() or alpha <= 0.01:
		return
	var unit := pose_unit()
	var extent := _sprite_size(i) * unit
	draw_set_transform(pose_origin() + p * unit, angle)
	draw_texture_rect_region(_sheet, Rect2(-extent * 0.5, extent), _regions[i], Color(1, 1, 1, alpha))


func _join_progress(i: int) -> float:
	var window: Vector2 = REJOIN[i]
	return _smooth(_fracture_time - FALL_TIME, window.x, window.y) if _returns else 0.0


func _drawn_frame() -> int:
	match _state:
		&"sword":
			if _time >= 0.47:
				return 3
			if _time >= 0.30:
				return 2
			return 1 if _time >= 0.09 else 0
		&"blockade", &"brace":
			return 4 if _state == &"brace" or _time >= 0.14 else 0
		&"shield_bash":
			if _time >= 0.42:
				return 3
			if _time >= 0.23:
				return 5
			return 4 if _time >= 0.08 else 0
		&"ram":
			if _time >= 0.62:
				return 3
			return 6 if _time >= 0.15 else 4
		&"hurt":
			return 7 if _time < 0.26 else 3
	return 0


func _draw_intact(frame: int, root_pose: Vector3, alpha := 1.0) -> void:
	var unit := pose_unit()
	var source := Rect2(Vector2(float(frame % 4), floorf(float(frame) * 0.25)) * POSE_BOX, POSE_BOX)
	draw_set_transform(pose_origin() + Vector2(root_pose.x, root_pose.y * 0.18) * unit, root_pose.z * 0.08)
	draw_texture_rect_region(_drawn_poses, Rect2(-POSE_PIVOT * unit, POSE_BOX * unit), source, Color(1, 1, 1, alpha))


func _draw() -> void:
	if not _alive:
		for i in ORDER + [14, 15]:
			if i < _fragments.size():
				var settled: Fragment = _fragments[i]
				_draw_piece(i, settled.pos, settled.angle)
		draw_set_transform(Vector2.ZERO)
		return
	if _breaking:
		draw_set_transform(Vector2.ZERO)
		var u := pose_unit()
		var landing := _smooth(_fracture_time, FALL_TIME + 1.37, FALL_TIME + RETURN_TIME) if _returns and _drawn_poses != null else 0.0
		for i in ORDER + [14, 15]:
			if i >= _fragments.size():
				continue
			var f: Fragment = _fragments[i]
			var r := _join_progress(i)
			var home := _part_pose(i)
			var to := Vector2(home.x, home.y)
			var at := f.pos.lerp(to, r)
			if _returns and r > 0.0:
				at.y -= sin(r * PI) * (22.0 + float(i % 5) * 6.0)
				var tail := f.pos.lerp(to, maxf(0.0, r - 0.15))
				draw_set_transform(Vector2.ZERO)
				draw_line(pose_origin() + tail * u, pose_origin() + at * u,
					Color(BONE_GLOW, 0.21 * sin(r * PI)), maxf(1.0, 2.1 * u), true)
			var alpha := 1.0 - _smooth(r, 0.60, 1.0) if i in [14, 15] else 1.0
			_draw_piece(i, at, lerp_angle(f.angle, home.z, r), alpha * (1.0 - landing))
		if landing > 0.0:
			_draw_intact(0, Vector3.ZERO, landing)
	else:
		var u := pose_unit()
		var base := pose_origin() + Vector2(_root_pose().x * 0.86 * u, -3.0 * u)
		var points := PackedVector2Array()
		for index in range(24):
			var a := TAU * float(index) / 24.0
			points.append(base + Vector2(cos(a) * 71.0, sin(a) * 13.0) * u)
		draw_colored_polygon(points, Color(0.008, 0.012, 0.018, 0.36))
		if _drawn_poses != null:
			_draw_intact(_drawn_frame(), _root_pose())
		else:
			for i in ORDER:
				var p := _part_pose(i)
				_draw_piece(i, Vector2(p.x, p.y), p.z)
	draw_set_transform(Vector2.ZERO)
