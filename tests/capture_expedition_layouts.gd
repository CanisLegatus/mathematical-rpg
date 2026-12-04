extends SceneTree
## Capture a real fifth floor, and export exact map geometry for a labelled diagram.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/mrpg-expedition-layouts" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(3)
	var seeds := _sample_seed_pair()
	assert(seeds.size() == 2, "Could not find two distinct examples")
	for seed_value: int in seeds:
		game._seed_input.text = str(seed_value)
		game._start(false)
		var world: WorldState = game._turns.world
		for i in range(4):
			world.descend()
		assert(world.map.biome == RoomCatalog.Biome.ARCHIVE)
		game._refresh()
		await _frames(4)
		var map := world.map
		var facts := _serialize(world)
		assert(not (facts["halls"] as Array).is_empty())
		var file := FileAccess.open(out.path_join("archive-%d.json" % seed_value), FileAccess.WRITE)
		assert(file != null)
		file.store_string(JSON.stringify(facts))
		file.close()
		var view: DungeonView = game._dungeon_view
		var hall_index := int(facts["halls"][0])
		# Place the camera there; the world's player and combat state are not rewritten.
		view._camera.reset_to(view._tile_position(map.rooms[hall_index]),
			Rect2(Vector2.ZERO, Vector2(map.size * DungeonView.CELL)))
		view._camera._manual_until_ms = Time.get_ticks_msec() + 2000
		await _frames(4)
		assert(root.get_texture().get_image().save_png(out.path_join("archive-%d.png" % seed_value)) == OK)
		game._return_to_menu()
		await _frames(1)
	print("EXPEDITION_LAYOUT_CAPTURE_OK")
	quit()


func _sample_seed_pair() -> Array[int]:
	var branching := -1
	var looped := -1
	for seed_value in range(1, 150):
		# Same mixing and depth as WorldState; choose illustrative examples,
		# then render by starting a real run at those user-visible seed values.
		var sample := RoomDungeon.generate(RoomCatalog.Biome.ARCHIVE, 5, seed_value ^ (4 * 0x5bd1e995))
		var facts := RoomDungeon.topology(sample)
		var hall_ids: Array = facts["halls"]
		if hall_ids.is_empty():
			continue
		var cycles: int = (facts["links"] as Array).size() - sample.rooms.size() + 1
		if branching < 0 and cycles == 0:
			branching = seed_value
		elif looped < 0 and cycles >= 2:
			looped = seed_value
		if branching >= 0 and looped >= 0:
			return [branching, looped]
	return []


func _serialize(world: WorldState) -> Dictionary:
	var map := world.map
	var facts := RoomDungeon.topology(map)
	var cells := []
	for y in range(map.size.y):
		var row := ""
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			if not map.is_surface(cell):
				row += " "
			elif map.object_at(cell) != null:
				row += "o"
			elif not map.room_index_at.has(cell):
				row += "."
			elif map.room_at.get(cell, -1) < 0:
				row += "h"
			else:
				row += "r"
		cells.append(row)
	var centers := []
	for p in map.rooms:
		centers.append(_xy(p))
	var route := []
	for p in ExplorationMap.route(world, map.exit):
		route.append(_xy(p))
	var links := []
	for edge: Vector2i in facts["links"]:
		links.append(_xy(edge))
	return {
		"cells": cells, "size": _xy(map.size), "start": _xy(map.start), "exit": _xy(map.exit),
		"centers": centers, "halls": facts["halls"], "dead_ends": facts["terminals"],
		"links": links, "path": route, "style": facts["style"],
	}


func _xy(p: Vector2i) -> Array:
	return [p.x, p.y]


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
