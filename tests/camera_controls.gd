extends SceneTree

var _failures := 0
var _taps: Array[Vector2] = []
var _camera: ExplorationCamera
const SIZE := Vector2i(384, 416)
const CENTER := Vector2(SIZE) * 0.5
const START := Vector2(1024, 1024)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	root.add_child(vp)
	_camera = ExplorationCamera.new()
	vp.add_child(_camera)
	_camera.world_tapped.connect(func(p: Vector2) -> void: _taps.append(p))
	await process_frame
	_reset()
	_check(_camera.world_from_viewport(CENTER).is_equal_approx(START), "viewport midpoint maps to camera world center")
	_camera.track_player(START + Vector2(64, 0))
	_camera._process(0.1)
	_check(_camera.global_position.is_equal_approx(START), "hero moves freely inside the dead zone")
	_camera.track_player(START + Vector2(130, 0))
	_check(_camera.global_position.is_equal_approx(START), "edge follow does not jump")
	_camera._process(0.05)
	_check(_camera.global_position.x > START.x and _camera.global_position.x < START.x + 130.0, "edge follow eases toward hero")

	_reset()
	_touch(0, CENTER, true)
	_touch(0, CENTER, false)
	_check(_taps.size() == 1 and _taps[0].is_equal_approx(START), "single finger tap resolves to world")
	_touch(0, CENTER, true)
	_drag_touch(0, CENTER + Vector2(35, 10))
	_touch(0, CENTER + Vector2(35, 10), false)
	_check(_taps.size() == 1, "one finger pan never emits a tap")
	var panned := START - Vector2(35, 10)
	_check(_camera.global_position.is_equal_approx(panned), "pan moves the camera opposite the finger")
	_camera.track_player(START)
	_camera._process(0.2)
	_check(_camera.global_position.is_equal_approx(panned), "redraw of a stationary hero does not undo manual pan")

	_reset()
	_touch(0, CENTER - Vector2(40, 0), true)
	_touch(1, CENTER + Vector2(40, 0), true)
	_drag_touch(0, CENTER - Vector2(60, 0))
	_check(_camera.zoom.x > 1.0, "pinch out zooms in")
	_check(_camera.world_from_viewport(CENTER - Vector2(10, 0)).is_equal_approx(START), "pinch preserves world position under moving midpoint")
	_touch(1, CENTER + Vector2(40, 0), false)
	var pinch_center := _camera.global_position
	_drag_touch(0, CENTER - Vector2(70, 0))
	_check(is_equal_approx(_camera.global_position.x, pinch_center.x + 10.0 / _camera.zoom.x), "one finger continues panning after pinch without jumping")
	_touch(0, CENTER - Vector2(70, 0), false)
	_check(_taps.size() == 1, "pinch sequence never emits a tap")

	_reset()
	_touch(0, CENTER - Vector2(40, 0), true)
	_touch(1, CENTER + Vector2(40, 0), true)
	_touch(0, CENTER - Vector2(40, 0), false)
	_drag_touch(1, CENTER + Vector2(45, 0))
	_touch(1, CENTER + Vector2(45, 0), false)
	_check(_camera.global_position.is_equal_approx(START - Vector2(5, 0)), "losing the original contact does not jump to its origin")
	_check(_taps.size() == 1, "two-finger contact without zoom is not a tap")

	_reset()
	_touch(0, CENTER - Vector2(32, 0), true)
	_touch(1, CENTER + Vector2(32, 0), true)
	_drag_touch(0, CENTER - Vector2(165, 0))
	_drag_touch(1, CENTER + Vector2(165, 0))
	_check(is_equal_approx(_camera.zoom.x, 1.8 * 1.35), "a real two-finger gesture reaches the new 35% higher maximum")
	_check(_camera.world_from_viewport(CENTER).is_equal_approx(START), "maximum pinch keeps its world anchor")
	_touch(1, CENTER + Vector2(165, 0), false)
	_touch(0, CENTER - Vector2(165, 0), false)
	var manual_max := _camera.zoom
	_camera.begin_standoff(START)
	await create_timer(0.45).timeout
	_check(is_equal_approx(_camera.zoom.x, 1.8), "the standoff still frames the other fighters at the original cinematic cap")
	_camera.end_standoff(START, false)
	_check(_camera.zoom.is_equal_approx(manual_max), "leaving a standoff restores the new manual maximum")

	_reset()
	_mouse(CENTER, MOUSE_BUTTON_LEFT, true, InputEvent.DEVICE_ID_EMULATION)
	_mouse(CENTER, MOUSE_BUTTON_LEFT, false, InputEvent.DEVICE_ID_EMULATION)
	_check(_taps.size() == 1, "emulated mouse pair is ignored")
	_mouse(CENTER, MOUSE_BUTTON_LEFT, true)
	_mouse(CENTER, MOUSE_BUTTON_LEFT, false)
	_check(_taps.size() == 2, "desktop click emits exactly one tap")
	var pivot := CENTER + Vector2(40, 30)
	var anchor := _camera.world_from_viewport(pivot)
	for i in range(25):
		_mouse(pivot, MOUSE_BUTTON_WHEEL_UP, true)
	_check(is_equal_approx(_camera.zoom.x, ExplorationCamera.MAX_ZOOM), "wheel zoom is capped")
	_check(_camera.world_from_viewport(pivot).is_equal_approx(anchor), "wheel anchors the point under cursor")
	for i in range(50):
		_mouse(pivot, MOUSE_BUTTON_WHEEL_DOWN, true)
	_check(is_equal_approx(_camera.zoom.x, ExplorationCamera.MIN_ZOOM), "wheel minimum prevents absurd zoom out")

	# The field sets the starting zoom from orientation. A manual choice
	# survives both changing sectors and changing orientation.
	var calibrated := ExplorationCamera.new()
	vp.add_child(calibrated)
	calibrated.set_raster_scale(2.0)
	calibrated.set_default_zoom(DungeonView.PORTRAIT_ZOOM)
	calibrated.reset_to(START, Rect2(0, 0, 2048, 2048))
	_check(is_equal_approx(calibrated.zoom.x, 2.56), "portrait default presents larger tiles")
	_check(calibrated.world_from_viewport(CENTER).is_equal_approx(START), "portrait scale preserves tap mapping")
	calibrated.set_default_zoom(DungeonView.LANDSCAPE_ZOOM)
	_check(is_equal_approx(calibrated.zoom.x, 3.20), "rotation adapts default scale")
	var gesture := InputEventMagnifyGesture.new()
	gesture.factor = 1.08
	calibrated.handle_pointer(gesture, CENTER)
	var chosen := calibrated.zoom.x
	calibrated.set_default_zoom(DungeonView.PORTRAIT_ZOOM)
	calibrated.reset_to(START + Vector2(32, 0), Rect2(0, 0, 2048, 2048))
	_check(is_equal_approx(calibrated.zoom.x, chosen), "manual zoom survives orientation and a new sector")
	_check(calibrated.world_from_viewport(CENTER).is_equal_approx(START + Vector2(32, 0)), "new sector remains centered")

	if _failures == 0:
		print("EXPLORATION_CAMERA_OK")
	quit(1 if _failures else 0)


func _reset() -> void:
	_camera.reset_to(START, Rect2(0, 0, 2048, 2048), false)


func _check(test: bool, label: String) -> void:
	if not test:
		_failures += 1
		push_error(label)


func _touch(index: int, p: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = down
	_camera.handle_pointer(event, p)


func _drag_touch(index: int, p: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	_camera.handle_pointer(event, p)


func _mouse(p: Vector2, button: MouseButton, down: bool, device := 0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.device = device
	event.pressed = down
	_camera.handle_pointer(event, p)
