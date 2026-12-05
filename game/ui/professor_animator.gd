class_name ProfessorAnimator
extends Control
## Attacks use painted poses. Idle deforms the same approved resting art with an
## anchored mesh, so breathing and grip shifts stay continuous between frames.

signal impact(state: StringName)
signal force_released(state: StringName)
signal finished(state: StringName)

const BOOK_SHEET := "res://assets/professor/character-book.png"
const CAST_SHEET := "res://assets/professor/character-cast.png"
const REACTION_SHEET := "res://assets/professor/character-reactions.png"
const CELL := Vector2(448.0, 448.0)
const FOOT := Vector2(272.0, 416.0)
const BOOK_DWELL := [0.105, 0.070, 0.125, 0.048, 0.083, 0.140, 0.095, 0.080]
const CAST_DWELL := [0.165, 0.140, 0.180, 0.100, 0.110, 0.180, 0.110, 0.095]
const WEAK_DWELL := [0.145, 0.120, 0.155, 0.115, 0.075, 0.180, 0.110, 0.085]
const RECOVER := [0, 1, 2, 3, 4, 5, 1, 0]
const PALE_BLUE := Color("#daefff")
const BLUE := Color("#5bbafc")
const GOLD := Color("#f6c883")
const FORCE_FLIGHT := 0.16
const IDLE_PERIOD := 4.8
const IDLE_GRID_X := [128, 144, 158, 172, 186, 198, 208, 218, 228, 238, 248, 260, 276, 292, 304]
const IDLE_GRID_Y := [16, 29, 42, 56, 70, 84, 98, 112, 124, 136, 148, 160, 172, 184, 197, 212, 228, 246, 268, 292, 322, 351, 382, 407, 430]

var book_advance := 0.0
var manual_force_impact := false

var _book: Texture2D
var _cast: Texture2D
var _reaction: Texture2D
var _state: StringName = &"idle"
var _frame := 0
var _frame_time := 0.0
var _clock := 0.0
var _idle_clock := 0.0
var _idle_vertices := PackedVector2Array()
var _idle_uvs := PackedVector2Array()
var _idle_indices := PackedInt32Array()
var _idle_points := PackedVector2Array()
var _idle_colors := PackedColorArray([Color.WHITE])
var _effect_age := 2.0
var _hold := false
var _contact_hold := 0.0
var _impact_sent := false
var _has_started := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in [BOOK_SHEET, CAST_SHEET, REACTION_SHEET]:
		if not ResourceLoader.exists(p):
			continue
		var art := load(p) as Texture2D
		match p:
			BOOK_SHEET: _book = art
			CAST_SHEET: _cast = art
			REACTION_SHEET: _reaction = art
	if _reaction != null:
		_build_idle_mesh()


func play(state: StringName, hold_at_windup: bool = false) -> void:
	if state not in [&"idle", &"book", &"cast", &"weak_cast", &"guard", &"hurt"]:
		state = &"idle"
	# Don't re-wind a held pose if a refreshed HUD repeats the same request.
	if state == _state and hold_at_windup and _hold:
		return
	if state == &"idle" and _state != &"idle":
		_idle_clock = 0.0
	_state = state
	_contact_hold = 0.0
	_frame = 0
	_frame_time = 0.0
	_effect_age = 2.0
	_hold = hold_at_windup and state in [&"book", &"cast", &"weak_cast"]
	_impact_sent = false
	_has_started = state != &"idle"
	queue_redraw()


func resume() -> void:
	_hold = false


func hold_contact(seconds: float) -> void:
	_contact_hold = maxf(_contact_hold, seconds)


func _dwell() -> Array:
	match _state:
		&"book": return BOOK_DWELL
		&"cast": return CAST_DWELL
		&"weak_cast": return WEAK_DWELL
		&"guard": return [0.09, 0.35, 0.14]
		&"hurt": return [0.08, 0.14, 0.16]
	return []


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	if _state == &"idle":
		_idle_clock = fposmod(_idle_clock + delta, IDLE_PERIOD)
	_effect_age += delta
	if not manual_force_impact and _state in [&"cast", &"weak_cast"] and _frame >= 4 and _effect_age >= FORCE_FLIGHT:
		_send_impact()
	if _state != &"idle":
		var dwell := _dwell()
		var frame_delta := maxf(0.0, delta - _contact_hold)
		_contact_hold = maxf(0.0, _contact_hold - delta)
		if frame_delta > 0.0 and not (_hold and _frame == 2):
			_frame_time += frame_delta
			while _frame_time >= float(dwell[_frame]):
				_frame_time -= float(dwell[_frame])
				_frame += 1
				if _frame == 4 and _state in [&"book", &"cast", &"weak_cast"]:
					_effect_age = 0.0
					if _state == &"book":
						_send_impact()
						if _contact_hold > 0.0:
							_frame_time = 0.0
							break
					else:
						force_released.emit(_state)
				if _frame >= dwell.size():
					var playing := _state
					if not manual_force_impact and playing in [&"cast", &"weak_cast"]:
						_send_impact()
					_state = &"idle"
					_idle_clock = 0.0
					_frame = 0
					_frame_time = 0.0
					if _has_started:
						finished.emit(playing)
					break
				if _hold and _frame == 2:
					_frame_time = 0.0
					break
	queue_redraw()


