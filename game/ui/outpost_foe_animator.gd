class_name OutpostFoeAnimator
extends ShieldSkeletonAnimator
## Drawn, registered cels. Movement, cel exposure, hit-stop and physical
## effects have separate clocks, so a change of playback speed never moves HP.

const CLIPS := {
	&"bite": [0.23, 0.095], &"arm_throw": [0.49, 0.22], &"arm_collect": [0.48, 0.23],
	&"palm": [0.55, 0.29], &"sweep": [0.62, 0.31], &"grab": [0.55, 0.28],
	&"slam": [0.73, 0.37], &"break_grab": [0.37, 0.16],
	&"cast": [0.47, 0.23], &"dark_heal": [0.56, 0.28], &"raise_prepare": [0.56, 0.28],
	&"raise": [0.75, 0.35], &"hurt": [0.34, 0.10], &"down": [0.65, 0.30],
	&"reflect": [0.34, 0.15], &"absorb": [0.41, 0.17], &"stagger": [0.35, 0.15],
}

var kind := 0
var _catalog: Dictionary[String, Texture2D] = {}
var _visible_frame := "idle"
var _defeated := false
var _watchful := false
var _shake_offset := Vector2.ZERO
var _bone_clock := -1.0
var _bone_direction := Vector2.RIGHT
var _bone_returns := false
var _bone_motes := PackedVector2Array()
var _parted_arm := false


func configure(actor_kind: int) -> void:
	kind = actor_kind
	_catalog.clear()
	for name in ["idle", "anticipate", "strike", "recover", "hit", "cast", "idle2"]:
		var art := OutpostFoeArt.texture(kind, name)
		if art != null:
			_catalog[name] = art
	reset()


func reset() -> void:
	_defeated = false
	_watchful = false
	_bone_clock = -1.0
	_parted_arm = false
	_visible_frame = "idle"
	_shake_offset = Vector2.ZERO
	super.reset()


func play(state: StringName, hold_at_windup: bool = false) -> void:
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


func body_contact() -> Vector2:
	if kind == 0:
		return super.body_contact()
	return pose_origin() + Vector2(-size.x * 0.10, -size.y * (0.32 if kind == 1 else 0.52))


func shatter(direction: Vector2, survives: bool) -> void:
	if kind == 0:
		super.shatter(direction, survives)
		return
	_bone_clock = 0.0
	_bone_direction = direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	_bone_returns = survives
	_bone_motes = PackedVector2Array()
	for i in range(12):
		_bone_motes.append(Vector2(19.0 + float(posmod(i * 19, 75)), -40.0 - float(posmod(i * 13, 61))))
	_state = &"idle"
	queue_redraw()


func _process(delta: float) -> void:
	if kind == 0:
		super._process(delta)
		return
	if not is_visible_in_tree():
		return
	if _bone_clock >= 0.0:
		var old := _bone_clock
		_bone_clock += delta
		if old < 0.28 and _bone_clock >= 0.28:
			wall_impact.emit(position + body_contact() + _bone_direction * size.x * 0.42, _bone_direction)
		if _bone_returns and old < 0.51 and _bone_clock >= 0.51:
			reassembly_started.emit()
		if _bone_clock >= (1.18 if _bone_returns else 0.82):
			_bone_clock = -1.0
			_defeated = not _bone_returns
			shatter_finished.emit()
		queue_redraw()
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
	if _state in [&"down", &"hurt", &"stagger", &"break_grab"]:
		return "hit" if _time < float(clip[0]) * 0.72 else "recover"
	if _time < float(clip[1]) * 0.75:
		return "anticipate"
	if _time < float(clip[1]) + (0.20 if kind == 4 else 0.105):
		return "cast" if _state in [&"cast", &"dark_heal", &"raise", &"raise_prepare", &"reflect", &"absorb"] else "strike"
	return "recover"


func _draw() -> void:
	if kind == 0:
		super._draw()
		return
	var idle: Texture2D = _catalog.get("idle")
	if idle == null:
		super._draw()
		return
	if _bone_clock >= 0.0:
		_draw_fracture(idle)
		return
	if _defeated:
		return
	_visible_frame = _choose_frame()
	var art: Texture2D = _catalog.get(_visible_frame, idle)
	var rect := _paint_rect(art)
	var shadow := PackedVector2Array()
	for i in range(24):
		var t := TAU * float(i) / 24.0
		shadow.append(pose_origin() + Vector2(cos(t) * rect.size.x * 0.34, sin(t) * rect.size.y * 0.035))
	draw_colored_polygon(shadow, Color(0.04, 0.021, 0.015, 0.52))
	if _state == &"down":
		var fade := smoothstep(0.20, 0.65, _time)
		draw_set_transform(pose_origin(), (0.72 if kind != 4 else 0.40) * fade)
		draw_texture_rect(art, Rect2(rect.position - pose_origin(), rect.size), false, Color(1, 1, 1, 1.0 - fade))
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture_rect(art, rect, false)


func _draw_fracture(art: Texture2D) -> void:
	var target := _paint_rect(art)
	for i in range(12):
		var at := Vector2(i % 3, floori(float(i) / 3.0))
		var src := Rect2(at * art.get_size() / Vector2(3, 4), art.get_size() / Vector2(3, 4))
		var chunk := target.size / Vector2(3, 4)
		var home := target.position + (at + Vector2(0.5, 0.5)) * chunk
		var t := minf(_bone_clock, 0.50)
		var displace := Vector2(_bone_direction.x * _bone_motes[i].x * t,
			_bone_motes[i].y * t + 205.0 * t * t)
		if _bone_clock > 0.30:
			displace.x *= 1.0 - smoothstep(0.30, 0.55, _bone_clock) * 0.26
		var back := smoothstep(0.52 + float(i % 4) * 0.04, 1.16, _bone_clock) if _bone_returns else 0.0
		var angle := sin(float(i) * 3.53) * t * 5.2 * (1.0 - back)
		draw_set_transform(home + displace * (1.0 - back), angle)
		var alpha := 1.0 if _bone_returns else 1.0 - smoothstep(0.55, 0.83, _bone_clock)
		draw_texture_rect_region(art, Rect2(-chunk / 2.0, chunk), src, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)
