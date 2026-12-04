extends SceneTree
## Capture the same room and passage on the deterministic Starter showcase.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/mrpg-starter-contrast" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(3)
	game._start_preview(RoomCatalog.Biome.STARTER)
	game._select_showcase_room(4)
	await _frames(4)
	assert(root.get_texture().get_image().save_png(out.path_join("room.png")) == OK)
	var map: DungeonMap = game._turns.world.map
	var near_exit := _select_passage(map)
	var view: DungeonView = game._dungeon_view
	var world_pixels := Rect2(Vector2.ZERO, Vector2(map.size * DungeonView.CELL))
	view._camera.reset_to(view._tile_position(near_exit), world_pixels)
	await _frames(4)
	assert(root.get_texture().get_image().save_png(out.path_join("passage.png")) == OK)
	print("STARTER_CONTRAST_CAPTURE_OK")
	quit()


func _select_passage(map: DungeonMap) -> Vector2i:
	var closest := map.start
	var min_cost := 0x7fffffff
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			if not map.is_floor(cell) or map.room_index_at.has(cell):
				continue
			var edge := false
			for side in DungeonMap.DIRECTIONS:
				edge = edge or map.room_index_at.get(cell + side, -1) == 4
			if not edge:
				continue
			var cost := (cell - map.rooms[4]).length_squared()
			if cost < min_cost:
				closest = cell
				min_cost = cost
	return closest


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
