extends SceneTree
## Run with a real renderer, not --headless, to capture the real game viewports.
var out := "/tmp/mrpg-room-captures"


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
	for biome in range(RoomCatalog.KEYS.size()):
		if not ResourceLoader.exists("res://assets/rooms/%s.png" % RoomCatalog.KEYS[biome]):
			continue
		game._start_preview(biome)
		await _frames()
		var view: DungeonView = game._dungeon_view
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		for i in range(16):
			game._select_showcase_room(i)
			view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)
			await _frames()
			var frame := view._viewport.get_texture().get_image()
			var size := Vector2i(frame.get_width(), frame.get_height())
			var width := mini(size.x, 730)
			var rect := Rect2i(Vector2i((size.x - width) / 2, (size.y - width) / 2), Vector2i(width, width))
			var patch := frame.get_region(rect)
			var room_number: int = game._turns.world.map.room_types[i]
			patch.save_png("%s/%d-%02d.png" % [out, biome, room_number])
			if i in [0, 7, 11] and biome in [0, 2]:
				root.get_texture().get_image().save_png("%s/full-%d-%02d.png" % [out, biome, room_number])
		game._return_to_menu()
	print("Captured room showcases to " + out)
	quit()


func _frames() -> void:
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
