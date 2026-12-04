extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var view: DungeonView = game._dungeon_view
	var tested: Dictionary = {}
	for biome in range(ExplorationMap.KEYS.size()):
		var button := _find_button(game._menu, ExplorationMap.NAMES[biome])
		_check(button != null, "Missing test menu button")
		if button == null:
			continue
		button.pressed.emit()
		await process_frame
		var world: WorldState = game._turns.world
		var map := world.map
		_check(game._game.visible and not game._menu.visible, "Menu did not open preview")
		_check(world.enemies.is_empty() and game._turns.phase == TurnSystem.Phase.PLAYER, "Preview is not peaceful")
		_check(map.room_types.size() == 16 and map.features.size() == 16, "Gallery must expose all room profiles and furniture")
		_check(view._features != null and view._features.get_size() == Vector2(1024, 1024), "No 2×2 furniture atlas")
		_check(view._motifs.tile_set != null, "Room-specific motif tiles not available")
		var rendered_stamps := view._motifs.get_used_cells().size()
		if biome == RoomCatalog.Biome.SPACEX:
			_check(view._deck_marks.get_child_count() >= 2, "SpaceX needs coherent multi-cell deck markings")
			_check(rendered_stamps > 0 and rendered_stamps < map.room_floor_motifs.size(),
				"SpaceX should blend tile accents and multi-cell decals")
		else:
			_check(rendered_stamps == map.room_floor_motifs.size(), "Render is not using the motif map")
		_check(view._atlas != null and view._atlas.get_size() == Vector2(1024, 512), "Atlas missing or invalid")
		if view._atlas != null:
			var id := view._atlas.resource_path
			_check(not tested.has(id) and id.ends_with(ExplorationMap.KEYS[biome] + "-base.png"), "Wrong biome atlas")
			tested[id] = true
		var dist := map.distances(map.start)
		var rendered_floor_count := 0
		for y in range(map.size.y):
			for x in range(map.size.x):
				var cell := Vector2i(x, y)
				var tile := view._tiles.get_cell_atlas_coords(cell)
				var render_is_floor := tile.y == 0 and tile.x in [2, 3, 4]
				if biome == RoomCatalog.Biome.SPACEX:
					render_is_floor = render_is_floor or (tile.y in [1, 2] and tile.x >= 0 and tile.x < 6)
				_check(render_is_floor == map.is_surface(cell), "Visual tile does not match terrain")
				if map.is_floor(cell):
					rendered_floor_count += 1
					_check(dist[map.index(cell)] >= 0, "Isolated floor")
		_check(rendered_floor_count > 100, "Biome too small to explore")
		var route := ExplorationMap.route(world, map.exit)
		_check(not route.is_empty() and route.size() == dist[map.index(map.exit)], "No shortest route to stairs")
		_check(ExplorationMap.route(world, Vector2i.ZERO).is_empty(), "Wall accepted as a destination")
		var neighbor := _some_next(world)
		_check(neighbor != world.player.cell, "No walkable neighbor")
		var before := view._hero.position
		var screen := _screen_at(view, neighbor)
		_touch(0, screen, true)
		_touch(0, screen, false)
		await process_frame
		_check(world.player.cell == neighbor, "A touch tap failed to move exactly one cell")
		var landing := view._tile_position(neighbor)
		_check(view._hero.position.distance_to(landing) > 0.1, "Rendered character teleported")
		await create_timer(0.055).timeout
		_check(view._hero.position.distance_to(before) > 0.1 and view._hero.position.distance_to(landing) > 0.1,
			"No intermediate walking frame")
		await create_timer(0.12).timeout
		_check(view._hero.position.distance_to(landing) < 0.1, "Actor did not land on the tile center")
		var start := _screen_at(view, world.player.cell)
		var moved := start + root.get_final_transform().basis_xform(Vector2(30, 20))
		_touch(0, start, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = moved
		Input.parse_input_event(drag)
		_touch(0, moved, false)
		await process_frame
		_check(world.player.cell == neighbor, "A drag produced movement")
		game._route_to(map.exit)
		for step in range(map.size.x * map.size.y):
			if game._path.is_empty():
				break
			game._step_route()
		_check(world.player.cell == map.exit and world.map == map, "Preview route did not finish in the tested biome")
		game._select_showcase_room(7)
		_check(map.room_at.get(world.player.cell, -1) == 7 and game._room_label.text.contains(RoomCatalog.title(biome, 7)),
			"Gallery controls did not find the eighth room")
		game._return_to_menu()
		_check(game._menu.visible and game._turns == null, "Could not return to menu")
	_check(tested.size() == RoomCatalog.KEYS.size(), "Not all biome atlases tested")
	game._seed_input.text = "42"
	game._start()
	await process_frame
	var ordinary: WorldState = game._turns.world
	_check(ordinary.map.biome == 0 and ordinary.map.room_types.size() >= 7 and ordinary.map.room_types.size() <= 10,
		"Ordinary expedition did not use semantic generation")
	_check(not ordinary.enemies.is_empty(), "Ordinary expedition unexpectedly has no encounters")
	for i in range(8):
		ordinary.descend()
	_check(ordinary.map.biome == RoomCatalog.Biome.SPACEX and ordinary.floor_number == 9,
		"Ordinary expedition did not reach the fifth biome")
	game._return_to_menu()
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("EXPLORATION_PREVIEW_OK")
	quit(0 if _failures == 0 else 1)


func _find_button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child in node.get_children():
		var found := _find_button(child, title)
		if found != null:
			return found
	return null


func _some_next(world: WorldState) -> Vector2i:
	for dir in DungeonMap.DIRECTIONS:
		var candidate: Vector2i = world.player.cell + dir
		if world.map.is_floor(candidate):
			return candidate
	return world.player.cell


func _screen_at(view: DungeonView, cell: Vector2i) -> Vector2:
	var pixel := view._viewport.get_canvas_transform() * view._tile_position(cell)
	var local := pixel * view.size / Vector2(view._viewport.size)
	return root.get_final_transform() * view.get_global_transform_with_canvas() * local


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)
