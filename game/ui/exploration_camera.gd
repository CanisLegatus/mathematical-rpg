class_name ExplorationCamera
extends Camera2D
## Camera controls are in viewport pixels; emitted taps are in dungeon world pixels.
signal world_tapped(world_pixel: Vector2)
signal manipulated

const TAP_SLOP := 8.0
const DEAD_ZONE_FRACTION := 0.32
const FOLLOW_RESPONSE := 7.0
const MIN_ZOOM := 0.72
const MAX_ZOOM := 2.43
const AUTO_MAX_ZOOM := 1.8
const WHEEL_ZOOM := 1.12
const MAP_MARGIN := 24.0
const MANUAL_GRACE_MS := 780

var _map_rect := Rect2()
var _last_player := Vector2.ZERO
var _follow_target := Vector2.ZERO
var _follow_velocity := Vector2.ZERO
var _raster := 1.0
var _default_zoom := 1.0
var _chosen_zoom := false
var _manual_until_ms := 0
var _following := false
var _mouse_button := MOUSE_BUTTON_NONE
var _mouse_origin := Vector2.ZERO
var _mouse_previous := Vector2.ZERO
var _mouse_panning := false
var _touches: Dictionary[int, Vector2] = {}
var _touch_origin := Vector2.ZERO
var _touch_panning := false
var _touch_gesture := false
var _standoff_motion: Tween
var _standoff_zoom := Vector2.ZERO


func _ready() -> void:
	position_smoothing_enabled = false
	make_current()


func set_raster_scale(value: float) -> void:
	var next := maxf(1.0, value)
	zoom *= next / _raster
	_raster = next
	force_update_scroll()


func exploration_zoom(before_overlay: Vector2) -> Vector2:
	return before_overlay if _chosen_zoom else Vector2.ONE * (_default_zoom * _raster)


func set_default_zoom(value: float) -> void:
	var next := clampf(value, MIN_ZOOM, AUTO_MAX_ZOOM)
	if is_equal_approx(next, _default_zoom):
		return
	_default_zoom = next
	if not _chosen_zoom:
		zoom = Vector2.ONE * (_default_zoom * _raster)
		_set_center(global_position)


func reset_to(player_world: Vector2, map_rect: Rect2, preserve_zoom := true) -> void:
	_chosen_zoom = preserve_zoom and _chosen_zoom
	_map_rect = map_rect
	_last_player = player_world
	_manual_until_ms = 0
	_following = false
	_mouse_button = MOUSE_BUTTON_NONE
	_touches.clear()
	_touch_gesture = false
	_follow_velocity = Vector2.ZERO
	if not _chosen_zoom:
		zoom = Vector2.ONE * (_default_zoom * _raster)
	_set_center(player_world)


func cancel_pointer() -> void:
	_touches.clear()
	_touch_gesture = false
	_touch_panning = false
	_mouse_button = MOUSE_BUTTON_NONE
	_mouse_panning = false


func track_player(player_world: Vector2) -> void:
	if _standoff_zoom != Vector2.ZERO:
		_last_player = player_world
		return
	if _last_player.is_equal_approx(player_world):
		return
	var travel := player_world - _last_player
	_last_player = player_world
	if _mouse_panning_and_held() or not _touches.is_empty() or Time.get_ticks_msec() < _manual_until_ms:
		return
	var projected := player_world + travel.limit_length(32.0) * 0.26
	var from_center := (projected - global_position).abs() * zoom
	var dead_zone := _viewport_size() * DEAD_ZONE_FRACTION
	if _following or from_center.x > dead_zone.x or from_center.y > dead_zone.y:
		_follow_target = _bounded_center(player_world)
		_following = true


func follow_knockback(spot: Vector2, response: float) -> void:
	# Ride the flight while respecting both the map bounds and the manual
	# zoom. Regular dead-zone following resumes after the cinematic.
	_last_player = spot
	_following = false
	_follow_velocity = Vector2.ZERO
	_manual_until_ms = 0
	_set_center(global_position.lerp(spot, clampf(response, 0.0, 1.0)))


