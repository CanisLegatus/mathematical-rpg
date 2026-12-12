class_name ProfessorAnimator
extends Control
## Living Woodcut painted keyframes on a shared foot anchor. Arena contact
## and release still use the existing combat clock and signals.

signal impact(state: StringName)
signal swing_releasing(state: StringName)
signal force_released(state: StringName)
signal finished(state: StringName)

const BOOK_SHEET := "res://assets/woodcut/professor/book.webp"
const CAST_SHEET := "res://assets/woodcut/professor/cast.webp"
const SUPPORT_SHEET := "res://assets/woodcut/professor/support.webp"
const IMPACT_SHEET := "res://assets/woodcut/professor/impact.webp"
const CELL := Vector2(448.0, 448.0)
const FOOT := Vector2(252.0, 416.0)
const FIT_BOX := Vector2(254.0, 405.0)
# Measured from the idle engraving, not the transparent atlas cell.
const STANDING_INK_HEIGHT := 390.0
const RELATIVE_STATURE := 1.04
const BOOK_DWELL := [0.105, 0.070, 0.125, 0.048, 0.083, 0.140, 0.095, 0.080]
const SWEEP_DWELL := [0.07, 0.14, 0.08, 0.06, 0.085, 0.13, 0.10, 0.055]
const CAST_DWELL := [0.165, 0.140, 0.180, 0.100, 0.110, 0.180, 0.110, 0.095]
const WEAK_DWELL := [0.145, 0.120, 0.155, 0.115, 0.075, 0.180, 0.110, 0.085]
const BOOK_SEQUENCE := [0, 1, 2, 2, 3, 4, 1, 0]
const CAST_SEQUENCE := [0, 1, 2, 2, 3, 7, 2, 0]
# Coordinates of the opening palm in the engraved full-extension frame.
const RELEASE_SOCKET := Vector2(-152.0, -315.0)
const PALE_BLUE := Color("#daefff")
const BLUE := Color("#5bbafc")
const GOLD := Color("#f6c883")
const FORCE_FLIGHT := 0.16
const IDLE_PERIOD := 4.8

var book_advance := 0.0
var manual_force_impact := false

var _book: Texture2D
var _cast: Texture2D
var _support: Texture2D
var _state: StringName = &"idle"
var _frame := 0
var _frame_time := 0.0
var _clock := 0.0
var _idle_clock := 0.0
var _effect_age := 2.0
var _hold := false
var _contact_hold := 0.0
var _impact_sent := false
var _has_started := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book = load(BOOK_SHEET) as Texture2D
	_cast = load(CAST_SHEET) as Texture2D
	_support = load(SUPPORT_SHEET) as Texture2D


func play(state: StringName, hold_at_windup: bool = false) -> void:
	if state not in [&"idle", &"book", &"cast", &"weak_cast", &"guard", &"hurt", &"heavy_hurt", &"dodge",
			&"absorb", &"reflect", &"charge", &"heal", &"rest", &"down", &"ward", &"sweep"]:
		state = &"idle"
	# Don't re-wind a held pose if a refreshed HUD repeats the same request.
	if state == _state and hold_at_windup and _hold:
		return
	if state == &"idle" and _state != &"idle":
		_idle_clock = 0.0
	_state = state
	_striding = false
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
		&"ward": return [0.08, 0.14, 0.21, 0.12]
		&"sweep": return SWEEP_DWELL
		&"book": return BOOK_DWELL
		&"cast": return CAST_DWELL
		&"weak_cast": return WEAK_DWELL
		&"guard": return [0.09, 0.35, 0.14]
		&"hurt": return [0.08, 0.14, 0.16]
		&"heavy_hurt": return [0.085, 0.12, 0.26, 0.17]
		&"dodge": return [0.05, 0.20, 0.12]
		&"absorb": return [0.05, 0.24, 0.15]
		&"reflect": return [0.10, 0.16, 0.15]
		&"charge": return [0.11, 0.38, 0.13]
		&"heal": return [0.08, 0.22, 0.10]
		&"rest": return [0.08, 0.25, 0.13]
		&"down": return [0.08, 0.11, 0.14, 0.09] if neutral_art != null else [0.11]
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
	if _state != &"idle" and not (_state == &"down" and _frame >= _dwell().size()):
		var dwell := _dwell()
		var frame_delta := maxf(0.0, delta - _contact_hold)
		_contact_hold = maxf(0.0, _contact_hold - delta)
		if frame_delta > 0.0 and not (_hold and _frame == 2):
			_frame_time += frame_delta
			while _frame_time >= float(dwell[_frame]):
				_frame_time -= float(dwell[_frame])
				_frame += 1
				if _frame == 2 and _state in [&"sweep", &"book"]:
					swing_releasing.emit(_state)
				if _frame == 4 and _state in [&"book", &"sweep", &"cast", &"weak_cast"]:
					_effect_age = 0.0
					if _state in [&"book", &"sweep"]:
						_send_impact()
						if _contact_hold > 0.0:
							_frame_time = 0.0
							break
					else:
						force_released.emit(_state)
				if _frame >= dwell.size():
					if _state == &"down":
						_frame = dwell.size()
						finished.emit(_state)
						break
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


static func box_for_stature(painted_height: float) -> Vector2:
	return FIT_BOX * (painted_height / STANDING_INK_HEIGHT)


