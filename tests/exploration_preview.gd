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
		_check(view._mist.visible == (biome == RoomCatalog.Biome.OUTCAST),
			"Mist belongs only to Outcasts")
		if view._mist.visible:
			_check(view._mist.polygon.size() == 4 and view._mist.material != null,
				"Outcast visual fog has an active world-space surface")
		_check(view._features != null and view._features.get_size() == Vector2(1024, 1024), "No 2×2 furniture atlas")
		var rendered_stamps := view._motifs.get_used_cells().size()
		if biome == RoomCatalog.Biome.SPACEX:
			_check(view._motifs.tile_set == null and rendered_stamps == 0,
				"SpaceX no longer stamps generic symbols")
			_check(view._room_markings._paths.size() >= 5, "Deck has coherent, functional markings")
		else:
			_check(view._motifs.tile_set != null and rendered_stamps == map.room_floor_motifs.size(),
				"Render uses the material finish map")
			for cell in view._motifs.get_used_cells():
				var material := RoomMarkings.material_index(biome, map.room_floor_motifs[cell])
				var at := view._motifs.get_cell_atlas_coords(cell)
				_check(at.x + 4 * at.y == material, "Floor overlay matched the wrong natural finish")
		for path in view._room_markings._paths:
			for pixel: Vector2 in path["points"]:
				var cell := Vector2i((pixel / float(DungeonView.CELL)).floor())
				_check(map.is_surface(cell) and map.room_index_at.has(cell),
					"Marking escaped the actual room")
		_check(view._atlas != null and view._atlas.get_size() == Vector2(1024, 512), "Atlas missing or invalid")
		if view._atlas != null:
			var id := view._atlas.resource_path
			_check(not tested.has(id) and id.ends_with(ExplorationMap.KEYS[biome] + "-base.png"), "Wrong biome atlas")
			tested[id] = true
		_check(view._has_wall_caps and view._tiles.tile_set.has_source(1), "Missing orthographic wall cap atlas")
		if view._has_wall_caps:
			var walls := view._tiles.tile_set.get_source(1) as TileSetAtlasSource
			_check(walls.texture.get_size() == Vector2(512, 512), "Wall atlas covers all sixteen combinations")
		var dist := map.distances(map.start)
		var rendered_floor_count := 0
		for y in range(map.size.y):
			for x in range(map.size.x):
				var cell := Vector2i(x, y)
				var tile := view._tiles.get_cell_atlas_coords(cell)
				var source := view._tiles.get_cell_source_id(cell)
				var render_is_floor := source == 0 and tile.y == 0 and tile.x in [2, 3, 4]
				if biome == RoomCatalog.Biome.SPACEX:
					render_is_floor = render_is_floor or (source == 0 and tile.y in [1, 2] and tile.x >= 0 and tile.x < 6)
				elif biome in [RoomCatalog.Biome.BEAVER, RoomCatalog.Biome.LUMBER, RoomCatalog.Biome.OUTCAST]:
					render_is_floor = render_is_floor or source == 2
				_check(render_is_floor == map.is_surface(cell), "Visual tile does not match terrain")
				if tile != Vector2i(-1, -1):
					_check(source in [0, 2] if render_is_floor else source == 1,
						"Rendered wall used legacy facing art or wrong source")
				if source == 1:
					var expected := (
						int(map.is_surface(cell + Vector2i.UP))
						+ 2 * int(map.is_surface(cell + Vector2i.RIGHT))
						+ 4 * int(map.is_surface(cell + Vector2i.DOWN))
						+ 8 * int(map.is_surface(cell + Vector2i.LEFT))
					)
					_check(tile.x + 4 * tile.y == expected, "Wall omitted or invented a floor-facing rim")
				if map.is_floor(cell):
					rendered_floor_count += 1
					_check(dist[map.index(cell)] >= 0, "Isolated floor")
		_check(rendered_floor_count > 100, "Biome too small to explore")
		var route := ExplorationMap.route(world, map.exit)
		var walk_dist := map.movement_distances(map.start)
		_check(not route.is_empty() and route.size() == walk_dist[map.index(map.exit)], "No shortest movement route to stairs")
		_check(ExplorationMap.route(world, Vector2i.ZERO).is_empty(), "Wall accepted as a destination")
		var neighbor := _some_next(world)
		_check(neighbor != world.player.cell, "No walkable neighbor")
		# Drive the walk clock here instead of depending on wall time or CI FPS.
		game.set_process(false)
		var before := view._hero.position
		var screen := _screen_at(view, neighbor)
		_touch(0, screen, true)
		_touch(0, screen, false)
		await process_frame
		_check(world.player.cell == neighbor, "A touch tap failed to move exactly one cell")
		var landing := view._tile_position(neighbor)
		_check(view._hero.position.distance_to(landing) > 0.1, "Rendered character teleported")
		game._advance_route(0.055)
		_check(view._hero.position.distance_to(before) > 0.1 and view._hero.position.distance_to(landing) > 0.1,
			"No intermediate walking frame")
		game._advance_route(float(game._segment_duration) - float(game._segment_elapsed) + 0.001)
		_check(not game._route_active and view._hero.position.distance_to(landing) < 0.1, "Actor did not land on the tile center")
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
		if biome == 0:
			_test_route_timing(game, view, map)
			await _test_route_interruptions(game, view, map)
		game._route_to(map.exit)
		for step in range(map.size.x * map.size.y):
			if not game._route_active and game._path.is_empty():
				break
			game._advance_route(0.1)
		_check(world.player.cell == map.exit and world.map == map and not game._route_active
			and view.hero_visual_position().distance_to(view._tile_position(map.exit)) < 0.1,
			"Preview route did not finish in the tested biome")
		game._select_showcase_room(7)
		_check(map.room_at.get(world.player.cell, -1) == 7 and game._room_label.text.contains(RoomCatalog.title(biome, 7)),
			"Gallery controls did not find the eighth room")
		game._return_to_menu()
		_check(game._menu.visible and game._turns == null, "Could not return to menu")
	_check(tested.size() == RoomCatalog.KEYS.size(), "Not all biome atlases tested")
	game._seed_input.text = "42"
	game._start(false)
	await process_frame
	var ordinary: WorldState = game._turns.world
	var hall_count := ordinary.map.room_types.count(RoomDungeon.EMPTY_TYPE)
	var semantic_count := ordinary.map.room_types.size() - hall_count
	var starting_range := RoomDungeon.PHASE_COUNTS[0]
	_check(ordinary.map.biome == 0 and semantic_count >= starting_range.x and semantic_count <= starting_range.y \
			and hall_count >= 2, "Ordinary expedition lacks sparse themed chambers or actual vacant halls")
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