func begin_standoff(spot: Vector2) -> void:
	cancel_pointer()
	_following = false
	_follow_velocity = Vector2.ZERO
	if _standoff_motion != null and _standoff_motion.is_running():
		_standoff_motion.kill()
	if _standoff_zoom == Vector2.ZERO:
		_standoff_zoom = zoom
	var initial := zoom
	var from := global_position
	var lens := Vector2.ONE * minf(AUTO_MAX_ZOOM * _raster, maxf(1.56 * _raster, zoom.x * 1.16))
	_standoff_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_standoff_motion.tween_method(func(t: float) -> void:
		zoom = initial.lerp(lens, t)
		_set_center(from.lerp(spot, t))
	, 0.0, 1.0, 0.40)


func end_standoff(spot: Vector2, animated: bool) -> void:
	if _standoff_zoom == Vector2.ZERO:
		return
	if _standoff_motion != null and _standoff_motion.is_running():
		_standoff_motion.kill()
	var target_zoom := _standoff_zoom
	_standoff_zoom = Vector2.ZERO
	_last_player = spot
	if not animated:
		zoom = target_zoom
		_set_center(spot)
		return
	var initial := zoom
	var from := global_position
	_standoff_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_standoff_motion.tween_method(func(t: float) -> void:
		zoom = initial.lerp(target_zoom, t)
		_set_center(from.lerp(spot, t))
	, 0.0, 1.0, 0.33)