func manual_impact() -> void:
	impact.emit(&"cast")


func _send_impact() -> void:
	if not _impact_sent:
		_impact_sent = true
		impact.emit(_state)


func pose_unit() -> float:
	return minf(size.y / 405.0, size.x / 254.0)


func pose_origin() -> Vector2:
	return Vector2(size.x * 0.54, size.y * 0.965)


func book_displacement() -> float:
	if _state != &"book" or _frame < 2:
		return 0.0
	if _frame == 2:
		return book_advance * 0.72 * smoothstep(0.0, BOOK_DWELL[2], _frame_time)
	if _frame == 3:
		return book_advance * (0.72 + 0.28 * clampf(_frame_time / BOOK_DWELL[3], 0.0, 1.0))
	if _frame == 4:
		return book_advance
	var elapsed := _frame_time
	for frame in range(5, _frame):
		elapsed += BOOK_DWELL[frame]
	return book_advance * (1.0 - smoothstep(0.0, BOOK_DWELL[5] + BOOK_DWELL[6] + BOOK_DWELL[7], elapsed))


func _draw() -> void:
	var pose := _frame
	var sheet := _book
	if _state in [&"cast", &"weak_cast"]:
		sheet = _cast if _cast != null else _book
		pose = RECOVER[mini(_frame, RECOVER.size() - 1)]
	elif _state in [&"guard", &"hurt"] and _reaction != null:
		sheet = _reaction
		pose = ([1, 2, 1] if _state == &"guard" else [3, 4, 5])[_frame]
	elif _state == &"idle" and _reaction != null:
		sheet = _reaction
		pose = 0
	else:
		pose = RECOVER[mini(_frame, RECOVER.size() - 1)]
	var unit := pose_unit()
	var base := pose_origin() - Vector2(book_displacement(), 0.0)
	if unit <= 0.0:
		return
	var root := base
	if _state == &"hurt":
		root.x += (10.0 if _frame == 0 else 4.0 if _frame == 1 else 0.0) * unit
	var shadow := PackedVector2Array()
	for i in range(24):
		var angle := TAU * float(i) / 24.0
		shadow.append(base + Vector2(cos(angle) * 55.0, sin(angle) * 8.0) * unit)
	draw_colored_polygon(shadow, Color(0.02, 0.035, 0.045, 0.5))
	if _state == &"idle" and _reaction != null:
		_draw_idle_mesh(root - FOOT * unit, unit)
	elif sheet != null:
		var frame_origin := Vector2(float(posmod(pose, 3)), floorf(float(pose) / 3.0)) * CELL
		var region := Rect2(frame_origin, CELL)
		var dest := Rect2(root - FOOT * unit, CELL * unit)
		draw_texture_rect_region(sheet, dest, region)
	if _state in [&"cast", &"weak_cast", &"book"]:
		_draw_action_markers(base, unit)


func _build_idle_mesh() -> void:
	# Pixel-space grid covers only reaction frame zero. UVs do not touch neighbouring
	# poses, and the same topology is reused every frame (one canvas draw call).
	var sheet_size := _reaction.get_size()
	for y: float in IDLE_GRID_Y:
		for x: float in IDLE_GRID_X:
			var point := Vector2(x, y)
			_idle_vertices.append(point)
			_idle_uvs.append(point / sheet_size)
	_idle_points.resize(_idle_vertices.size())
	var width := IDLE_GRID_X.size()
	for y in range(IDLE_GRID_Y.size() - 1):
		for x in range(width - 1):
			var a := y * width + x
			_idle_indices.append_array(PackedInt32Array([a, a + 1, a + width, a + 1, a + width + 1, a + width]))


static func _idle_drivers(seconds: float) -> Vector3:
	var t := fposmod(seconds, IDLE_PERIOD) / IDLE_PERIOD
	var breath := 0.5 - 0.5 * cos(TAU * t)
	var head := sin(PI * smoothstep(0.23, 0.89, t))
	var grip := sin(PI * smoothstep(0.39, 0.91, t))
	return Vector3(breath, head * head, grip * grip)


# Pixel-space sample of the same rig used by the renderer. The neutral pose
# and the wrap are exact; canvas transforms are not part of this motion.
static func _idle_offset(point: Vector2, seconds: float) -> Vector2:
	return _idle_deform(point, _idle_drivers(seconds))


