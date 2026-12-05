class_name BattleInitiative
extends RefCounted
## Deterministic action gauge. Slot -1 is the player; enemy slots never move
## when an enemy falls. Dead entries are omitted equally by execution/prediction.
## Time is abstract initiative ticks, independent of render/decision duration.

const PLAYER := -1
const NONE := -2
const TICK_SCALE := 120000
const SPEED_MIN := 35
const SPEED_MAX := 240

var _intervals := PackedInt32Array()
var _due := PackedInt32Array()
var _service := PackedInt32Array()
var _forced: Array[int] = []
var _service_id := 0


func _init(speed: int = 100, enemy_speeds: Array[int] = [], mode: StringName = &"enemy") -> void:
	var all: Array[int] = [speed]
	all.append_array(enemy_speeds)
	for value in all:
		var interval := roundi(float(TICK_SCALE) / clampi(value, SPEED_MIN, SPEED_MAX))
		_intervals.append(interval)
		_due.append(interval)
		_service.append(0)
	if mode in [&"player", &"failed_flee"]:
		# The default calendar continues after the first actual player action.
		_due[0] = 0
	if mode == &"failed_flee":
		for slot in range(enemy_speeds.size()):
			_forced.append(slot)
		_forced.sort_custom(func(a: int, b: int) -> bool:
			return _intervals[a + 1] < _intervals[b + 1] or (
				_intervals[a + 1] == _intervals[b + 1] and a < b))


func consume(alive: Array[bool]) -> int:
	while not _forced.is_empty():
		var actor: int = _forced.pop_front()
		if alive[actor + 1]:
			return actor
	var actor := _next(alive, _due, _service)
	if actor != NONE:
		_service_id += 1
		_due[actor + 1] += _intervals[actor + 1]
		_service[actor + 1] = _service_id
	return actor


func peek(alive: Array[bool], limit: int = 7) -> Array[int]:
	var result: Array[int] = []
	if limit <= 0:
		return result
	for actor in _forced:
		if alive[actor + 1]:
			result.append(actor)
			if result.size() == limit:
				return result
	var due := _due.duplicate()
	var service := _service.duplicate()
	var ordinal := _service_id
	while result.size() < limit:
		var actor := _next(alive, due, service)
		if actor == NONE:
			break
		result.append(actor)
		ordinal += 1
		due[actor + 1] += _intervals[actor + 1]
		service[actor + 1] = ordinal
	return result


static func _next(alive: Array[bool], due: PackedInt32Array, service: PackedInt32Array) -> int:
	var best := -1
	for index in range(due.size()):
		if not alive[index]:
			continue
		if best < 0 or due[index] < due[best] or (
				due[index] == due[best] and service[index] < service[best]):
			best = index
	return NONE if best < 0 else best - 1
