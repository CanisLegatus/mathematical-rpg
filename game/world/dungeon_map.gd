class_name DungeonMap
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var size: Vector2i
var tiles: PackedByteArray
var rooms: Array[Vector2i] = []
var enemy_spawns: Array[Vector2i] = []
var start: Vector2i
var exit: Vector2i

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


# Terrain remains floor under a solid object. Only movement checks occupancy.
func is_surface(cell: Vector2i) -> bool:
	return contains(cell) and tiles[index(cell)] == 1


func is_floor(cell: Vector2i) -> bool:
	return is_surface(cell) and not _objects_by_cell.has(cell)


func add_object(object: FieldObject) -> void:
	for y in range(object.footprint.position.y, object.footprint.end.y):
		for x in range(object.footprint.position.x, object.footprint.end.x):
			var cell := Vector2i(x, y)
			assert(contains(cell) and not _objects_by_cell.has(cell))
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