static func _idle_deform(point: Vector2, pose: Vector3) -> Vector2:
	# The coat and hips damp the shoulder/chest motion; ankles and feet are pins.
	var pin := 1.0 - smoothstep(294.0, 382.0, point.y)
	var upper := 1.0 - smoothstep(153.0, 290.0, point.y)
	var ribcage := smoothstep(85.0, 120.0, point.y) * (1.0 - smoothstep(171.0, 255.0, point.y))
	var offset := Vector2((point.x - 212.0) * 0.043 * ribcage, -3.5 * upper) * pose.x

	# A small tilt and leftward glance pivot around the collar, not the sprite center.
	var neck := point - Vector2(213.0, 99.0)
	var head := 1.0 - smoothstep(84.0, 116.0, point.y)
	offset += (Vector2(-4.3, 0.9) + Vector2(-neck.y, neck.x) * -0.047) * head * pose.y

	# The book and its supporting hand are near-rigid, feathered through the sleeve.
	var book := smoothstep(164.0, 193.0, point.x) * (1.0 - smoothstep(246.0, 278.0, point.x))
	book *= smoothstep(102.0, 126.0, point.y) * (1.0 - smoothstep(188.0, 228.0, point.y))
	var wrist := point - Vector2(243.0, 169.0)
	offset += (Vector2(-4.3, -4.6) + Vector2(-wrist.y, wrist.x) * 0.055) * book * pose.z

	var loose_hand := (1.0 - smoothstep(154.0, 193.0, point.x))
	loose_hand *= smoothstep(179.0, 211.0, point.y) * (1.0 - smoothstep(247.0, 280.0, point.y))
	offset += Vector2(2.4, -1.6) * loose_hand * pose.z
	return offset * pin


func _draw_idle_mesh(origin: Vector2, unit: float) -> void:
	var pose := _idle_drivers(_idle_clock)
	for i in range(_idle_vertices.size()):
		var point := _idle_vertices[i]
		_idle_points[i] = origin + (point + _idle_deform(point, pose)) * unit
	RenderingServer.canvas_item_add_triangle_array(
		get_canvas_item(), _idle_indices, _idle_points, _idle_colors, _idle_uvs,
		PackedInt32Array(), PackedFloat32Array(), _reaction.get_rid())


func _draw_action_markers(base: Vector2, unit: float) -> void:
	# Hand-origin effects are separate from the transparent art. Turn phase
	# still aligns even if the player takes time to answer the challenge.
	var palm_offsets: Array[Vector2] = [
		Vector2(-103.0, -261.0), Vector2(-91.0, -278.0), Vector2(-104.0, -271.0),
		Vector2(-150.0, -294.0), Vector2(-194.0, -303.0), Vector2(-194.0, -303.0),
		Vector2(-194.0, -303.0), Vector2(-194.0, -303.0),
	]
	var palm := base + palm_offsets[_frame] * unit
	if _state == &"book":
		if _effect_age < 0.12:
			var alpha := 1.0 - _effect_age / 0.12
			var out := base + Vector2(-233.0, -266.0) * unit
			draw_arc(out, (30.0 + _effect_age * 50.0) * unit, PI * 0.58, PI * 1.50, 22,
				Color(GOLD, alpha * 0.54), 1.8 * unit, true)
			for i in range(4):
				var angle := PI + (float(i) - 1.5) * 0.36
				var direction := Vector2.from_angle(angle)
				draw_line(out + direction * 13.0 * unit, out + direction * (20.0 + _effect_age * 150.0) * unit,
					Color(GOLD, alpha * 0.8), 1.4 * unit, true)
		return
	var weak := _state == &"weak_cast"
	if _frame in [1, 2, 3]:
		var alpha := (0.32 if weak else 0.68) * (0.90 + sin(_clock * 5.2) * 0.10)
		var corner := palm + Vector2(-16.0, -4.0) * unit
		var tip := corner + Vector2(-44.0, -25.0) * unit
		var lower := corner + Vector2(-44.0, 18.0) * unit
		draw_line(corner, tip, Color(BLUE, alpha), 1.2 * unit, true)
		draw_line(tip, lower, Color(BLUE, alpha * 0.45), 1.15 * unit, true)
		draw_line(lower, corner, Color(BLUE, alpha * 0.68), 1.0 * unit, true)
		_draw_vector(tip, Vector2(-0.88, -0.4), 9.0 * unit, Color(PALE_BLUE, alpha))
		draw_circle(corner, 2.1 * unit, Color(PALE_BLUE, alpha))


func _draw_vector(point: Vector2, direction: Vector2, length: float, color: Color) -> void:
	var root := point - direction * length
	var wing := direction.orthogonal() * length * 0.38
	draw_line(point, root + wing, color, maxf(0.8, length / 7.0), true)
	draw_line(point, root - wing, color, maxf(0.8, length / 7.0), true)
