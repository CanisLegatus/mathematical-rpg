extends SceneTree
## Capture the two newest gallery biomes with the real renderer and fog.

var _out := "/tmp/mrpg-mists-capture"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(3)
	var selected := "" if args.size() < 2 else args[1]
	var captured := 0
	for biome in [RoomCatalog.Biome.LUMBER, RoomCatalog.Biome.OUTCAST]:
		var key := RoomCatalog.KEYS[biome]
		if not selected.is_empty() and key != selected:
			continue
		captured += 16
		game._start_preview(biome)
		await _frames(3)
		var view: DungeonView = game._dungeon_view
		var world: WorldState = game._turns.world
		assert(world.map.biome == biome and world.map.objects.size() == 16)
		for kind in range(16):
			game._select_showcase_room(kind)
			await _frames(2)
			_frame_room(view, world.map, kind, true)
			await _frames(4)
			var field := view._viewport.get_texture().get_image()
			var s := field.get_size()
			var width := mini(s.x, 764)
			var region := Rect2i((s - Vector2i(width, width)) / 2, Vector2i(width, width))
			assert(field.get_region(region).save_png(_out.path_join("%s-room-%02d.png" % [key, kind])) == OK)
			var chosen := [3, 9] if biome == RoomCatalog.Biome.LUMBER else [0, 4, 11, 15]
			if kind not in chosen:
				continue
			var object: FieldObject = world.map.objects[kind]
			world.player.cell = _approach(world.map, object)
			game._refresh()
			view.focus_on(world.player.cell)
			_frame_room(view, world.map, kind, false)
			await _frames(3)
			_save("%s-full-%02d.png" % [key, kind])
			game._object_button.pressed.emit()
			assert(game._object_view.object == object)
			game._object_view._inspect.pressed.emit()
			await _frames(3)
			_save("%s-object-%02d.png" % [key, kind])
			game._object_view._back.pressed.emit()
			await _frames(2)
		if biome == RoomCatalog.Biome.OUTCAST:
			await _fog_video(game, view, world)
		game._return_to_menu()
		await _frames(2)
	print("MISTS_CAPTURE_OK: %d rooms" % captured)
	quit()


func _frame_room(view: DungeonView, map: DungeonMap, kind: int, zoom_out: bool) -> void:
	var room: Rect2i = map.room_bounds[kind]
	var at := (Vector2(room.position) + Vector2(room.size) * 0.5) * DungeonView.CELL
	var area := Rect2(Vector2.ZERO, Vector2(map.size * DungeonView.CELL))
	view._camera.reset_to(at, area)
	view._camera._manual_until_ms = Time.get_ticks_msec() + 3000
	if not zoom_out:
		return
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for i in range(2):
		view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)


func _fog_video(game: Control, view: DungeonView, world: WorldState) -> void:
	var frame := 0
	for kind in [0, 4, 15]:
		game._select_showcase_room(kind)
		_frame_room(view, world.map, kind, true)
		await _frames(6)
		for i in range(44):
			await _frames(1)
			var image := root.get_texture().get_image()
			assert(image.save_jpg(_out.path_join("fog-%04d.jpg" % frame), 0.93) == OK)
			frame += 1
	print("MISTS_VIDEO_OK: %d frames" % frame)


func _approach(map: DungeonMap, target: FieldObject) -> Vector2i:
	var rim := target.footprint.grow(1)
	for y in range(rim.position.y, rim.end.y):
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if map.adjacent_object(cell) == target:
				return cell
	assert(false, "Missing approach")
	return map.start


func _save(name: String) -> void:
	assert(root.get_texture().get_image().save_png(_out.path_join(name)) == OK)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
