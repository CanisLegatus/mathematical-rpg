extends ScrollContainer
## A short tap selects. A pointer crossing the slop only scrolls, even at either end.
## Keep native wheel, scrollbar, and focus navigation. The list alone arbitrates
## direct pointer gestures, not each Button, so swiping can begin on a card.

const TAP_SLOP := 8.0
const IDLE := -2
const MOUSE := -1

var _pointer := IDLE
var _start := Vector2.ZERO
var _top := 0
var _moved := false
var _candidate: BaseButton
var _registered: Array[BaseButton] = []


func _ready() -> void:
	follow_focus = true
	gui_input.connect(_gesture)
	visibility_changed.connect(_reset_if_hidden)


func register_tap(button: BaseButton) -> void:
	button.mouse_filter = MOUSE_FILTER_IGNORE
	_registered.append(button)
	button.tree_exiting.connect(_unregister.bind(button), CONNECT_ONE_SHOT)


func _unregister(button: BaseButton) -> void:
	_registered.erase(button)
	if _candidate == button:
		_candidate = null


func _reset_if_hidden() -> void:
	if not is_visible_in_tree():
		_pointer = IDLE
		_candidate = null


func _button_at(at_position: Vector2) -> BaseButton:
	if not Rect2(Vector2.ZERO, size).has_point(at_position):
		return null
	var global := get_global_transform_with_canvas() * at_position
	for button: BaseButton in _registered:
		if not button.is_visible_in_tree():
			continue
		var point := button.get_global_transform_with_canvas().affine_inverse() * global
		if Rect2(Vector2.ZERO, button.size).has_point(point):
			return button
	return null


func _get_tooltip(at_position: Vector2) -> String:
	var button := _button_at(at_position)
	return button.tooltip_text if button != null else ""


func _begin(index: int, point: Vector2) -> void:
	if _pointer != IDLE:
		return
	_pointer = index
	_start = point
	_top = scroll_vertical
	_moved = false
	_candidate = _button_at(point)


func _move(index: int, point: Vector2) -> void:
	if _pointer != index:
		return
	var diff := point - _start
	if maxf(absf(diff.x), absf(diff.y)) >= TAP_SLOP:
		_moved = true
	if _moved:
		scroll_vertical = _top - roundi(diff.y)


func _end(index: int, point: Vector2, canceled := false) -> void:
	if _pointer != index:
		return
	_move(index, point)
	var button := _candidate
	var tap := not canceled and not _moved and button != null and not button.disabled and _button_at(point) == button
	_pointer = IDLE
	_candidate = null
	if tap:
		# Keyboard focus remains on native Buttons. Emit only after deciding
		# this was a tap; the selection may replace the whole list.
		if button.focus_mode != FOCUS_NONE:
			button.grab_focus()
		button.pressed.emit()


func _gesture(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		accept_event()
		if event.pressed:
			_begin(event.index, event.position)
		else:
			_end(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		accept_event()
		_move(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		# A touch is already handled by ScreenTouch, not its emulated click.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			_begin(MOUSE, event.position)
		else:
			_end(MOUSE, event.position, event.canceled)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _pointer == MOUSE:
		accept_event()
		_move(MOUSE, event.position)
