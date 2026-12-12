class_name OutpostFoeAnimator
extends ShieldSkeletonAnimator
## Drawn, registered cels. Movement, cel exposure, hit-stop and physical
## effects have separate clocks, so a change of playback speed never moves HP.

const CLIPS := {
	&"bite": [0.23, 0.095], &"arm_throw": [0.49, 0.22], &"arm_collect": [0.48, 0.23],
	&"palm": [0.55, 0.29], &"sweep": [0.62, 0.31], &"grab": [0.55, 0.28],
	&"slam": [0.73, 0.37], &"break_grab": [0.37, 0.16],
	&"cast": [0.47, 0.23], &"dark_heal": [0.56, 0.28], &"raise_prepare": [0.56, 0.28],
	&"raise": [0.75, 0.35], &"hurt": [0.34, 0.10], &"heavy_hurt": [0.92, 0.10], &"down": [0.65, 0.30],
	&"reflect": [0.34, 0.15], &"absorb": [0.41, 0.17], &"stagger": [0.35, 0.15],
}

# Sprite atlas order: skull, jaw, ribs, pelvis, humeri, forearms, hands,
# femurs, shins/feet, accessory, robe. Coordinates are registered in the
# 512px idle frame; widths/heights are maxima anchored to the body, not
# screen-space chunks cut from a rectangular grid over the character.
const OUTPOST_BONE_SIZE := 16
const BONE_ATLAS_COLUMNS := 4
const OSSUARY_ORDER := [15, 14, 11, 13, 10, 12, 3, 5, 7, 9, 2, 4, 6, 8, 0, 1]
const JESTER_BIND := [
	Vector4(253, 130, 199, 144), Vector4(215, 146, 65, 34),
	Vector4(239, 211, 85, 86), Vector4(221, 280, 69, 54),
	Vector4(178, 226, 53, 65), Vector4(284, 236, 51, 65),
	Vector4(151, 277, 57, 78), Vector4(290, 279, 57, 68),
	Vector4(121, 334, 57, 62), Vector4(291, 328, 51, 64),
	Vector4(182, 328, 49, 80), Vector4(252, 335, 54, 80),
	Vector4(149, 417, 102, 135), Vector4(270, 421, 111, 130),
	Vector4(315, 277, 180, 246), Vector4(225, 254, 113, 150),
]
const PRIEST_BIND := [
	Vector4(285, 105, 72, 59), Vector4(271, 121, 40, 35),
	Vector4(291, 205, 87, 100), Vector4(284, 311, 70, 56),
	Vector4(222, 198, 71, 66), Vector4(342, 220, 54, 90),
	Vector4(177, 175, 70, 72), Vector4(357, 270, 63, 81),
	Vector4(142, 147, 45, 80), Vector4(377, 321, 46, 83),
	Vector4(259, 344, 60, 89), Vector4(316, 349, 57, 93),
	Vector4(239, 420, 72, 124), Vector4(335, 420, 68, 127),
	Vector4(291, 99, 153, 141), Vector4(265, 300, 240, 368),
]
const JESTER_ANGLES := [0.0, 0.0, 0.12, -0.07, 0.36, -0.21, 0.43, -0.05, 0.19, -0.1, 0.30, -0.33, 0.18, -0.08, 0.04, 0.03]
const PRIEST_ANGLES := [0.0, -0.10, 0.06, 0.0, 1.10, -0.31, 1.24, -0.42, 0.0, -0.23, 0.09, -0.12, 0.05, -0.10, 0.0, 0.0]
const ASSEMBLY_WINDOWS := [
	Vector2(0.94, 1.41), Vector2(1.00, 1.42), Vector2(0.37, 0.90), Vector2(0.25, 0.72),
	Vector2(0.59, 1.02), Vector2(0.63, 1.04), Vector2(0.70, 1.08), Vector2(0.71, 1.09),
	Vector2(0.78, 1.19), Vector2(0.80, 1.23), Vector2(0.11, 0.66), Vector2(0.13, 0.69),
	Vector2(0.01, 0.46), Vector2(0.07, 0.53), Vector2(0.94, 1.44), Vector2(0.72, 1.16),
]

# Cached once per species even when a group has several copies.
static var _bone_atlas_cache: Dictionary[int, Dictionary] = {}