func world_from_viewport(viewport_pixel: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * viewport_pixel


func handle_pointer(event: InputEvent, viewport_pixel: Vector2) -> bool:
	# Godot can emit a second mouse event for each finger event and vice versa.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if event is InputEventScreenTouch:
		_handle_touch_button(event, viewport_pixel)
		return true
	if event is InputEventScreenDrag:
		return _handle_touch_drag(event.index, viewport_pixel)
	if event is InputEventMouseButton:
		return _handle_mouse_button(event, viewport_pixel)
	if event is InputEventMouseMotion and _mouse_button != MOUSE_BUTTON_NONE:
		_handle_mouse_drag(viewport_pixel)
		return true
	if event is InputEventMagnifyGesture:
		_zoom_around(viewport_pixel, viewport_pixel, zoom.x * event.factor)
		return true
	if event is InputEventPanGesture:
		_pan(event.delta * 30.0 * _raster)
		return true
	return false


func _process(delta: float) -> void:
	if not _following:
		return
	var offset := global_position - _follow_target
	var drift := (_follow_velocity + offset * FOLLOW_RESPONSE) * delta
	var decay := exp(-FOLLOW_RESPONSE * delta)
	var next_center := _follow_target + (offset + drift) * decay
	_follow_velocity = (_follow_velocity - drift * FOLLOW_RESPONSE) * decay
	if next_center.distance_squared_to(_follow_target) < 0.04 and _follow_velocity.length_squared() < 1.0:
		next_center = _follow_target
		_follow_velocity = Vector2.ZERO
		_following = false
	_set_center(next_center)


func _viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _bounded_center(wanted: Vector2) -> Vector2:
	if not _map_rect.has_area():
		return wanted
	var bounds := _map_rect.grow(MAP_MARGIN)
	var half_frame := _viewport_size() / (2.0 * zoom)
	var low := bounds.position + half_frame
	var high := bounds.end - half_frame
	return Vector2(
		clampf(wanted.x, low.x, high.x) if low.x < high.x else bounds.get_center().x,
		clampf(wanted.y, low.y, high.y) if low.y < high.y else bounds.get_center().y
	)


func _set_center(wanted: Vector2) -> void:
	global_position = _bounded_center(wanted)
	force_update_scroll()


func _pan(screen_delta: Vector2) -> void:
	manipulated.emit()
	_following = false
	_follow_velocity = Vector2.ZERO
	_manual_until_ms = Time.get_ticks_msec() + MANUAL_GRACE_MS
	_set_center(global_position - screen_delta / zoom)


func _zoom_around(previous_pixel: Vector2, pixel: Vector2, wanted_zoom: float) -> void:
	manipulated.emit()
	_following = false
	_follow_velocity = Vector2.ZERO
	_manual_until_ms = Time.get_ticks_msec() + MANUAL_GRACE_MS
	var anchor := world_from_viewport(previous_pixel)
	var next := clampf(wanted_zoom, MIN_ZOOM * _raster, MAX_ZOOM * _raster)
	_chosen_zoom = _chosen_zoom or not is_equal_approx(next, zoom.x)
	zoom = Vector2.ONE * next
	_set_center(anchor - (pixel - _viewport_size() * 0.5) / zoom)


func _mouse_panning_and_held() -> bool:
	return _mouse_button != MOUSE_BUTTON_NONE and _mouse_panning


func _handle_mouse_button(event: InputEventMouseButton, pixel: Vector2) -> bool:
	if not _touches.is_empty():
		return false
	var button := event.button_index
	if button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN:
		if event.pressed:
			_mouse_panning = _mouse_button != MOUSE_BUTTON_NONE
			var factor := event.factor if event.factor > 0.0 else 1.0
			var direction := 1.0 if button == MOUSE_BUTTON_WHEEL_UP else -1.0
			_zoom_around(pixel, pixel, zoom.x * pow(WHEEL_ZOOM, factor * direction))
		return true
	if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_MIDDLE and button != MOUSE_BUTTON_RIGHT:
		return false
	if event.pressed:
		if _mouse_button == MOUSE_BUTTON_NONE:
			_mouse_button = button
			_mouse_origin = pixel
			_mouse_previous = pixel
			_mouse_panning = button != MOUSE_BUTTON_LEFT
			if _mouse_panning:
				_following = false
		return true
	if _mouse_button == button:
		var tapped := button == MOUSE_BUTTON_LEFT and not _mouse_panning and not event.canceled
		_mouse_button = MOUSE_BUTTON_NONE
		if tapped and pixel.distance_to(_mouse_origin) <= TAP_SLOP * _raster:
			world_tapped.emit(world_from_viewport(pixel))
	return true


func _handle_mouse_drag(pixel: Vector2) -> void:
	if not _mouse_panning:
		if pixel.distance_to(_mouse_origin) <= TAP_SLOP * _raster:
			return
		_mouse_panning = true
	_pan(pixel - _mouse_previous)
	_mouse_previous = pixel


func _handle_touch_button(event: InputEventScreenTouch, pixel: Vector2) -> void:
	if event.pressed and not event.canceled:
		if _touches.is_empty():
			_touch_origin = pixel
			_touch_panning = false
			_touch_gesture = false
			_mouse_button = MOUSE_BUTTON_NONE
		_touches[event.index] = pixel
		if _touches.size() > 1:
			_touch_gesture = true
			_touch_panning = true
			_following = false
		return
	if not _touches.has(event.index):
		return
	var tapped := _touches.size() == 1 and not _touch_gesture and not event.canceled
	_touches.erase(event.index)
	if tapped and pixel.distance_to(_touch_origin) <= TAP_SLOP * _raster:
		world_tapped.emit(world_from_viewport(pixel))


func _handle_touch_drag(index: int, pixel: Vector2) -> bool:
	if not _touches.has(index):
		return false
	var previous := _touches[index]
	if _touches.size() == 1:
		_touches[index] = pixel
		if not _touch_gesture and pixel.distance_to(_touch_origin) <= TAP_SLOP * _raster:
			return true
		_touch_gesture = true
		_pan(pixel - (previous if _touch_panning else _touch_origin))
		_touch_panning = true
		return true
	var ids: Array[int] = _touches.keys()
	ids.sort()
	var a := _touches[ids[0]]
	var b := _touches[ids[1]]
	_touches[index] = pixel
	if index != ids[0] and index != ids[1]:
		return true
	var next_a := _touches[ids[0]]
	var next_b := _touches[ids[1]]
	var distance := a.distance_to(b)
	var next_distance := next_a.distance_to(next_b)
	var ratio := next_distance / distance if distance > 1.0 else 1.0
	_zoom_around((a + b) * 0.5, (next_a + next_b) * 0.5, zoom.x * ratio)
	_touch_panning = true
	return true
