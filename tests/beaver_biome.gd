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
	game._start_preview(RoomCatalog.Biome.BEAVER)
	await process_frame
	var map: DungeonMap = game._turns.world.map
	var view: DungeonView = game._dungeon_view
	_check(map.biome == RoomCatalog.Biome.BEAVER and map.objects.size() == 16, "16 unique rooms in Beaver gallery")
	_check(map.enemy_spawns.is_empty(), "Peaceful showcase must not start fights")
	_check(view._has_wall_caps and view._atlas.get_size() == Vector2(1024, 512), "Beaver base and wall artwork loaded")
	_check(view._motifs.get_used_cells().size() == map.room_floor_motifs.size(), "Every material stamp has a valid tile")
	_check(view._residents.get_child_count() == 3, "Three environmental beaver sprites should be visible across the sample")
	for sprite in view._residents.get_children():
		var cell: Vector2i = sprite.get_meta(&"cell")
		_check(map.is_floor(cell) and map.object_at(cell) == null, "Environmental character must not occupy collision")
	var image := view._features.get_image()
	var hashes: Dictionary[int, bool] = {}
	for kind in range(16):
		var object: FieldObject = map.objects[kind]
		_check(object.kind == kind and map.room_types[kind] == kind, "Room and atlas order agree")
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
		_check(game._object_view._description.text == FieldObject.BEAVER_INSPECTIONS[kind], "Individual text is read from the room kind")
		game._object_view._back.pressed.emit()
	_check(hashes.size() == 16, "No repeated prop art")
	game._return_to_menu()
	game._seed_input.text = "42"
	game._start(false)
	var world: WorldState = game._turns.world
	for i in range(10):
		world.descend()
	_check(world.floor_number == 11 and world.map.biome == RoomCatalog.Biome.BEAVER, "Regular run reaches the sixth biome")
	var progress := world.map.distances(world.map.start)
	_check(progress[world.map.index(world.map.exit)] > 0, "Exit is reachable in ordinary beaver floor")
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("BEAVER_BIOME_OK")
	quit(1 if _failures else 0)


func _approach(map: DungeonMap, target: FieldObject) -> Vector2i:
	var rim := target.footprint.grow(1)
	for y in range(rim.position.y, rim.end.y):
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if map.adjacent_object(cell) == target:
				return cell
	return Vector2i(-1, -1)
