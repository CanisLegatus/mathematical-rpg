extends SceneTree
## Capture the actual preview viewport and showcase interactions; requires a renderer.

var out := "/tmp/mrpg-spacex-captures"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames()
	root.get_texture().get_image().save_png(out + "/menu.png")
	game._start_preview(RoomCatalog.Biome.SPACEX)
	await _frames()
	var view: DungeonView = game._dungeon_view
	var world: WorldState = game._turns.world
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for i in range(world.map.room_types.size()):
		game._select_showcase_room(i)
		view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)
		await _frames()
		var frame := view._viewport.get_texture().get_image()
		var size := frame.get_size()
		var width := mini(size.x, 730)
		var patch := frame.get_region(Rect2i(Vector2i((size.x - width) / 2, (size.y - width) / 2), Vector2i(width, width)))
		patch.save_png("%s/room-%02d.png" % [out, i])
		if i in [0, 4, 6, 9, 11]:
			var target := world.map.objects[i]
			var approach := Vector2i(-1, -1)
			var best := INF
			var rim := target.footprint.grow(1)
			for y in range(rim.position.y, rim.end.y):
				for x in range(rim.position.x, rim.end.x):
					var at := Vector2i(x, y)
					var distance := float((at - world.player.cell).length_squared())
					if world.map.adjacent_object(at) == target and distance < best:
						approach = at
						best = distance
			assert(world.map.adjacent_object(approach) == target)
			world.player.cell = approach
			view.focus_on(world.player.cell)
			game._refresh()
			await _frames()
			root.get_texture().get_image().save_png("%s/full-%02d.png" % [out, i])
			if i in [0, 4, 6, 9, 11]:
				game._object_button.pressed.emit()
				assert(game._object_view.visible and game._object_view.object == target)
				game._object_view._inspect.pressed.emit()
				await _frames()
				root.get_texture().get_image().save_png("%s/object-%02d.png" % [out, i])
				game._object_view._back.pressed.emit()
				await _frames()
	print("SPACEX_CAPTURE_OK: " + out)
	quit()


func _frames() -> void:
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
