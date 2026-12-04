extends SceneTree
## Render-only smoke and media capture. Start with --fixed-fps 30 on a display.
const SAMPLE_ROOMS := [4, 4, 7, 8, 0, 7, 3, 5]
const EXPLORATION_SEED := 20261204
var out := "/tmp/mrpg-polish-capture"
var _frame_index := 0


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
	await _frames(3)
	for biome in range(RoomCatalog.KEYS.size()):
		game._start_preview(biome)
		game._select_showcase_room(SAMPLE_ROOMS[biome])
		_frame_room(game, SAMPLE_ROOMS[biome])
		await _frames(4)
		_save("biome-%d.jpg" % biome)
		game._return_to_menu()
		await _frames(1)

	for i in range(2):
		game._start_preview(RoomCatalog.Biome.SPACEX)
		var world: WorldState = game._turns.world
		world.map = RoomDungeon.generate(RoomCatalog.Biome.SPACEX, 1, [EXPLORATION_SEED, 499512][i], true)
		world.player.cell = world.map.start
		game._refresh()
		game._select_showcase_room(9)
		_frame_room(game, 9)
		await _frames(4)
		_save("loop-%d.jpg" % i)
		game._return_to_menu()
		await _frames(1)

	# Continuous live motion through a long route. Test taps use the same path
	# entry point as the gameplay tile signal; no pre-positioned tween frames.
	game._start_preview(RoomCatalog.Biome.SPACEX)
	var world: WorldState = game._turns.world
	var map := world.map
	game._select_showcase_room(0)
	var route := _long_walk(map)
	world.player.cell = route[0]
	game._refresh()
	game._dungeon_view.focus_on(route[0])
	await _frames(8)
	await _video(10)
	game._route_to(route[1])
	await _video(63)
	assert(world.player.cell == route[1], "Video route did not finish")
	await _capture_object(game, RoomCatalog.Biome.SPACEX, 11)
	await _capture_object(game, RoomCatalog.Biome.STARTER, 7)
	await _capture_object(game, RoomCatalog.Biome.COPPER, 0)
	await _capture_object(game, RoomCatalog.Biome.COPPER, 2)
	await _capture_fixture(game, RoomCatalog.Biome.STARTER, AmbientAnimations.Fx.FLAME)
	await _capture_fixture(game, RoomCatalog.Biome.SPACEX, AmbientAnimations.Fx.VENT)
	print("POLISH_CAPTURE_OK: %d motion/animation frames" % _frame_index)
	quit()


func _frame_room(game: Control, index: int) -> void:
	var map: DungeonMap = game._turns.world.map
	var bounds := map.room_bounds[index]
	var center := (Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * DungeonView.CELL
	var view: DungeonView = game._dungeon_view
	view._camera.reset_to(center, Rect2(Vector2.ZERO, Vector2(map.size * DungeonView.CELL)))
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for i in range(2):
		view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)


func _capture_object(game: Control, biome: int, kind: int) -> void:
	game._return_to_menu()
	game._start_preview(biome)
	game._select_showcase_room(kind)
	var world: WorldState = game._turns.world
	var target: FieldObject = world.map.objects[kind]
	var rim := target.footprint.grow(1)
	var done := false
	for y in range(rim.position.y, rim.end.y):
		for x in range(rim.position.x, rim.end.x):
			var cell := Vector2i(x, y)
			if world.map.adjacent_object(cell) == target:
				world.player.cell = cell
				done = true
				break
		if done:
			break
	assert(done)
	game._refresh()
	game._object_button.pressed.emit()
	assert(game._object_view.object == target)
	await _frames(3)
	await _video(48)


func _capture_fixture(game: Control, biome: int, kind: int) -> void:
	game._return_to_menu()
	game._start_preview(biome)
	var view: DungeonView = game._dungeon_view
	var map: DungeonMap = game._turns.world.map
	var near: Vector2 = view.hero_visual_position()
	var point := Vector2.INF
	var best := INF
	for node in view._decorations.get_children():
		var effect := node.get_child(-1)
		var entries: Array = effect.get("parts")
		var at: Vector2 = node.position
		var distance := near.distance_squared_to(at)
		if not entries.is_empty() and entries[0][0] == kind and distance < best:
			point = at
			best = distance
	assert(point != Vector2.INF, "No fixture to show for this biome")
	view._camera.reset_to(point, Rect2(Vector2.ZERO, Vector2(map.size * DungeonView.CELL)))
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	for i in range(5):
		view._camera.handle_pointer(wheel, Vector2(view._viewport.size) * 0.5)
	await _frames(3)
	await _video(36)


func _long_walk(map: DungeonMap) -> Array[Vector2i]:
	# Find a clear 7+ step line in the entry room, independent of the seed.
	var b := map.room_bounds[0]
	var best: Array[Vector2i] = [map.start, map.start]
	var length := -1
	var score := -1000
	for y in range(b.position.y, b.end.y):
		var first := -1
		for x in range(b.position.x, b.end.x + 1):
			var at := Vector2i(x, y)
			if x < b.end.x and map.is_floor(at) and map.room_index_at.get(at, -1) == 0:
				if first == -1:
					first = x
			elif first >= 0:
				var rank := (x - first) * 6 - absi(y - b.get_center().y) * 3
				if x - first >= 6 and rank > score:
					best = [Vector2i(first + 1, y), Vector2i(x - 2, y)]
					length = x - first
					score = rank
				first = -1
	assert(length >= 6, "No long clear line to show smooth walking")
	return best


func _save(name: String) -> void:
	var frame := root.get_texture().get_image()
	var result := frame.save_jpg(out.path_join(name), 0.93)
	assert(result == OK, "Could not write screenshot")


func _video(count: int) -> void:
	for i in range(count):
		await _frames(1)
		_save("frame-%04d.jpg" % _frame_index)
		_frame_index += 1


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
