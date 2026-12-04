extends SceneTree
## Actual game renders for all 16 room profiles, plus large 2×2 objects.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/mrpg-beaver-capture" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(3)
	game._start_preview(RoomCatalog.Biome.BEAVER)
	await _frames(3)
	var view: DungeonView = game._dungeon_view
	var world: WorldState = game._turns.world
	assert(world.map.biome == RoomCatalog.Biome.BEAVER and world.map.objects.size() == 16)
	for kind in range(16):
		game._select_showcase_room(kind)
		await _frames(3)
		var room: Rect2i = world.map.room_bounds[kind]
		var at := (Vector2(room.position) + Vector2(room.size) * 0.5) * DungeonView.CELL
		var area := Rect2(Vector2.ZERO, Vector2(world.map.size * DungeonView.CELL))
		view._camera.reset_to(at, area)
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		for i in range(2):
			view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)
		await _frames(4)
		var field := view._viewport.get_texture().get_image()
		var s := field.get_size()
		var width := mini(s.x, 764)
		var region := Rect2i((s - Vector2i(width, width)) / 2, Vector2i(width, width))
		assert(field.get_region(region).save_png(out.path_join("room-%02d.png" % kind)) == OK)
		if kind not in [1, 7, 12, 15]:
			continue
		var object: FieldObject = world.map.objects[kind]
		world.player.cell = _approach(world.map, object)
		game._refresh()
		view.focus_on(world.player.cell)
		await _frames(3)
		assert(root.get_texture().get_image().save_png(out.path_join("full-%02d.png" % kind)) == OK)
		game._object_button.pressed.emit()
		assert(game._object_view.object == object)
		game._object_view._inspect.pressed.emit()
		await _frames(4)
		assert(root.get_texture().get_image().save_png(out.path_join("object-%02d.png" % kind)) == OK)
		game._object_view._back.pressed.emit()
		await _frames(2)
	print("BEAVER_CAPTURE_OK: 16 rooms")
	quit()


func _approach(map: DungeonMap, target: FieldObject) -> Vector2i:
	var rim := target.footprint.grow(1)
	for y in range(rim.position.y, rim.end.y):
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if map.adjacent_object(cell) == target:
				return cell
	assert(false, "Missing approach")
	return map.start


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
