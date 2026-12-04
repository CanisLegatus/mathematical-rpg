extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(yes: bool, message: String) -> void:
	if not yes:
		_failures += 1
		push_error(message)


func _run() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	for biome in [RoomCatalog.Biome.LUMBER, RoomCatalog.Biome.OUTCAST]:
		game._start_preview(biome)
		await process_frame
		var view: DungeonView = game._dungeon_view
		var map: DungeonMap = game._turns.world.map
		_check(map.biome == biome and map.objects.size() == 16 and map.room_types.size() == 16,
			"All sixteen dedicated rooms have actual objects")
		_check(map.enemy_spawns.is_empty() and game._turns.world.enemies.is_empty(), "Showcase is noncombat")
		_check(view._has_wall_caps and view._atlas.get_size() == Vector2(1024, 512), "Dedicated art is loaded")
		_check(view._motifs.get_used_cells().size() == map.room_floor_motifs.size(), "Room material textures are registered")
		_check(view._mist.visible == (biome == RoomCatalog.Biome.OUTCAST), "World haze only on Outcast maps")
		if view._mist.visible:
			var exit_point := view._tile_position(map.exit)
			_check(view._mist.material.get_shader_parameter(&"stairs_cell") == exit_point, "Stair landmark is not veiled")
			var here := view._tile_position(map.start)
			view._mist.track(here + Vector2(3, 5))
			_check(view._mist.material.get_shader_parameter(&"focus_cell") == here + Vector2(3, 5),
				"Fog clearance follows the hero in world coordinates")
		var image := view._features.get_image()
		var hashes: Dictionary[int, bool] = {}
		for kind in range(16):
			var object: FieldObject = map.objects[kind]
			_check(object.kind == kind and map.room_types[kind] == kind, "Object slot and room order")
			var crop := image.get_region(Rect2i(Vector2i(kind % 4, kind / 4) * 256, Vector2i(256, 256)))
			var rect := crop.get_used_rect()
			_check(rect.get_area() > 9000 and rect.get_area() < 65536, "Room prop is a separate transparent sprite")
			hashes[hash(crop.get_data())] = true
			var at := _approach(map, object)
			_check(at != Vector2i(-1, -1), "Room has orthogonal access to its prop")
			if at == Vector2i(-1, -1):
				continue
			game._turns.world.player.cell = at
			game._refresh()
			game._object_button.pressed.emit()
			_check(game._object_view.object == object, "Correct object opens")
			game._object_view._inspect.pressed.emit()
			var expected := FieldObject.LUMBER_INSPECTIONS[kind] if biome == RoomCatalog.Biome.LUMBER else FieldObject.OUTCAST_INSPECTIONS[kind]
			_check(game._object_view._description.text == expected, "Individual inspection text")
			game._object_view._back.pressed.emit()
		_check(hashes.size() == 16, "No repeated prop art")
		game._return_to_menu()
	game._seed_input.text = "42"
	game._start(false)
	var world: WorldState = game._turns.world
	for i in range(12):
		world.descend()
	_check(world.floor_number == 13 and world.map.biome == RoomCatalog.Biome.LUMBER, "Ordinary rotation reaches Lumber at floor 13")
	for i in range(2):
		world.descend()
	_check(world.floor_number == 15 and world.map.biome == RoomCatalog.Biome.OUTCAST, "Ordinary rotation reaches Outcast at floor 15")
	# Geometry can be solvable even if a generated closed door interrupts
	# the initial walkable route. Walls stay connected after opening or forcing all doors.
	for door: DungeonDoor in world.map.doors.values():
		if not door.passable():
			door.state = DungeonDoor.State.OPEN
	var dist := world.map.distances(world.map.start)
	_check(dist[world.map.index(world.map.exit)] > 0, "Outcast maze remains solvable after opening doors, with visual haze")
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("LUMBER_OUTCAST_OK: 32 room props inspected and normal rotation verified")
	quit(1 if _failures else 0)


func _approach(map: DungeonMap, target: FieldObject) -> Vector2i:
	var rim := target.footprint.grow(1)
	for y in range(rim.position.y, rim.end.y):
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if map.adjacent_object(cell) == target:
				return cell
	return Vector2i(-1, -1)
