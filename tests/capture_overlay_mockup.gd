extends SceneTree
## Capture the real dungeon without HUD as the background for a design mockup.
## This does not change the actual interface of the game.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.size = Vector2i(444, 888)
	root.add_child(game)
	await process_frame
	await RenderingServer.frame_post_draw
	game._start_preview(RoomCatalog.Biome.ARCHIVE)
	game._select_showcase_room(7)
	var view: DungeonView = game._dungeon_view
	var world: WorldState = game._turns.world
	var room := world.map.room_bounds[7]
	var at := (Vector2(room.position) + Vector2(room.size) * 0.5) * DungeonView.CELL
	await process_frame
	view._viewport.size = Vector2i(888, 1776)
	var world_area := Rect2(Vector2.ZERO, Vector2(world.map.size * DungeonView.CELL))
	view._camera.reset_to(at - Vector2(0, 40), world_area)
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var image := view._viewport.get_texture().get_image()
	image.resize(444, 888, Image.INTERPOLATE_LANCZOS)
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/mrpg-overlay-field.png" if args.is_empty() else args[0]
	assert(image.save_png(out) == OK)
	var target: FieldObject = world.map.objects[7]
	var rim := target.footprint.grow(1)
	for y in range(rim.position.y, rim.end.y):
		var found := false
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if world.map.adjacent_object(cell) == target:
				world.player.cell = cell
				view.focus_on(cell)
				view._camera.reset_to(at - Vector2(0, 40), world_area)
				found = true
				break
		if found:
			break
	for i in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	var near := view._viewport.get_texture().get_image()
	near.resize(444, 888, Image.INTERPOLATE_LANCZOS)
	assert(near.save_png(out.get_basename() + "-near.png") == OK)
	print("OVERLAY_BACKGROUND_OK")
	quit()
