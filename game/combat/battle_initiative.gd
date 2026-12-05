class_name BattleInitiative
extends RefCounted
## Deterministic action gauge. Player is -1, foes are numbered from 0, and
## allies from -3 down. The packed alive vector stays in player/foe/ally order.
## Time is abstract initiative ticks, independent of render/decision duration.

const PLAYER := -1
const NONE := -2
const FIRST_ALLY := -3
const TICK_SCALE := 120000
const SPEED_MIN := 35
const SPEED_MAX := 240

var _slots := PackedInt32Array()
var _intervals := PackedInt32Array()
var _due := PackedInt32Array()
var _service := PackedInt32Array()
var _forced: Array[int] = []
var _service_id := 0
var _clock := 0


static func friendly_slot(index: int) -> int:
	return FIRST_ALLY - index


static func friendly_index(slot: int) -> int:
	return FIRST_ALLY - slot if slot <= FIRST_ALLY else -1


func _init(speed: int = 100, enemy_speeds: Array[int] = [], mode: StringName = &"enemy",
		friendly_speeds: Array[int] = []) -> void:
	var all: Array[int] = [speed]
	all.append_array(enemy_speeds)
	all.append_array(friendly_speeds)
	_slots.append(PLAYER)
	for i in range(enemy_speeds.size()):
		_slots.append(i)
	for i in range(friendly_speeds.size()):
		_slots.append(friendly_slot(i))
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
	var index := _next_index(alive, _due, _service)
	if index < 0:
		return NONE
	_service_id += 1
	_clock = maxi(_clock, _due[index])
	_due[index] += _intervals[index]
	_service[index] = _service_id
	return _slots[index]


func defer_revived(slot: int) -> void:
	# A dead actor's due date froze while it was absent. Restoring it should
	# not let it immediately replay all the turns it missed while dead.
	var index := _slots.find(slot)
	if index < 0:
		return
	_forced.erase(slot)
	_due[index] = maxi(_due[index], _clock + _intervals[index])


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
		var index := _next_index(alive, due, service)
		if index < 0:
			break
		result.append(_slots[index])
		ordinal += 1
		due[index] += _intervals[index]
		service[index] = ordinal
	return result


static func _next_index(alive: Array[bool], due: PackedInt32Array, service: PackedInt32Array) -> int:
	var best := -1
	for index in range(due.size()):
		if not alive[index]:
			continue
		if best < 0 or due[index] < due[best] or (
				due[index] == due[best] and service[index] < service[best]):
			best = index
	return best
