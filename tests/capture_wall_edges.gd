extends SceneTree
## Actual expedition viewport, focused on a wall with at least two floor-facing edges.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(3)
	for biome in [RoomCatalog.Biome.STARTER, RoomCatalog.Biome.SPACEX]:
		game._seed_input.text = "42"
		game._start(false)
		var world: WorldState = game._turns.world
		for i in range(2 * biome):
			world.descend()
		assert(world.map.biome == biome)
		var wall := _select_corner(world.map)
		assert(world.map.contains(wall))
		game._refresh()
		await _frames(2)
		var view: DungeonView = game._dungeon_view
		var area := Rect2(Vector2.ZERO, Vector2(world.map.size * DungeonView.CELL))
		view._camera.reset_to(view._tile_position(wall), area)
		view._camera._manual_until_ms = Time.get_ticks_msec() + 3000
		await _frames(4)
		save_frame(out, biome, view)
		game._return_to_menu()
	print("WALL_EDGE_CAPTURE_OK")
	quit()


func _select_corner(map: DungeonMap) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := -INF
	for y in range(2, map.size.y - 2):
		for x in range(2, map.size.x - 2):
			var cell := Vector2i(x, y)
			if map.is_surface(cell):
				continue
			var exposed: Array[Vector2i] = []
			for dir in DungeonMap.DIRECTIONS:
				if map.is_surface(cell + dir):
					exposed.append(dir)
			if exposed.size() != 2 or exposed[0] + exposed[1] == Vector2i.ZERO:
				continue
			var score := 0.0
			for dy in range(-5, 6):
				for dx in range(-5, 6):
					score += float(map.is_surface(cell + Vector2i(dx, dy)))
			if score > best_score:
				best_score = score
				best = cell
	return best


func save_frame(out: String, biome: int, view: DungeonView) -> void:
	var pic := view._viewport.get_texture().get_image()
	var box := Vector2i(520, 440)
	var center := (pic.get_size() - box) / 2
	var name := "starter" if biome == RoomCatalog.Biome.STARTER else "spacex"
	assert(pic.get_region(Rect2i(center, box)).save_png(out.path_join(name + ".png")) == OK)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
