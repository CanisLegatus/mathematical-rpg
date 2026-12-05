class_name DungeonDoor
extends RefCounted
## A stateful barrier over an ordinary floor cell, not a piece of terrain.

enum State { OPEN, CLOSED, BROKEN, LOCKED }
enum Action { OPEN, CLOSE, BREAK }

var cell: Vector2i
# Cardinal orientation through the opening, perpendicular to its shutters.
var axis: Vector2i
var state: State
var swing_direction: Vector2i
# Presentation only: remote breaks reveal their saved state silently.
var foe_break_direction := Vector2i.ZERO


func _init(at: Vector2i, through: Vector2i, initial_state: State = State.OPEN) -> void:
	cell = at
	axis = through
	state = initial_state
	swing_direction = Vector2i.RIGHT if axis.x != 0 else Vector2i.UP


func passable() -> bool:
	return state == State.OPEN or state == State.BROKEN


func allows(action: int) -> bool:
	match action:
		Action.OPEN:
			return state == State.CLOSED
		Action.CLOSE:
			return state == State.OPEN
		Action.BREAK:
			return not passable()
	return false
