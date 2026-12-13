class_name WorldAtlas
extends RefCounted
## Everything here is cheap metadata. A DungeonMap is allocated only on arrival.
## WorldState.atlas_sector() is the only player-facing (fogged) view.

const SIZE := Vector3i(5, 5, 5)
const ORIGIN := Vector3i(2, 2, 0)
const SECTOR_COUNT := 125
const FACTIONS: PackedStringArray = [
	"Нейтральная", "Нейтральная", "Нейтральная", "Нейтральная",
	"SpaceX", "Бобры", "Лесорубы", "Изгои",
]
const ANCHORS: Array[Vector3i] = [
	ORIGIN, Vector3i(0, 4, 3), Vector3i(4, 4, 2), Vector3i(4, 0, 3),
	Vector3i(2, 2, 4), Vector3i(0, 1, 1), Vector3i(4, 1, 1), Vector3i(0, 0, 4),
]
const SITE_NAMES = [
	["Приёмные ворота", "Северная караулка", "Каземат дозора", "Сухой редут", "Сторожевой свод", "Приграничный склад"],
	["Подземный некрополь", "Склеп резчиков", "Соляная часовня", "Кристальная штольня", "Белый притвор", "Зал за гробницами"],
	["Хранилище корней", "Комнаты переписчиков", "Подземная читальня", "Размокший каталог", "Сад пергамента", "Тихий фонд"],
	["Насосная станция", "Медные коллекторы", "Шлюзовая камера", "Релейный узел", "Роторный цех", "Старая турбина"],
	["Контур возвращения", "Зал телеметрии", "Подстанция Starlink", "Боковой вход Loop", "Терминал xAI", "Цех ночной смены"],
	["Шлюз у заводи", "Подплотинный причал", "Верстаки у воды", "Смоляная галерея", "Ходы ночной смены", "Запасная плотина"],
	["Вырубочный караул", "Трелёвочный спуск", "Сосновая застава", "Цех у вырубки", "Грузовой кабестан", "Склад под делянкой"],
	["Ход немых труб", "Пролом в тумане", "Колодец без эха", "Развилка пустых масок", "Разбитый маяк", "Глухой порог"],
]


var seed_value: int
var _links: Dictionary[Vector3i, Array] = {}
var _biomes: Dictionary[Vector3i, int] = {}
var _outpost_types: Dictionary[Vector3i, String] = {}


func _init(run_seed: int) -> void:
	seed_value = run_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x6a09e667
	for z in range(SIZE.z):
		var omitted := _layer_gaps(z, rng)
		for y in range(SIZE.y):
			for x in range(SIZE.x):
				var at := Vector3i(x, y, z)
				if omitted.has(Vector2i(x, y)):
					continue
				var links: Array[Vector3i] = []
				_links[at] = links
				_biomes[at] = _assigned_biome(at, rng)
		_build_layer(z, rng)
	_build_shafts(rng)
	_assign_outpost()


func province_at(at: Vector3i) -> String:
	var biome := biome_at(at)
	return ExplorationMap.NAMES[biome] if biome >= 0 else ""


func district_type_at(at: Vector3i) -> String:
	return _outpost_types.get(at, "")


