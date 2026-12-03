class_name WorldGenerator
extends RefCounted

# Rooms sit in separated sectors. A randomized Kruskal tree connects them,
# then at least one spare edge creates a loop.
static func generate(settings: DungeonSettings, seed_value: int) -> DungeonMap:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count: int = clampi(settings.room_count, 4, 36)
	var columns: int = ceili(sqrt(float(count)))
	var rows: int = ceili(float(count) / columns)
	var map_size: Vector2i = settings.size.clamp(Vector2i(columns, rows) * 8 + Vector2i(2, 2), Vector2i(128, 128))
	var sector: Vector2i = (map_size - Vector2i(2, 2)) / Vector2i(columns, rows)
	var map := DungeonMap.new(map_size)
	var links: Array[Vector2i] = []
	var groups := PackedInt32Array()
	for i in range(count):
		@warning_ignore("integer_division")
		var origin := Vector2i(i % columns, i / columns) * sector + Vector2i.ONE
		var max_size: Vector2i = Vector2i(Vector2(sector - Vector2i(3, 3)) * clampf(settings.density, 0.1, 1.0))
		var width: int = rng.randi_range(5, maxi(5, max_size.x))
		var height: int = rng.randi_range(5, maxi(5, max_size.y))
		var corner: Vector2i = origin + Vector2i(rng.randi_range(1, sector.x - width - 1), rng.randi_range(1, sector.y - height - 1))
		_carve_room(map, Rect2i(corner, Vector2i(width, height)), rng.randi_range(0, 2))
		groups.append(i)
		if i % columns > 0:
			links.append(Vector2i(i - 1, i))
		if i >= columns:
			links.append(Vector2i(i - columns, i))
	var spare: Array[Vector2i] = []
	while not links.is_empty():
		var edge: Vector2i = links.pop_at(rng.randi_range(0, links.size() - 1))
		var from_group: int = groups[edge.x]
		var to_group: int = groups[edge.y]
		if from_group == to_group:
			spare.append(edge)
			continue
		_connect(map, edge, rng)
		for i in range(count):
			if groups[i] == to_group:
				groups[i] = from_group
	var extra: int = maxi(1, roundi(spare.size() * clampf(settings.connectivity, 0.0, 1.0)))
	for i in range(mini(extra, spare.size())):
		_connect(map, spare[i], rng)
	_carve_dead_end(map, rng)
	map.start = map.rooms[rng.randi_range(0, count - 1)]
	var distances: PackedInt32Array = map.distances(map.start)
	map.exit = map.start
	var candidates: Array[Vector2i] = []
	for y in range(1, map.size.y - 1):
		for x in range(1, map.size.x - 1):
			var cell := Vector2i(x, y)
			var distance: int = distances[map.index(cell)]
			if distance > distances[map.index(map.exit)]:
				map.exit = cell
			if distance >= 5:
				candidates.append(cell)
	candidates.erase(map.exit)
	for i in range(mini(clampi(settings.enemy_count, 0, 100), candidates.size())):
		map.enemy_spawns.append(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
	return map


static func _carve_room(map: DungeonMap, room: Rect2i, shape: int) -> void:
	var center: Vector2i = room.get_center()
	map.rooms.append(center)
	for y in range(room.position.y, room.end.y):
		for x in range(room.position.x, room.end.x):
			var offset: Vector2i = (Vector2i(x, y) - center).abs()
			if shape == 1 and offset.x >= 2 and offset.y >= 2:
				continue
			if shape == 2 and x < center.x and y < center.y:
				continue
			map.carve(Vector2i(x, y))


static func _connect(map: DungeonMap, edge: Vector2i, rng: RandomNumberGenerator) -> void:
	var cell: Vector2i = map.rooms[edge.x]
	var target: Vector2i = map.rooms[edge.y]
	var axes: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
	if rng.randi_range(0, 1) == 1:
		axes.reverse()
	for axis in axes:
		var coordinate: int = Vector2i.AXIS_X if axis.x == 1 else Vector2i.AXIS_Y
		while cell[coordinate] != target[coordinate]:
			cell += axis * signi(target[coordinate] - cell[coordinate])
			map.carve(cell)


static func _carve_dead_end(map: DungeonMap, rng: RandomNumberGenerator) -> void:
	var candidates: Array[Vector2i] = []
	for y in range(1, map.size.y - 1):
		for x in range(1, map.size.x - 1):
			var cell := Vector2i(x, y)
			if map.is_floor(cell):
				continue
			var neighbors: int = 0
			for direction in DungeonMap.DIRECTIONS:
				neighbors += int(map.is_floor(cell + direction))
			if neighbors == 1:
				candidates.append(cell)
	if not candidates.is_empty():
		map.carve(candidates[rng.randi_range(0, candidates.size() - 1)])