func pose_unit() -> float:
	return minf(size.y / FIT_BOX.y, size.x / FIT_BOX.x)


func pose_origin() -> Vector2:
	return Vector2(size.x * 0.54, size.y * 0.965)


func release_origin() -> Vector2:
	if neutral_art != null:
		return position + pose_origin() + OutpostCombatArt.spell_socket(self, neutral_art)
	return position + pose_origin() + RELEASE_SOCKET * pose_unit()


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


var _neutral_motion: Texture2D
var _striding := false
var visible_neutral_cel := 0
var impact_cel := -1
var _impact_sheet: Texture2D

func paint_impact_cel(cel: int) -> void:
	impact_cel = cel
	if neutral_art == null and cel >= 0 and _impact_sheet == null and ResourceLoader.exists(IMPACT_SHEET):
		_impact_sheet = load(IMPACT_SHEET) as Texture2D
	queue_redraw()

var neutral_art: Texture2D:
	set(value):
		neutral_art = value
		_neutral_motion = OutpostCombatArt.motion_for(value)


func set_neutral_stride(stride: bool) -> void:
	_striding = stride and neutral_art != null


func _neutral_frame() -> int:
	if _state == &"idle" or _striding:
		return OutpostCombatArt.frame_at(&"idle", 0.0, _clock, _striding)
	if _state == &"down":
		return [15, 16, 25, 26][mini(_frame, 3)]
	# Opposing rigs play by contact time; allies are driven by Professor's
	# exposure clock. The impact event is emitted on entry to frame four.
	var clip: Array = OutpostCombatArt.CLIPS.get(_state, [])
	if clip.is_empty():
		return 0
	if _state in [&"book", &"sweep", &"cast", &"weak_cast"]:
		return [0, 3, 4, 5, 6, 7, 8, 28][_frame] if _state == &"book" else (
			[0, 3, 4, 5, 29, 7, 8, 28][_frame] if _state == &"sweep" else [0, 18, 19, 19, 20, 20, 18, 28][_frame])
	var actual := _dwell()
	var elapsed := _frame_time
	var total := 0.0
	for i in actual.size():
		total += actual[i]
		if i < _frame:
			elapsed += actual[i]
	return OutpostCombatArt.frame_at(_state, elapsed / total * float(clip[0]), _clock)


func _draw() -> void:
	if neutral_art != null:
		visible_neutral_cel = impact_cel if impact_cel >= 0 else _neutral_frame()
		var at := pose_origin() - Vector2(book_displacement(), 0)
		OutpostCombatArt.draw_actor(self, neutral_art, _neutral_motion, at, visible_neutral_cel)
		return
	var painted := HumanImpact.authored_pose(impact_cel)
	if painted >= 0 and _impact_sheet != null:
		var scale_unit := pose_unit()
		var region := Rect2(Vector2(painted * CELL.x, 0.0), CELL)
		draw_texture_rect_region(_impact_sheet, Rect2(pose_origin() - FOOT * scale_unit, CELL * scale_unit), region)
		return
	var pose := 0
	var sheet := _book
	match _state:
		&"book":
			pose = BOOK_SEQUENCE[_frame]
		&"cast", &"weak_cast":
			sheet = _cast
			pose = CAST_SEQUENCE[_frame]
		&"guard":
			pose = [1, 5, 1][_frame]
		&"hurt":
			pose = [6, 6, 1][_frame]
		&"heavy_hurt":
			if _frame == 1 or _frame == 2:
				sheet = _cast
				pose = 6 if _frame == 1 else 5
			else:
				pose = 6 if _frame == 0 else 1
		&"dodge", &"absorb", &"reflect", &"charge", &"heal", &"rest":
			if _frame == 2:
				pose = 1
			elif _state in [&"dodge", &"absorb", &"reflect"]:
				sheet = _cast
				pose = {&"dodge":6, &"absorb":5, &"reflect":4}[_state]
			else:
				sheet = _support
				pose = {&"charge":0, &"heal":1, &"rest":2}[_state]
		&"down":
			sheet = _support
			pose = 3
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
	if sheet != null:
		if _state == &"idle":
			# Two separately painted, foot-registered idle poses. The brief
			# look/grip shift is held rather than blurring engraved outlines.
			var phase := _idle_clock / IDLE_PERIOD
			pose = 1 if phase >= 0.34 and phase < 0.69 else 0
		var frame_origin := Vector2(float(posmod(pose, 4)), floorf(float(pose) / 4.0)) * CELL
		var region := Rect2(frame_origin, CELL)
		var dest := Rect2(root - FOOT * unit, CELL * unit)
		draw_texture_rect_region(sheet, dest, region, Color.WHITE, false, true)
	if _state in [&"cast", &"weak_cast", &"book"]:
		_draw_action_markers(base, unit)


static func _idle_drivers(seconds: float) -> Vector3:
	var t := fposmod(seconds, IDLE_PERIOD) / IDLE_PERIOD
	var breath := 0.5 - 0.5 * cos(TAU * t)
	var head := sin(PI * smoothstep(0.23, 0.89, t))
	var grip := sin(PI * smoothstep(0.39, 0.91, t))
	return Vector3(breath, head * head, grip * grip)


# Legacy idle motion sampler kept for the pinned-foot regression contract.
# The production animator now uses registered hand-drawn key poses instead.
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