func _assign_outpost() -> void:
	_outpost_types[ORIGIN] = "barracks"
	var sites: Array[Vector3i] = []
	for at: Vector3i in _biomes:
		if at != ORIGIN and _biomes[at] == 0:
			sites.append(at)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"outpost_province_types"])
	for i in range(sites.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var cached := sites[i]
		sites[i] = sites[other]
		sites[other] = cached
	var required := ["village", "market", "approach", "undercroft", "archive", "convoy", "waterworks"]
	for i in sites.size():
		var at := sites[i]
		_outpost_types[at] = required[i] if i < required.size() else OutpostDistricts.type_for(at, local_seed(at))


func contains(at: Vector3i) -> bool:
	return at.x >= 0 and at.x < SIZE.x and at.y >= 0 and at.y < SIZE.y and at.z >= 0 and at.z < SIZE.z


func has_sector(at: Vector3i) -> bool:
	return _biomes.has(at)


func biome_at(at: Vector3i) -> int:
	return _biomes.get(at, -1)


func faction_at(at: Vector3i) -> String:
	var biome := biome_at(at)
	return FACTIONS[biome] if biome >= 0 and biome < FACTIONS.size() else ""


func site_title(at: Vector3i) -> String:
	var biome := biome_at(at)
	if biome < 0:
		return ""
	if at == ORIGIN:
		return SITE_NAMES[0][0]
	var names: Array = SITE_NAMES[biome]
	var slot := posmod(hash(local_seed(at)), names.size())
	# The short site code distinguishes names repeated across layers.
	return "%s · %s%d/%d" % [names[slot], String.chr(65 + at.x), at.y + 1, at.z + 1]


func neighbors(at: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	if _links.has(at):
		result.assign(_links[at])
	return result


func links_between(a: Vector3i, b: Vector3i) -> bool:
	return _links.has(a) and b in _links[a]


func local_seed(at: Vector3i) -> int:
	var id := 1 + at.x + SIZE.x * (at.y + SIZE.y * at.z)
	return seed_value ^ (id * 0x4f1bbcdc)


func _assigned_biome(at: Vector3i, rng: RandomNumberGenerator) -> int:
	if at in ANCHORS:
		return ANCHORS.find(at)
	var best := -1
	var best_score := INF
	for i in range(ANCHORS.size()):
		var offset := at - ANCHORS[i]
		var score := float(absi(offset.x) + absi(offset.y)) + 1.65 * absi(offset.z)
		score += rng.randf_range(-0.45, 0.45)
		if score < best_score:
			best_score = score
			best = i
	return best


func _layer_gaps(z: int, rng: RandomNumberGenerator) -> Dictionary[Vector2i, bool]:
	var omitted: Dictionary[Vector2i, bool] = {}
	if z == 0:
		return omitted
	var candidates: Array[Vector2i] = []
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			if Vector3i(x, y, z) not in ANCHORS:
				candidates.append(Vector2i(x, y))
	var target := rng.randi_range(2, mini(6, z + 3))
	while not candidates.is_empty() and omitted.size() < target:
		var trial: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		omitted[trial] = true
		if not _connected_layer(omitted):
			omitted.erase(trial)
	return omitted


func _connected_layer(omitted: Dictionary[Vector2i, bool]) -> bool:
	var start := Vector2i(-1, -1)
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			var trial := Vector2i(x, y)
			if not omitted.has(trial):
				start = trial
				break
		if start.x >= 0:
			break
	if start.x < 0:
		return false
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var a := queue[cursor]
		cursor += 1
		for delta in DungeonMap.DIRECTIONS:
			var b := a + delta
			if b.x >= 0 and b.y >= 0 and b.x < SIZE.x and b.y < SIZE.y and not omitted.has(b) and not seen.has(b):
				seen[b] = true
				queue.append(b)
	return seen.size() == SIZE.x * SIZE.y - omitted.size()


func _build_layer(z: int, rng: RandomNumberGenerator) -> void:
	var candidates: Array[Array] = []
	var union_roots := PackedInt32Array()
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			union_roots.append(x + y * SIZE.x)
			var at := Vector3i(x, y, z)
			if not has_sector(at):
				continue
			var east := at + Vector3i(1, 0, 0)
			var south := at + Vector3i(0, 1, 0)
			if has_sector(east):
				candidates.append([at, east])
			if has_sector(south):
				candidates.append([at, south])
	var rejected: Array[Array] = []
	while not candidates.is_empty():
		var pair: Array = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		var a: Vector3i = pair[0]
		var b: Vector3i = pair[1]
		var left := union_roots[a.x + a.y * SIZE.x]
		var right := union_roots[b.x + b.y * SIZE.x]
		if left == right:
			rejected.append(pair)
			continue
		_add_link(a, b)
		for i in range(union_roots.size()):
			if union_roots[i] == right:
				union_roots[i] = left
	var extras := mini(rejected.size(), rng.randi_range(3, 6))
	for i in range(extras):
		var pair: Array = rejected.pop_at(rng.randi_range(0, rejected.size() - 1))
		_add_link(pair[0], pair[1])


func _build_shafts(rng: RandomNumberGenerator) -> void:
	var previous: Array[Vector2i] = []
	for z in range(SIZE.z - 1):
		var available: Array[Vector2i] = []
		for y in range(SIZE.y):
			for x in range(SIZE.x):
				var column := Vector2i(x, y)
				if column not in previous and has_sector(Vector3i(x, y, z)) and has_sector(Vector3i(x, y, z + 1)):
					available.append(column)
		var used: Array[Vector2i] = []
		for i in range(rng.randi_range(2, 4)):
			var column: Vector2i = available.pop_at(rng.randi_range(0, available.size() - 1))
			used.append(column)
			_add_link(Vector3i(column.x, column.y, z), Vector3i(column.x, column.y, z + 1))
		previous = used


func _add_link(a: Vector3i, b: Vector3i) -> void:
	_links[a].append(b)
	_links[b].append(a)
