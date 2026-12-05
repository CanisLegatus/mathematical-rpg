extends SceneTree

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(420, 840)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://field-fog-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	var map := DungeonMap.new(Vector2i(17, 11))
	map.biome = RoomCatalog.Biome.STARTER
	map.start = Vector2i(4, 5)
	map.exit = WorldState.NO_EXIT
	for x in range(1, 15):
		map.carve(Vector2i(x, 5))
	for y in range(2, 9):
		for x in range(7, 15):
			map.carve(Vector2i(x, y))
	var threshold := Vector2i(6, 5)
	var door := DungeonDoor.new(threshold, Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	map.add_door(door)
	var enemy := EnemyState.new(game.SKELETON, Vector2i(8, 5), 1, false, game.BALANCE)
	world.map = map
	world.player.cell = map.start
	world.enemies.assign([enemy])
	world._residents[world.coordinates] = {"map": map, "enemies": world.enemies}
	world._known_cells.clear()
	world._known_doors.clear()
	world.reveal_from_player()
	game._refresh()
	var view: DungeonView = game._dungeon_view
	var fog := view._fog
	_check(fog.sees(threshold) and not fog.sees(enemy.cell) and not view._enemy_sprites[0].visible,
		"Closed door is visible while enemy behind it is hidden")
	_check(fog._image.get_pixelv(enemy.cell).a > 0.99 and fog._image.get_pixelv(threshold).a < 0.01,
		"Fog renders visited door and fully covers unseen floor")
	_check(fog._transition.get_pixelv(enemy.cell).b == 1.0,
		"Never-seen tiles use the shader's always opaque branch")
	_check(ExplorationMap.charted_route(world, enemy.cell).is_empty(), "A hidden enemy cannot be selected as a destination")
	game._route_to(enemy.cell)
	_check(game._path.is_empty() and not game._route_active, "Tapping darkness doesn't plot a route")
	door.state = DungeonDoor.State.OPEN
	world.reveal_from_player()
	game._refresh()
	_check(fog.sees(enemy.cell) and view._enemy_sprites[0].visible and fog._image.get_pixelv(enemy.cell).a < 0.01,
		"Open doorway reveals enemy on the ray")
	var reveal := fog._transition.get_pixelv(enemy.cell)
	_check(reveal.r == 1.0 and reveal.g == 0.0 and reveal.b == 0.0 and fog._blend == 0.0,
		"A revealed tile starts fully shaded and fades independently of exact live sight")
	await create_timer(FieldFog.TRANSITION_SECONDS * 0.48).timeout
	_check(fog._blend > 0.0 and fog._blend < 1.0, "Exploration shade traverses intermediate alpha")
	await create_timer(FieldFog.TRANSITION_SECONDS).timeout
	_check(fog._blend == 1.0 and not fog.is_processing(), "Feather animation stops once settled")
	# A slow/diagonal step can finish the previous fade before the next
	# revision restarts the shared shader clock. Old revealed cells must
	# not jump back to the dark start of their previous transition.
	var stable := Vector2i(8, 5)
	world.player.cell += Vector2i.RIGHT
	world.reveal_from_player()
	game._refresh()
	_check(fog.sees(stable) and fog.sees(Vector2i(11, 5)) and fog._blend < 1.0,
		"The next visibility revision starts a new fade while the old tile is still in view")
	var settled := fog._transition.get_pixelv(stable)
	_check(lerpf(settled.r, settled.g, fog._blend) < 0.01,
		"Settled visible floor never jumps dark when another tile starts fading")
	_check(fog._transition.get_pixelv(Vector2i(11, 5)).r > 0.99,
		"Genuinely new tiles still start dark and feather in")
	# Reset to the fixture's original view before the remaining sight checks.
	world.player.cell = map.start
	world.reveal_from_player()
	game._refresh()
	await create_timer(FieldFog.TRANSITION_SECONDS * 1.25).timeout
	_check(not fog.sees(Vector2i(11, 5)) and not fog.sees(Vector2i(7, 2)),
		"Opening a doorway does not reveal the whole room, through a jamb or beyond range")
	_check(map.is_floor(Vector2i(7, 3)) and not world._visible_from(Vector2i(5, 5), Vector2i(7, 3)),
		"Two walls at a corner prevent a diagonal sight leak")
	for y in range(2, 9):
		for x in range(7, 15):
			var probe := Vector2i(x, y)
			_check(world._visible_from(map.start, probe) == world._visible_from(probe, map.start),
				"Sight between transparent cells is reciprocal")
	world.player.cell = Vector2i(14, 5)
	door.state = DungeonDoor.State.LOCKED # Simulate a change out of sight.
	enemy.cell = Vector2i(7, 5)
	world.reveal_from_player()
	game._refresh()
	_check(world.explored_cells().has(threshold) and not fog.sees(threshold)
		and absf(fog._image.get_pixelv(threshold).a - FieldFog.MEMORY.a) < 1.0 / 255.0,
		"Leaving sight leaves a visible but subdued map memory")
	var memory := fog._transition.get_pixelv(threshold)
	_check(memory.r == 0.0 and memory.g < 0.65 and memory.g > 0.50 and memory.b == 0.0,
		"Known tiles ease from live to readable remembered shade")
	_check(not view._enemy_sprites[0].visible and fog._image.get_pixelv(enemy.cell).a > 0.55,
		"An enemy on explored floor outside sight isn't rendered")
	_check(world.remembered_doors().get(threshold) == DungeonDoor.State.OPEN
		and view._door_sprites[threshold]._state == DungeonDoor.State.OPEN,
		"Remembered door does not reveal remote changes")
	game._open_atlas()
	game._atlas_view._local_tab.pressed.emit()
	_check(game._atlas_view._surface._in_sight.has(world.player.cell)
		and not game._atlas_view._surface._in_sight.has(threshold)
		and game._atlas_view._surface._remembered_doors.get(threshold) == DungeonDoor.State.OPEN,
		"Local atlas separates present sight from remembered state")
	_check(world.save_expedition(0, game._save_path) == OK, "Save test expedition")
	var loaded := WorldState.load_expedition(game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE, game._save_path)
	_check(not loaded.is_empty() and loaded["world"].remembered_doors().get(threshold) == DungeonDoor.State.OPEN
		and loaded["world"].map.door_at(threshold).state == DungeonDoor.State.LOCKED,
		"Save keeps the door state last seen separately from the real door state")
	game._atlas_view.closed.emit()
	world.player.cell = Vector2i(5, 5)
	enemy.hp = 0
	world.reveal_from_player()
	game._refresh()
	game._use_door(true)
	_check(door.state == DungeonDoor.State.BROKEN and not fog.sees(Vector2i(8, 5))
		and game._door_strike_pending, "The shoulder wind-up doesn't uncover the room before impact")
	await create_timer(0.65).timeout
	_check(fog.sees(Vector2i(8, 5)) and not game._door_strike_pending, "Impact uncovers only the newly visible tiles")
	# Let the headless audio mixer retire playback before removing the scene.
	await create_timer(DoorBurst.IMPACT_SFX.get_length() + 0.1).timeout
	var hall := DungeonMap.new(Vector2i(19, 19))
	for y in range(1, 18):
		for x in range(1, 18):
			hall.carve(Vector2i(x, y))
	world.map = hall
	world.player.cell = Vector2i(9, 9)
	world.reveal_from_player()
	for direction: Vector2i in DungeonMap.DIRECTIONS:
		_check(world.visible_cells().has(world.player.cell + direction * 6)
			and not world.visible_cells().has(world.player.cell + direction * 7),
			"The open hall has a radius of six tiles in every cardinal direction")
	for diagonal: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		_check(world.visible_cells().has(world.player.cell + diagonal * 4)
			and not world.visible_cells().has(world.player.cell + diagonal * 5),
			"The circular radius reaches four diagonal cells, not five")
	# End of a corridor: the visible walls meet on a diagonal tile, but
	# a separate floor beyond the rock must not be uncovered with it.
	var dead_end := DungeonMap.new(Vector2i(12, 10))
	dead_end.biome = RoomCatalog.Biome.STARTER
	dead_end.start = Vector2i(4, 4)
	dead_end.exit = WorldState.NO_EXIT
	for tile: Vector2i in [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(6, 5)]:
		dead_end.carve(tile)
	world.map = dead_end
	world.player.cell = dead_end.start
	world.enemies.clear()
	world._known_cells.clear()
	world.reveal_from_player()
	game._refresh()
	var wall_tip := Vector2i(5, 5)
	_check(not dead_end.is_surface(wall_tip) and fog.sees(wall_tip) and world.explored_cells().has(wall_tip),
		"The corner wall tile joins the two visible faces instead of staying black")
	_check(not fog.sees(Vector2i(6, 5)) and not world.explored_cells().has(Vector2i(6, 5)),
		"Showing a wall corner cannot open sight to floor behind it")

	var furnished := DungeonMap.new(Vector2i(13, 10))
	furnished.biome = RoomCatalog.Biome.STARTER
	furnished.start = Vector2i(4, 4)
	furnished.exit = WorldState.NO_EXIT
	for x in range(3, 8):
		furnished.carve(Vector2i(x, 4))
	furnished.carve(Vector2i(9, 4))
	var prop := Vector2i(6, 4)
	var bed := FieldObject.new(RoomCatalog.Biome.STARTER, 0, 14, Rect2i(prop, Vector2i.ONE))
	furnished.add_object(bed)
	world.map = furnished
	world.player.cell = furnished.start
	world._known_cells.clear()
	world.reveal_from_player()
	game._refresh()
	_check(fog.sees(prop) and fog.sees(Vector2i(7, 4)) and fog.sees(Vector2i(8, 4)),
		"Furniture does not cast a missing-tile shadow over the floor and wall behind it")
	_check(not furnished.can_step(Vector2i(5, 4), prop), "Furniture remains solid for movement")
	_check(not fog.sees(Vector2i(9, 4)) and not world.explored_cells().has(Vector2i(9, 4)),
		"The wall behind furniture still blocks sight of the far side")
	game._start_preview(RoomCatalog.Biome.STARTER)
	_check(not view._fog.visible, "Biome showcase stays fully lit")
	game.queue_free()
	WorldState.clear_saved_expedition(game._save_path)
	await process_frame
	if _failures == 0:
		print("FIELD_FOG_OK: %d checks" % _checks)
	quit(int(_failures > 0))
