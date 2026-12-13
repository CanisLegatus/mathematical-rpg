class_name DungeonMap
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
# Movement only: generation, wall caps and object interaction still use cardinal DIRECTIONS.
const MOVE_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1),
]


var size: Vector2i
var tiles: PackedByteArray
var rooms: Array[Vector2i] = []
var enemy_spawns: Array[Vector2i] = []
var start: Vector2i
var exit: Vector2i
var mentor_cell := Vector2i(-1, -1)
var mentor_hostile := false
# -1 grants default combat health; 0 marks a defeated resident who must not respawn.
var mentor_battle_hp := -1
var mentor_battle_stamina := -1
var mentor_traits: Dictionary = {}
# This authored resident is one field actor; target selection accepts any faction.
var mentor_step_remainder := 0
var mentor_focus := 0
var mentor_step_origin := Vector2i(-1, -1)
var mentor_step_path: Array[Vector2i] = []
var mentor_home_connector: Array[Vector2i] = []
var mentor_home_entry := Vector2i(-1, -1)
var mentor_home_foyer := Vector2i(-1, -1)
var mentor_home_floor: Dictionary[Vector2i, int] = {}
var mentor_home_stage := 0
# Leave time to greet the hero before starting the first household task.
var mentor_home_wait := 8
var mentor_home_activity := -1
var field_hostilities: Dictionary = {
	&"explorers": [&"marauders", &"vermin", &"renegade"],
	&"marauders": [&"explorers", &"renegade"],
	&"vermin": [&"explorers", &"renegade"],
	&"renegade": [&"explorers", &"marauders", &"vermin"],
	&"outpost": [&"marauders", &"vermin", &"renegade"],
}

var npc_battle: NpcBattle
var npc_battle_cooldown := 0
var portals: Dictionary[Vector2i, Vector3i] = {}
var doors: Dictionary[Vector2i, DungeonDoor] = {}
var patrol_turns := 0
var patrols_initialized := false
var outpost_populated := false
var district_type := ""
var district_at: Dictionary[Vector2i, String] = {}
var district_anchors: Dictionary = {}
var medkits: Dictionary[Vector2i, bool] = {}
var medkits_generated := false

# Semantic rooms are optional: legacy maps retain biome -1 and empty metadata.
var biome: int = -1
var room_types: Array[int] = []
var room_bounds: Array[Rect2i] = []
var room_at: Dictionary[Vector2i, int] = {}
var room_index_at: Dictionary[Vector2i, int] = {}
var room_floor_motifs: Dictionary[Vector2i, int] = {}
var features: Array[Dictionary] = [] # Geometry manifest for the room generator.
var objects: Array[FieldObject] = []
var _objects_by_cell: Dictionary[Vector2i, FieldObject] = {}


func _init(map_size: Vector2i) -> void:
	size = map_size
	tiles.resize(size.x * size.y)


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func index(cell: Vector2i) -> int:
	return cell.y * size.x + cell.x


# Ground art remains under both furniture and a closed door.
func is_surface(cell: Vector2i) -> bool:
	return contains(cell) and tiles[index(cell)] == 1


func passes_sight(cell: Vector2i) -> bool:
	# Furniture occupies ground but does not behave like ceiling-high rock.
	if not is_surface(cell):
		return false
	var door: DungeonDoor = doors.get(cell)
	return door == null or door.passable()


func is_floor(cell: Vector2i) -> bool:
	return not _objects_by_cell.has(cell) and passes_sight(cell)


func door_at(cell: Vector2i) -> DungeonDoor:
	return doors.get(cell)


func adjacent_door(cell: Vector2i) -> DungeonDoor:
	for direction in DIRECTIONS:
		var candidate: DungeonDoor = doors.get(cell + direction)
		if candidate != null:
			return candidate
	return null


func add_door(door: DungeonDoor) -> bool:
	if door == null or not is_surface(door.cell) or _objects_by_cell.has(door.cell) or doors.has(door.cell):
		return false
	if not DIRECTIONS.has(door.axis) or door.state < DungeonDoor.State.OPEN or door.state > DungeonDoor.State.LOCKED:
		return false
	doors[door.cell] = door
	return true


func can_step(from: Vector2i, to: Vector2i, occupied: Dictionary = {}, allow_occupied_goal := false) -> bool:
	var step := to - from
	if step == Vector2i.ZERO or absi(step.x) > 1 or absi(step.y) > 1 or not is_floor(to):
		return false
	if occupied.has(to) and not allow_occupied_goal:
		return false
	if step.x == 0 or step.y == 0:
		return true
	# A diagonal move traverses a shared corner. Both sides must be free:
	# do not clip through the corner of terrain, furniture or another actor.
	var flank_x := from + Vector2i(step.x, 0)
	var flank_y := from + Vector2i(0, step.y)
	return is_floor(flank_x) and is_floor(flank_y) and not occupied.has(flank_x) and not occupied.has(flank_y)


func add_object(object: FieldObject) -> void:
	for y in range(object.footprint.position.y, object.footprint.end.y):
		for x in range(object.footprint.position.x, object.footprint.end.x):
			var cell := Vector2i(x, y)
			assert(contains(cell) and not _objects_by_cell.has(cell) and not doors.has(cell))
			carve(cell)
			_objects_by_cell[cell] = object
	objects.append(object)


func object_at(cell: Vector2i) -> FieldObject:
	return _objects_by_cell.get(cell)


func adjacent_object(cell: Vector2i) -> FieldObject:
	if not is_floor(cell):
		return null
	for dir in DIRECTIONS:
		var candidate: FieldObject = _objects_by_cell.get(cell + dir)
		if candidate != null:
			return candidate
	return null


func nearby_medkit(cell: Vector2i) -> Vector2i:
	if medkits.has(cell):
		return cell
	for direction: Vector2i in DIRECTIONS:
		if medkits.has(cell + direction):
			return cell + direction
	return Vector2i(-1, -1)


func carve(cell: Vector2i) -> void:
	tiles[index(cell)] = 1


func block(cell: Vector2i) -> void:
	tiles[index(cell)] = 0


func distances(origin: Vector2i) -> PackedInt32Array:
	var steps := PackedInt32Array()
	steps.resize(tiles.size())
	steps.fill(-1)
	var queue: Array[Vector2i] = [origin]
	steps[index(origin)] = 0
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var distance: int = steps[index(cell)] + 1
		for direction in DIRECTIONS:
			var neighbor: Vector2i = cell + direction
			if is_floor(neighbor) and steps[index(neighbor)] == -1:
				steps[index(neighbor)] = distance
				queue.append(neighbor)
	return steps


# Minimum number of movement turns, rather than cardinal map connectivity.
func movement_distances(origin: Vector2i) -> PackedInt32Array:
	var steps := PackedInt32Array()
	steps.resize(tiles.size())
	steps.fill(-1)
	if not is_floor(origin):
		return steps
	var queue: Array[Vector2i] = [origin]
	steps[index(origin)] = 0
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var distance := steps[index(cell)] + 1
		for direction in MOVE_DIRECTIONS:
			var next := cell + direction
			if can_step(cell, next) and steps[index(next)] < 0:
				steps[index(next)] = distance
				queue.append(next)
	return steps


func remove_defeated_mentor() -> void:
	mentor_battle_hp = 0
	mentor_cell = Vector2i(-1, -1)
	mentor_step_origin = mentor_cell
	mentor_step_path = []
	mentor_step_remainder = 0
	mentor_focus = 0


func mentor_field_faction() -> StringName:
	return &"renegade" if mentor_hostile else &"explorers"
