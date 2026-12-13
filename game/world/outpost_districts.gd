class_name OutpostDistricts
extends RefCounted
## Seeded recipes for the Old Outpost province. Shares drive physical room
## area, not spawn frequency. The atlas counts the finished terrain instead.
const NAMES := {
	"military": "Казармы и караулки", "market": "Торговый лагерь", "homes": "Жилой посад",
	"waste": "Разбитые подступы", "ruins": "Заброшенные здания", "catacombs": "Катакомбы",
	"crypt": "Склепы", "library": "Старая читальня", "convoy": "Обозный двор",
	"cistern": "Старая водосборня", "road": "Улицы и проходы", "pasture": "Гнилые пастбища",
}
const TYPES := {
	"barracks": "Казарменная клетка", "village": "Заброшенная фортовая деревня",
	"market": "Торговая клетка", "approach": "Внешние подступы",
	"undercroft": "Подземный участок", "archive": "Архивный участок",
	"convoy": "Обозная клетка", "waterworks": "Водосборный участок",
}
const HOSTILE := ["catacombs", "crypt", "ruins", "waste", "pasture"]
const CIVIC := ["military", "market", "homes", "library", "convoy", "cistern"]
const ROOM_ART := {
	"military": [0, 1, 3, 10, 14, 15], "market": [2, 7, 11], "homes": [7, 14, 13],
	"waste": [15, 13, 9], "ruins": [5, 6, 12, 13], "catacombs": [4, 5, 9, 12],
	"crypt": [5, 12], "library": [10, 11, 13], "convoy": [2, 6, 15],
	"cistern": [8, 9], "pasture": [9, 15, 13],
}


static func type_for(at: Vector3i, seed_value: int) -> String:
	if at == WorldAtlas.ORIGIN:
		return "barracks"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"outpost_cell_type"])
	var pool := ["barracks", "village", "village", "market", "approach",
		"undercroft", "archive", "convoy", "waterworks"]
	return pool[rng.randi_range(0, pool.size() - 1)]


static func recipe(kind: String, seed_value: int, origin: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"outpost_district_recipe"])
	var weights: Dictionary
	match kind:
		"village":
			weights = {"homes": 20, "pasture": 10, "ruins": 30, "catacombs": 30}
		"market":
			weights = {"market": 44, "homes": 23, "convoy": 14, "ruins": 10}
		"approach":
			weights = {"military": 12, "convoy": 9, "waste": 52, "pasture": 19}
		"undercroft":
			weights = {"cistern": 12, "catacombs": 52, "crypt": 19, "ruins": 9}
		"archive":
			weights = {"library": 48, "homes": 13, "market": 12, "catacombs": 17}
		"convoy":
			weights = {"convoy": 44, "market": 17, "military": 15, "waste": 15}
		"waterworks":
			weights = {"cistern": 48, "homes": 11, "ruins": 16, "catacombs": 15}
		_:
			# One chance per cell, never one chance per tile or room.
			var crypt := rng.randf() < 0.10
			var barracks := rng.randi_range(77, 89)
			weights = {"military": barracks, "homes": 8, "market": 7,
				"crypt" if crypt else "waste": 4}
			if origin or rng.randf() < 0.42:
				weights["library"] = 4
				weights["military"] -= 4
	return weights