var kind := 0
var _catalog: Dictionary[String, Texture2D] = {}
var _visible_frame := "idle"
var _defeated := false
var _watchful := false
var _shake_offset := Vector2.ZERO
var _bone_atlas: Texture2D
var _bone_regions: Array[Rect2] = []
var _bone_paints: Array[Vector2] = []
var _reaction_lift := 0.0
var _reaction_angle := 0.0
var _parted_arm := false


func configure(actor_kind: int) -> void:
	kind = actor_kind
	_catalog.clear()
	for name in ["idle", "anticipate", "strike", "recover", "hit", "cast", "idle2", "heavy_hit"]:
		var art := OutpostFoeArt.texture(kind, name)
		if art != null:
			_catalog[name] = art
	_load_bone_atlas()
	reset()


func reset() -> void:
	impact_cel = -1
	_defeated = false
	_watchful = false
	_parted_arm = false
	_visible_frame = "idle"
	_shake_offset = Vector2.ZERO
	reaction_air(0.0, 0.0)
	super.reset()


func play(state: StringName, hold_at_windup: bool = false) -> void:
	if neutral_art != null:
		_state = state if OutpostCombatArt.CLIPS.has(state) or state == &"brace" else &"idle"
		_time = 0.0
		_sent = false
		_swing_sent = false
		_pause = 0.0
		_blocked = hold_at_windup
		_striding = false
		queue_redraw()
		return
	if kind == 0:
		super.play(state, hold_at_windup)
		return
	if state not in [&"down", &"hurt", &"stagger"] and _defeated:
		return
	_state = state
	_time = 0.0
	_sent = false
	_pause = 0.0
	_blocked = hold_at_windup
	_watchful = state == &"brace"
	if state == &"arm_collect":
		_parted_arm = false
	queue_redraw()


# Heavy rat motion shifts only the painted body; its floor shadow does
# not float or rotate. Grounded reactions pass a lift of zero.
func reaction_air(lift: float, angle: float) -> void:
	_reaction_lift = lift
	_reaction_angle = angle
	queue_redraw()


func body_contact() -> Vector2:
	if kind == 0:
		return super.body_contact()
	return pose_origin() + Vector2(-size.x * 0.10, -size.y * (0.32 if kind == 1 else 0.52) - _reaction_lift)


func _load_bone_atlas() -> void:
	_bone_atlas = null
	_bone_regions = []
	_bone_paints = []
	if kind not in [EnemyProfile.Kind.JESTER, EnemyProfile.Kind.PRIEST]:
		return
	if _bone_atlas_cache.has(kind):
		var cached: Dictionary = _bone_atlas_cache[kind]
		_bone_atlas = cached["art"]
		_bone_regions = cached["regions"]
		_bone_paints = cached["paints"]
		return
	var path := "res://assets/woodcut/outpost/%s/bones.webp" % OutpostFoeArt.key(kind)
	var atlas := load(path) as Texture2D if ResourceLoader.exists(path) else null
	if atlas == null:
		return
	var source := atlas.get_image()
	var box := source.get_size() / BONE_ATLAS_COLUMNS
	var homes := PRIEST_BIND if kind == EnemyProfile.Kind.PRIEST else JESTER_BIND
	for i in range(OUTPOST_BONE_SIZE):
		@warning_ignore("integer_division")
		var slot := Vector2i(i % BONE_ATLAS_COLUMNS, i / BONE_ATLAS_COLUMNS) * box
		var used := source.get_region(Rect2i(slot, box)).get_used_rect()
		if not used.has_area():
			_bone_regions = []
			_bone_paints = []
			return
		used.position += slot
		_bone_regions.append(Rect2(used))
		var home: Vector4 = homes[i]
		var extent := Vector2(used.size)
		var fit := minf(home.z / extent.x, home.w / extent.y)
		_bone_paints.append(extent * fit)
	_bone_atlas = atlas
	_bone_atlas_cache[kind] = {"art": atlas, "regions": _bone_regions, "paints": _bone_paints}


func _fracture_part_count() -> int:
	return _bone_regions.size() if _bone_atlas != null else super._fracture_part_count()


func _part_pose(i: int) -> Vector3:
	if _bone_atlas == null:
		return super._part_pose(i)
	var homes := PRIEST_BIND if kind == EnemyProfile.Kind.PRIEST else JESTER_BIND
	var angles := PRIEST_ANGLES if kind == EnemyProfile.Kind.PRIEST else JESTER_ANGLES
	var h: Vector4 = homes[i]
	var paint := _paint_rect(_catalog["idle"])
	var point := (paint.position + Vector2(h.x, h.y) * paint.size / 512.0 - pose_origin()) / pose_unit()
	return Vector3(point.x, point.y, angles[i])


