extends SceneTree
## Capture the actual AtlasView inside the game's scene, not a visual mockup.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if not args.is_empty() else "/tmp/mrpg-atlas-capture"
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://capture-atlas-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await _frames(3)
	# Choose a deterministic example whose origin has both doors and a shaft.
	for seed in range(42, 500):
		var graph := WorldAtlas.new(seed)
		var links := graph.neighbors(WorldAtlas.ORIGIN)
		if links.size() >= 3 and Vector3i(WorldAtlas.ORIGIN.x, WorldAtlas.ORIGIN.y, 1) in links:
			game._seed_input.text = str(seed)
			break
	game._start()
	await _frames(3)
	var world: WorldState = game._turns.world
	var origin := world.coordinates
	var ordered := world.map.portals.keys()
	# Walk real routes to discover doors and reveal room geometry. Clear the
	# example's monsters so this visual capture terminates at the atlas scene.
	world.enemies.clear()
	game._refresh()
	for portal: Vector2i in ordered:
		if world.coordinates != origin:
			break
		var cycles := 0
		while cycles < 60 and world.coordinates == origin:
			cycles += 1
			var route := ExplorationMap.route(world, portal)
			if route.size() <= 2:
				break
			if world.map.portals.has(route[0]):
				break
			game._move(route[0] - world.player.cell)
	game._open_atlas()
	await _frames(6)
	_save(dir.path_join("global-portrait.png"))
	game._atlas_view._local_tab.pressed.emit()
	await _frames(6)
	_save(dir.path_join("local-portrait.png"))
	root.size = Vector2i(960, 540)
	game._atlas_view._world_tab.pressed.emit()
	await _frames(8)
	_save(dir.path_join("global-landscape.png"))
	game._return_to_menu()
	WorldState.clear_saved_expedition(game._save_path)
	print("ATLAS_CAPTURE_OK")
	quit()


func _save(path: String) -> void:
	assert(root.get_texture().get_image().save_png(path) == OK)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