static func lots(kind: String, seed_value: int, origin: bool) -> Array[Dictionary]:
	var weights := recipe(kind, seed_value, origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"outpost_lots"])
	var civic: Array[Dictionary] = []
	var wild: Array[Dictionary] = []
	var scale := rng.randf_range(14.5, 18.0)
	for id: String in weights:
		var count := maxi(1, roundi(float(weights[id]) / rng.randf_range(15.0, 19.0)))
		if id == "military":
			count = maxi(count, 2)
		var total := roundi(weights[id] * scale)
		var types: Array = ROOM_ART[id]
		for i in count:
			var area := total if i == count - 1 else roundi(float(total) / (count - i) * rng.randf_range(0.78, 1.22))
			total -= area
			var row := {"id": id, "area": area, "type": int(types[rng.randi_range(0, types.size() - 1)])}
			if id in CIVIC:
				civic.append(row)
			else:
				wild.append(row)
	# Civic rooms form an uninterrupted street graph. Hostile districts attach
	# afterward; a citizen never has to go through a crypt to reach a shop.
	for rows in [civic, wild]:
		for i in range(rows.size() - 1, 0, -1):
			var other := rng.randi_range(0, i)
			var stored: Dictionary = rows[i]
			rows[i] = rows[other]
			rows[other] = stored
	if origin:
		# Prefer a living arrival block, leaving the adjacent space for the mentor.
		for i in civic.size():
			if civic[i]["id"] == "homes":
				var start: Dictionary = civic.pop_at(i)
				civic.push_front(start)
				break
	civic.append_array(wild)
	return civic


static func plan(profile: Dictionary, area: int, rng: RandomNumberGenerator) -> Dictionary:
	var best := {}
	var error := 2147483647
	for attempt in 14:
		var aspect := rng.randf_range(0.56, 1.78)
		var area_factor := rng.randf_range(1.0, 1.25)
		var width := clampi(roundi(sqrt(area * area_factor * aspect)), 7, 29)
		var height := clampi(roundi(sqrt(area * area_factor / aspect)), 7, 29)
		var adjusted := profile.duplicate()
		adjusted["minimum"] = Vector2i(width, height)
		adjusted["maximum"] = adjusted["minimum"]
		adjusted["preferred"] = adjusted["minimum"]
		# The district owns the geometry. Rooms still use the same compatible
		# furniture art/placement rules as other areas.
		adjusted["shapes"] = ["rect", "chamfer", "l", "alcove"]
		var candidate := RoomGeometry.sample(adjusted, rng)
		var real_area := 0
		for y in height:
			for x in width:
				real_area += int(RoomGeometry.classify(candidate, Vector2i(x, y)) != 0)
		var difference := absi(area - real_area)
		if difference < error:
			error = difference
			best = candidate
		if difference <= 2:
			break
	return best


static func classify(map: DungeonMap, kind: String, lots_data: Array[Dictionary], topology: Dictionary) -> void:
	map.district_type = kind
	for i in lots_data.size():
		var id: String = lots_data[i]["id"]
		if not map.district_anchors.has(id):
			map.district_anchors[id] = []
		map.district_anchors[id].append(map.rooms[i])
	for tile: Vector2i in map.room_index_at:
		map.district_at[tile] = lots_data[map.room_index_at[tile]]["id"]
	# Only a passage between two rooms of the same hostile district belongs
	# to that district. Public lanes never become ordinary undead patrols.
	for corridor: Dictionary in topology.get("corridors", []):
		var edge: Vector2i = corridor["edge"]
		var order: Array = topology["node_rooms"]
		var ia: int = order[edge.x]
		var ib: int = order[edge.y]
		if ia < 0 or ib < 0:
			continue
		var id: String = lots_data[ia]["id"]
		if id not in HOSTILE or lots_data[ib]["id"] != id:
			continue
		for tile: Vector2i in corridor["path"]:
			if not map.district_at.has(tile):
				map.district_at[tile] = id
	complete_surface(map)


static func complete_surface(map: DungeonMap) -> void:
	if map.district_type.is_empty():
		return
	for tile: Vector2i in map.mentor_home_floor:
		map.district_at[tile] = "homes"
	for i in map.tiles.size():
		if map.tiles[i] == 0:
			continue
		@warning_ignore("integer_division")
		var here := Vector2i(i % map.size.x, i / map.size.x)
		if not map.district_at.has(here):
			map.district_at[here] = "road"


static func breakdown(tiles: Dictionary) -> Array[Dictionary]:
	var counts := {}
	for id in tiles.values():
		if NAMES.has(id):
			counts[id] = int(counts.get(id, 0)) + 1
	var result: Array[Dictionary] = []
	for id in counts:
		result.append({"name": NAMES[id], "percent": float(counts[id]) * 100.0 / tiles.size()})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["percent"] > b["percent"])
	return result