func _sprite_size(i: int) -> Vector2:
	if _bone_atlas == null:
		return super._sprite_size(i)
	return _bone_paints[i] * (_paint_rect(_catalog["idle"]).size / 512.0) / pose_unit()


func shatter(direction: Vector2, survives: bool) -> void:
	if kind == EnemyProfile.Kind.SHIELD or _bone_atlas != null:
		super.shatter(direction, survives)
		return
	# Non-skeletal rigs normally use recoil; don't suspend combat if an
	# optional art pack is missing or a profile calls this unexpectedly.
	play(&"hurt" if survives else &"down")
	shatter_finished.emit.call_deferred()


func _process_neutral(delta: float) -> void:
	if not is_visible_in_tree() or not _alive:
		return
	_clock = fposmod(_clock + delta, 40.0)
	if OutpostCombatArt.CLIPS.has(_state) and not _defeated:
		var clip: Array = OutpostCombatArt.CLIPS[_state]
		var step := maxf(0.0, delta - _pause)
		_pause = maxf(0.0, _pause - delta)
		if not (_blocked and _time >= 0.17):
			_time += step
		var contact: float = clip[1]
		if contact > 0.0:
			_release_swing(contact)
		if not _sent and contact >= 0.0 and _time >= contact:
			_sent = true
			if _state in [&"cast", &"weak_cast"]:
				force_released.emit(_state)
			impact.emit(_state)
			if _pause > 0.0:
				queue_redraw()
				return
		if _time >= float(clip[0]):
			var completed := _state
			_defeated = completed == &"down"
			if not _defeated:
				_state = &"brace" if completed == &"blockade" else &"idle"
				_time = 0.0
			finished.emit(completed)
	queue_redraw()


func _process(delta: float) -> void:
	if neutral_art != null:
		_process_neutral(delta)
		return
	if kind == EnemyProfile.Kind.SHIELD or _breaking:
		super._process(delta)
		return
	if not is_visible_in_tree() or not _alive:
		return
	if _defeated:
		return
	if CLIPS.has(_state):
		var clip: Array = CLIPS[_state]
		var step := maxf(0.0, delta - _pause)
		_pause = maxf(0.0, _pause - delta)
		if not (_blocked and _time >= float(clip[1]) * 0.70):
			_time += step
		if not _sent and _time >= float(clip[1]):
			_sent = true
			if _state in [&"cast", &"dark_heal", &"raise", &"arm_throw"]:
				force_released.emit(_state)
			impact.emit(_state)
		if _time >= float(clip[0]):
			var completed := _state
			_defeated = completed == &"down"
			_parted_arm = _parted_arm or completed == &"arm_throw"
			_state = &"brace" if completed == &"raise_prepare" or completed == &"grab" else &"idle"
			_watchful = _state == &"brace"
			_time = 0.0
			finished.emit(completed)
	_clock = fposmod(_clock + delta, 40.0)
	queue_redraw()


func _paint_rect(art: Texture2D) -> Rect2:
	var raw := art.get_size()
	var factor := minf(size.x * 1.17 / raw.x, size.y / raw.y)
	var drawn := raw * factor
	return Rect2(pose_origin() - Vector2(drawn.x * 0.5, drawn.y * 0.94), drawn)


func _choose_frame() -> String:
	if not CLIPS.has(_state):
		if _watchful:
			return "anticipate"
		if _parted_arm:
			return "recover"
		return "idle2" if _catalog.has("idle2") and fposmod(_clock, 2.8) > 1.6 else "idle"
	var clip: Array = CLIPS[_state]
	if _state == &"heavy_hurt":
		if _catalog.has("heavy_hit"):
			return "hit" if _time < 0.07 else ("heavy_hit" if _time < 0.78 else "recover")
		return "hit" if _time < 0.61 else "recover"
	if _state in [&"down", &"hurt", &"stagger", &"break_grab"]:
		return "hit" if _time < float(clip[0]) * 0.72 else "recover"
	if _time < float(clip[1]) * 0.75:
		return "anticipate"
	if _time < float(clip[1]) + (0.20 if kind == 4 else 0.105):
		return "cast" if _state in [&"cast", &"dark_heal", &"raise", &"raise_prepare", &"reflect", &"absorb"] else "strike"
	return "recover"


