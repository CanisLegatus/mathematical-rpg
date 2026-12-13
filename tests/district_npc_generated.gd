extends SceneTree
const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var checked := 0
	var bad := 0
	var roles := {}
	var types := {}
	var started := Time.get_ticks_msec()
	for seed in [12, 42, 70, 125, 179]:
		var world := WorldState.new(seed, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
		for y in range(WorldAtlas.SIZE.y):
			for x in range(WorldAtlas.SIZE.x):
				var tile := Vector3i(x, y, 0)
				if world.global_map.district_type_at(tile).is_empty():
					continue
				var local := world._get_sector(tile)
				world._activate(tile, local, local.map.start)
				var map := world.map
				types[map.district_type] = int(types.get(map.district_type, 0)) + 1
				for e in world.enemies:
					checked += 1
					if not e.neutral:
						if not DistrictRoutines.footprint_allowed(map, e.cell, e.field_footprint(), DistrictRoutines.habitat(e.profile.kind)):
							print("BAD hostile spawn %s %s %s at %s in %s" % [seed, tile, e.profile.kind, e.cell, map.district_at.get(e.cell)])
							bad += 1
						e.hp = 0 # isolate ordinary civilian movement from event/aggro
						continue
					roles[e.outpost_role] = int(roles.get(e.outpost_role, 0)) + 1
					var allowed := ["market"] if e.is_shopkeeper() else ["military"] if OutpostPopulation.is_watch(e) else ["homes", "market", "library", "convoy"]
					if map.district_at.get(e.cell, "") not in allowed:
						print("BAD neutral spawn ", seed, " ", map.district_type, " ", map.district_at.get(e.cell, ""), " ", e.outpost_role)
						bad += 1
				for turns in 26:
					map.patrol_turns += 1
					OutpostPopulation.advance(world)
					for e in world.enemies:
						if e.hp <= 0 or not e.neutral:
							continue
						checked += 1
						var allowed := ["market"] if e.is_shopkeeper() else DistrictRoutines.WATCH if OutpostPopulation.is_watch(e) else DistrictRoutines.CIVIL
						if map.district_at.get(e.cell, "") not in allowed or (e.is_shopkeeper() and not e.home_bounds.has_point(e.cell)):
							print("BAD neutral routine ", seed, " ", map.district_type, " ", map.district_at.get(e.cell, ""), " ", e.outpost_role)
							bad += 1
	print("%d checks, %d failures, %dms; cells by recipe %s; roles %s" % [checked, bad, Time.get_ticks_msec() - started, types, roles])
	quit(1 if bad else 0)
