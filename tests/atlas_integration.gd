extends SceneTree
## Covers the player-facing entry points without modifying a real save.

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://atlas-integration-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	await process_frame
	var world: WorldState = game._turns.world
	_check(world.global_map != null, "Normal run did not use the global generator")
	var coords := world.coordinates
	var before_cell := world.player.cell
	var before_turn: int = game._turns.turn_count
	var before_generated := world.generated_sector_count()
	_check(before_generated == 1, "New run materialized another dungeon")
	_check(game._atlas_button.visible, "Normal HUD has no map entry point")
	game._atlas_button.pressed.emit()
	await process_frame
	_check(game._atlas_view.visible and not game._game.visible and not game._dungeon_view._input_enabled,
		"Atlas opened without suspending dungeon input")
	var atlas: AtlasView = game._atlas_view
	_check(atlas._layer == coords.z and not atlas._local, "Atlas did not open on the hero layer")
	atlas._layer_buttons[4].pressed.emit()
	_check(atlas._layer != coords.z, "Layer button did not browse to another depth")
	_check(atlas._name.text == "Неизвестный сектор" and not atlas._connections.visible,
		"Unexplored depth disclosed sector data")
	atlas._local_tab.pressed.emit()
	_check(atlas._local, "Local tab did not show the actual current map")
	atlas._world_tab.pressed.emit()
	_check(not atlas._local, "World tab did not return to the global slice")
	atlas._home.pressed.emit()
	_check(atlas._layer == coords.z and atlas._selected == coords, "Centering did not restore player's map location")
	var arrow := Vector2i.RIGHT
	game._move(arrow)
	_check(world.coordinates == coords and world.player.cell == before_cell and game._turns.turn_count == before_turn,
		"Gameplay changed while the atlas was open")
	_check(world.generated_sector_count() == before_generated, "Opening atlas generated another dungeon")
	game._atlas_view.closed.emit()
	_check(game._game.visible and game._dungeon_view._input_enabled, "Closing atlas did not resume field input")
	game._atlas_button.pressed.emit()
	atlas._layer_buttons[4].pressed.emit()
	atlas.closed.emit()
	game._atlas_button.pressed.emit()
	_check(atlas._layer == coords.z and atlas._selected == coords,
		"Reopened atlas remembered browsing depth instead of current location")
	atlas.closed.emit()
	world.enemies.clear()
	game._refresh()
	var seen_before := world.explored_cells().size()
	for i in range(3):
		for dir: Vector2i in DungeonMap.DIRECTIONS:
			if world.map.is_floor(world.player.cell + dir) and not world.map.portals.has(world.player.cell + dir):
				game._move(dir)
				break
	_check(game._turns.turn_count > before_turn, "Movement did not commit any turns")
	var saved_cell := world.player.cell
	var saved_fog := world.explored_cells().duplicate()
	var saved_turns: int = game._turns.turn_count
	_check(saved_fog.size() >= seen_before, "Local exploration did not accumulate")
	game._return_to_menu()
	_check(game._resume_button.visible, "Exit to menu did not create a resumable save")
	game._resume_button.pressed.emit()
	await process_frame
	_check(game._turns != null and game._turns.world.coordinates == coords
		and game._turns.world.player.cell == saved_cell, "Resume did not restore actual player location")
	_check(game._turns.world.explored_cells() == saved_fog and game._turns.turn_count == saved_turns,
		"Resume lost exploration or turn count")
	# A floor tap beside a portal may still use the legal diagonal, but
	# must not pick that portal as an intermediate step.
	var sample := WorldState.new(89, game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE)
	sample.map = DungeonMap.new(Vector2i(7, 7))
	for y in range(1, 6):
		for x in range(1, 6):
			sample.map.carve(Vector2i(x, y))
	sample.enemies.clear()
	sample.player.cell = Vector2i(2, 2)
	var gateway := Vector2i(3, 2)
	sample.map.portals[gateway] = Vector3i(3, 2, 0)
	_check(ExplorationMap.route(sample, Vector2i(3, 3)) == [Vector2i(3, 3)],
		"Gate on a flank incorrectly prohibited a diagonal")
	var around := ExplorationMap.route(sample, Vector2i(4, 2))
	_check(not around.is_empty() and gateway not in around,
		"Unrelated route entered an automatic gateway")
	_check(ExplorationMap.route(sample, gateway) == [gateway], "Explicit tap could not target a gateway")
	game._return_to_menu()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("ATLAS_INTEGRATION_OK")
	quit(int(_failures > 0))