var _neutral_motion: Texture2D
var _striding := false
var visible_neutral_cel := 0
var impact_cel := -1

func paint_impact_cel(cel: int) -> void:
	impact_cel = cel
	queue_redraw()

var neutral_art: Texture2D:
	set(value):
		neutral_art = value
		_neutral_motion = OutpostCombatArt.motion_for(value)


func set_neutral_stride(stride: bool) -> void:
	_striding = stride and neutral_art != null


func _draw() -> void:
	if neutral_art != null:
		visible_neutral_cel = impact_cel if impact_cel >= 0 else OutpostCombatArt.frame_at(_state, _time, _clock, _striding)
		var feet := pose_origin() + Vector2.RIGHT * _root_pose().x * pose_unit()
		OutpostCombatArt.draw_actor(self, neutral_art, _neutral_motion, feet, visible_neutral_cel)
		return
	if kind == 0:
		super._draw()
		return
	var idle: Texture2D = _catalog.get("idle")
	if idle == null:
		super._draw()
		return
	if _bone_atlas != null and (_breaking or not _alive):
		_draw_fracture(idle)
		return
	if _defeated or not _alive:
		return
	_visible_frame = _choose_frame()
	var art: Texture2D = _catalog.get(_visible_frame, idle)
	var rect := _paint_rect(art)
	var shadow := PackedVector2Array()
	var shadow_scale := 1.0 / (1.0 + _reaction_lift * 0.008)
	for i in range(24):
		var t := TAU * float(i) / 24.0
		shadow.append(pose_origin() + Vector2(cos(t) * rect.size.x * 0.34, sin(t) * rect.size.y * 0.035) * shadow_scale)
	draw_colored_polygon(shadow, Color(0.04, 0.021, 0.015, 0.52 * shadow_scale))
	if _state == &"down":
		var fade := smoothstep(0.20, 0.65, _time)
		draw_set_transform(pose_origin(), (0.72 if kind != 4 else 0.40) * fade)
		draw_texture_rect(art, Rect2(rect.position - pose_origin(), rect.size), false, Color(1, 1, 1, 1.0 - fade))
		draw_set_transform(Vector2.ZERO)
	else:
		var center := pose_origin() + Vector2.UP * rect.size.y * (0.33 if kind == EnemyProfile.Kind.RAT else 0.0)
		draw_set_transform(center + Vector2.UP * _reaction_lift, _reaction_angle)
		draw_texture_rect(art, Rect2(rect.position - center, rect.size), false)
		draw_set_transform(Vector2.ZERO)


func _join_progress(i: int) -> float:
	if _bone_atlas == null:
		return super._join_progress(i)
	var window: Vector2 = ASSEMBLY_WINDOWS[i]
	return smoothstep(window.x, window.y, _fracture_time - FALL_TIME) if _returns else 0.0


func _draw_fracture(idle: Texture2D) -> void:
	var unit := pose_unit()
	var origin := pose_origin()
	var assembled := _returns and _breaking
	var blend := smoothstep(FALL_TIME + 1.31, FALL_TIME + RETURN_TIME, _fracture_time) if assembled else 0.0
	for i: int in OSSUARY_ORDER:
		if i >= _fragments.size():
			continue
		var f: Fragment = _fragments[i]
		var h := _part_pose(i)
		var home := Vector2(h.x, h.y)
		var progress := _join_progress(i) if assembled else 0.0
		var at := f.pos.lerp(home, progress)
		at.y -= sin(progress * PI) * (18.0 + float(i % 5) * 7.0)
		var offset := origin + at * unit
		if progress > 0.0 and progress < 1.0:
			draw_set_transform(Vector2.ZERO)
			draw_line(offset, origin + f.pos.lerp(home, maxf(0.0, progress - 0.12)) * unit,
				Color(BONE_GLOW, 0.34 * sin(PI * progress)), maxf(1.0, 2.8 * unit), true)
		var extent := _sprite_size(i) * unit
		draw_set_transform(offset, lerp_angle(f.angle, h.z, progress))
		draw_texture_rect_region(_bone_atlas, Rect2(-extent * 0.5, extent), _bone_regions[i], Color(1, 1, 1, 1.0 - blend))
	draw_set_transform(Vector2.ZERO)
	if blend > 0.0:
		draw_texture_rect(idle, _paint_rect(idle), false, Color(1, 1, 1, blend))
