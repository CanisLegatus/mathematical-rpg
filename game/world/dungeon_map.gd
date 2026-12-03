class_name DungeonMap
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var size: Vector2i
var tiles: PackedByteArray
var rooms: Array[Vector2i] = []
var enemy_spawns: Array[Vector2i] = []
var start: Vector2i
var exit: Vector2i


func _init(map_size: Vector2i) -> void:
	size = map_size
	tiles.resize(size.x * size.y)


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func index(cell: Vector2i) -> int:
	return cell.y * size.x + cell.x


func is_floor(cell: Vector2i) -> bool:
	return contains(cell) and tiles[index(cell)] == 1


func carve(cell: Vector2i) -> void:
	tiles[index(cell)] = 1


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
