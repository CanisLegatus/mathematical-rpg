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
		_check(view._atlas != null and view._atlas.get_size() == Vector2(256, 32), "Atlas missing or invalid")
		if view._atlas != null:
			var id := view._atlas.resource_path
			_check(not tested.has(id) and id.ends_with(ExplorationMap.KEYS[biome] + ".png"), "Wrong biome atlas")
			tested[id] = true
		var dist := map.distances(map.start)
		var rendered_floor_count := 0
		for y in range(map.size.y):
			for x in range(map.size.x):
				var cell := Vector2i(x, y)
				var tile := view._tiles.get_cell_atlas_coords(cell)
				var render_is_floor := tile.y == 0 and tile.x in [2, 3, 4]
				_check(render_is_floor == map.is_floor(cell), "Visual tile does not match collision")
				if map.is_floor(cell):
					rendered_floor_count += 1
					_check(dist[map.index(cell)] >= 0, "Isolated floor")
		_check(rendered_floor_count > 100, "Biome too small to explore")
		var route := ExplorationMap.route(world, map.exit)
		_check(not route.is_empty() and route.size() == dist[map.index(map.exit)], "No shortest route to stairs")
		_check(ExplorationMap.route(world, Vector2i.ZERO).is_empty(), "Wall accepted as a destination")
		var neighbor := _some_next(world)
		_check(neighbor != world.player.cell, "No walkable neighbor")
		var screen := _screen_at(view, neighbor)
		_touch(0, screen, true)
		_touch(0, screen, false)
		await process_frame
		_check(world.player.cell == neighbor, "A touch tap failed to move exactly one cell")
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
		for step in range(100):
			if game._path.is_empty():
				break
			game._step_route()
		_check(world.player.cell == map.exit and world.map == map, "Preview route did not finish in the tested biome")
		game._return_to_menu()
		_check(game._menu.visible and game._turns == null, "Could not return to menu")
	_check(tested.size() == 4, "Not all four assets tested")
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
	var pixel := view._viewport.get_canvas_transform() * view._tiles.map_to_local(cell)
	var local := pixel * view.size / Vector2(view._viewport.size)
	return root.get_final_transform() * view.get_global_transform_with_canvas() * local


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)