func _test_route_timing(game: Node, view: DungeonView, map: DungeonMap) -> void:
	var start := view.hero_visual_position()
	game._route_to(map.exit)
	_check(game._route_active and game._segment_accelerates and not game._segment_brakes, "Route did not accelerate only at its start")
	var half := float(game._segment_duration) * 0.5
	game._advance_route(half)
	_check(view.hero_visual_position().distance_to(start) < DungeonView.CELL * 0.48, "First half travelled too fast")
	const EPS := 0.006
	game._advance_route(half - EPS)
	var before_cell := view.hero_visual_position()
	var cell_center: Vector2 = game._segment_end
	game._advance_route(EPS * 2.0)
	var past_cell := view.hero_visual_position()
	_check(not game._segment_accelerates and not game._segment_brakes, "Intermediate cell has a fresh acceleration ramp")
	var step_distance := DungeonView.CELL * EPS / float(game.ROUTE_CELL_SECONDS)
	_check(absf(before_cell.distance_to(cell_center) - step_distance) < 0.08
		and absf(past_cell.distance_to(cell_center) - step_distance) < 0.08,
		"Speed was not conserved across an intermediate tile boundary")
	while not game._path.is_empty():
		game._advance_route(float(game._segment_duration) - float(game._segment_elapsed))
	_check(game._route_active and game._segment_brakes and not game._segment_accelerates, "Only the last tile should brake")
	game._advance_route(float(game._segment_duration) - float(game._segment_elapsed) - EPS)
	var at_end := view.hero_visual_position()
	_check(at_end.distance_to(view._tile_position(map.exit)) < step_distance * 0.5, "Last tile did not decelerate")
	game._advance_route(EPS)
	_check(not game._route_active and view.hero_visual_position().distance_to(view._tile_position(map.exit)) < 0.1,
		"Route animation did not settle on the destination")


func _test_route_interruptions(game: Node, view: DungeonView, map: DungeonMap) -> void:
	var world: WorldState = game._turns.world
	var original := world.player.cell
	# Timing samples skip real frames; place the camera on the actual actor
	# before injecting physical screen coordinates.
	view.focus_on(original)
	game._route_to(map.start)
	game._advance_route(0.04)
	var committed := world.player.cell
	_check(committed != original and game._route_active, "No committed step to interrupt")
	var screen := _screen_at(view, committed)
	var moved := screen + root.get_final_transform().basis_xform(Vector2(30, 20))
	_touch(0, screen, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = moved
	Input.parse_input_event(drag)
	_touch(0, moved, false)
	await process_frame
	_check(game._path.is_empty(), "Camera gesture must clear the remaining route")
	game._advance_route(0.3)
	_check(world.player.cell == committed and view.hero_visual_position().distance_to(view._tile_position(committed)) < 0.1,
		"Gesture should complete only the committed cell")
	game._route_to(map.start)
	game._advance_route(0.03)
	game._route_to(original)
	for step in range(map.size.x * map.size.y):
		if not game._route_active and game._path.is_empty():
			break
		game._advance_route(0.1)
	_check(world.player.cell == original and view.hero_visual_position().distance_to(view._tile_position(original)) < 0.1,
		"Retargeting during a segment followed the old path")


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
