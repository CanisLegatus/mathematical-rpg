extends SceneTree

const BALANCE := preload("res://data/balance.tres")
const SETTINGS := preload("res://data/dungeon.tres")
const REGULAR := preload("res://data/skeleton.tres")
const ELITE := preload("res://data/elite.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(test: bool, label: String) -> void:
	checks += 1
	if not test:
		failures += 1
		push_error(label)


func _run() -> void:
	var types := {}
	var physical := {}
	var shapes := {}
	var crypts := 0
	var min_military := 100.0
	var max_military := 0.0
	for seed in 36:
		var recipe := OutpostDistricts.recipe("barracks", seed, true)
		crypts += int(recipe.has("crypt"))
		var world := WorldState.new(seed, BALANCE, SETTINGS, REGULAR, ELITE, true, true)
		var map := world.map
		_check(map.district_type == "barracks" and map.district_at.get(map.start) == "homes", "arrival is residential: %d" % seed)
		_check(map.portals.size() == world.global_map.neighbors(WorldAtlas.ORIGIN).size(), "all world links reached")
		_check(not map.mentor_home_floor.is_empty(), "mentor residence retained")
		_check(map.district_at.size() == map.tiles.count(1), "classified every surface")
		shapes[hash(map.tiles)] = true
		for row in world.atlas_sector(WorldAtlas.ORIGIN)["districts"]:
			if row["name"] == OutpostDistricts.NAMES["military"]:
				min_military = minf(min_military, row["percent"])
				max_military = maxf(max_military, row["percent"])
		var positions := world.global_map.neighbors(WorldAtlas.ORIGIN)
		for next in positions:
			_check(not world.atlas_sector(next).has("districts") or world.atlas_sector(next)["districts"].is_empty(),
				"no unvisited district disclosure")
		for tile in map.enemy_spawns:
			_check(map.district_at[tile] in OutpostDistricts.HOSTILE, "hostile birth outside public area")
		for z in WorldAtlas.SIZE.z:
			for y in WorldAtlas.SIZE.y:
				for x in WorldAtlas.SIZE.x:
					var here := Vector3i(x, y, z)
					var kind := world.global_map.district_type_at(here)
					if not kind.is_empty():
						types[kind] = true
					if seed >= 3 or kind.is_empty() or here == WorldAtlas.ORIGIN:
						continue
					var local := world._get_sector(here)
					var layout: DungeonMap = local["map"]
					for district in layout.district_anchors:
						physical[district] = true
					if kind == "village":
						for district in ["pasture", "ruins", "homes", "catacombs"]:
							_check(layout.district_anchors.has(district), "village district " + district)
						_check(layout.enemy_spawns.any(func(tile: Vector2i) -> bool:
							return layout.district_at[tile] == "catacombs"), "occupied catacombs")
					_check(layout.portals.size() == world.global_map.neighbors(here).size(), "all subdistrict links retained")
		if seed % 9 == 0:
			var save := "user://outpost-districts-%s.save" % seed
			_check(world.save_expedition(31, save) == OK, "saved generated world")
			var restored := WorldState.load_expedition(BALANCE, SETTINGS, REGULAR, ELITE, save)
			_check(not restored.is_empty(), "loaded generated world")
			if not restored.is_empty():
				var new_world: WorldState = restored["world"]
				_check(new_world.map.district_at == map.district_at, "saved cells intact")
				_check(new_world.atlas_sector(WorldAtlas.ORIGIN)["districts"] == world.atlas_sector(WorldAtlas.ORIGIN)["districts"], "same atlas after reload")
			WorldState.clear_saved_expedition(save)
	_check(min_military >= 60.0 and max_military <= 80.0, "observed military share in requested range")
	_check(shapes.size() == 36 and types.size() == OutpostDistricts.TYPES.size(), "seed shapes and province variety")
	_check(physical.size() >= 10, "actual distinct districts generated")
	_check(crypts > 0 and crypts < 9, "crypt rarity sample")
	print("MILITARY WALKABLE/SURFACE SHARE: ", min_military, "–", max_military)
	print("OUTPOST_DISTRICTS: ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
