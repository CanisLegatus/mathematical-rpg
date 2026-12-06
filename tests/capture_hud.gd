extends SceneTree
## Capture the actual game viewport, with no image compositing.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.size = Vector2i(444, 888)
	root.add_child(game)
	await _frames(3)
	# Choose a real seeded expedition room with visible landings in the frame.
	var world: WorldState
	var best_seed := 0
	var best_score := -INF
	var best_cell := Vector2i.ZERO
	for seed in [8, 21, 33, 42, 51, 56, 76, 80, 99]:
		game._seed_input.text = str(seed)
		game._start(false)
		world = game._turns.world
		for i in range(4):
			world.descend()
		assert(world.map.biome == RoomCatalog.Biome.ARCHIVE)
		for target: FieldObject in world.map.objects:
			var rim := target.footprint.grow(1)
			for y in range(rim.position.y, rim.end.y):
				for x in range(rim.position.x, rim.end.x):
					var cell := Vector2i(x, y)
					if world.map.adjacent_object(cell) != target:
						continue
					var score := 0.0
					for dy in range(-13, 14):
						for dx in range(-6, 7):
							if world.map.is_surface(cell + Vector2i(dx, dy)):
								score += 1.0 if absi(dy) < 7 else 1.3
					if target.display_name() == "Большой корень":
						score += 12.0
					if score > best_score:
						best_score = score
						best_seed = seed
						best_cell = cell
	game._seed_input.text = str(best_seed)
	game._start(false)
	world = game._turns.world
	for i in range(4):
		world.descend()
	world.player.cell = best_cell
	game._refresh()
	await _frames(3)
	var view: DungeonView = game._dungeon_view
	var at := view._tile_position(world.player.cell)
	var area := Rect2(Vector2.ZERO, Vector2(world.map.size * DungeonView.CELL))
	view._camera.reset_to(at, area)
	await _frames(5)
	var original_cell := world.player.cell
	_click(game._hud_chip)
	assert(game._stats_panel.visible and not game._context.visible)
	await _frames(2)
	_click(game._stats_panel.find_child("CloseCharacterSheet", true, false))
	assert(not game._stats_panel.visible and game._context.visible)
	_click(game._object_button)
	assert(game._object_view.visible and not game._game.visible and world.player.cell == original_cell)
	game._close_object()
	await _frames(3)
	assert(game._object_button.is_visible_in_tree() and not game._stats_panel.visible)
	assert(view.size.is_equal_approx(game.size))
	var args := OS.get_cmdline_user_args()
	var out := "/tmp/MRPG-HUD.png" if args.is_empty() else args[0]
	assert(root.get_texture().get_image().save_png(out) == OK)
	print("HUD_CAPTURE_OK")
	quit()


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw


func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for state in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = position
		click.pressed = state
		root.push_input(click, true)
