extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	if not value:
		_failures += 1
		push_error(label)


func _run() -> void:
	root.size = Vector2i(420, 840)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	game._start_preview(0)
	await process_frame
	var world: WorldState = game._turns.world
	var map := world.map
	_check(map.objects.size() == 16 and game._dungeon_view._objects.get_child_count() == 32, "Objects are separate render entities")
	for object in map.objects:
		var usable := false
		for i in range(-1, object.footprint.size.y + 1):
			for j in range(-1, object.footprint.size.x + 1):
				var tile := object.footprint.position + Vector2i(j, i)
				if object.footprint.has_point(tile):
					_check(map.is_surface(tile) and not map.is_floor(tile) and map.object_at(tile) == object,
						"Object should occupy a solid floor cell, not a wall")
				elif map.is_floor(tile) and object.is_adjacent(tile):
					usable = true
		_check(usable, "Every object needs an accessible orthogonal approach")
	var chest: FieldObject = map.objects[11]
	var near := _find_tile(map, chest, true)
	var far := _find_tile(map, chest, false)
	_check(near != Vector2i(-1, -1) and far != Vector2i(-1, -1), "Could not choose test player positions")
	world.player.cell = far
	game._refresh()
	_check(not game._object_button.visible, "Distant player sees an interaction prompt")
	game._open_nearby_object()
	_check(not game._object_view.visible, "Distant player opened the screen")

	world.player.cell = near
	game._refresh()
	_check(game._object_button.visible and game._status.text.contains("Сундук"), "Nearby chest not exposed in exploration")
	game._object_button.pressed.emit()
	_check(game._object_view.visible and not game._game.visible and game._object_view.object == chest,
		"Button did not open a separate object screen")
	game._move(Vector2i.UP)
	_check(world.player.cell == near, "Movement leaked under object screen")
	game._object_view._inspect.pressed.emit()
	_check(game._object_view._description.text.contains("монеты"), "Inspect did not show chest details")
	game._object_view._back.pressed.emit()
	_check(game._game.visible and not game._object_view.visible and game._object_button.visible,
		"Back did not restore the map and its eligible prompt")
	_check(world.player.cell == near and game._turns.turn_count == 0, "Opening or inspecting consumed a turn")
	# Increasing door density must not hide an interactable right beside one.
	for axis: Vector2i in DungeonMap.DIRECTIONS:
		var threshold := near + axis
		if not map.is_floor(threshold):
			continue
		var shared := DungeonDoor.new(threshold, axis, DungeonDoor.State.CLOSED)
		map.add_door(shared)
		game._refresh()
		await process_frame
		_check(game._object_button.is_visible_in_tree() and game._door_main_button.is_visible_in_tree()
			and game._door_break_button.is_visible_in_tree(), "Object and door actions remain simultaneously available")
		_check(game._door_actions.get_global_rect().end.x <= root.get_visible_rect().end.x,
			"Three nearby actions fit in the viewport")
		shared.state = DungeonDoor.State.LOCKED
		game._refresh()
		_check(game._status.text == "Дверь заперта" and not game._door_main_button.is_visible_in_tree()
			and game._door_break_button.is_visible_in_tree(), "Locked door offers only forcing, not opening")
		map.doors.erase(threshold)
		break
	game._return_to_menu()
	game._start_preview(RoomCatalog.Biome.SPACEX)
	await process_frame
	world = game._turns.world
	map = world.map
	_check(map.objects.size() == 16, "Fifth biome is missing objects")
	var expected_effects := 0
	for object in map.objects:
		if not AmbientAnimations.recipe(object.biome, object.kind).is_empty():
			expected_effects += 1
	_check(expected_effects > 6 and game._dungeon_view._ambient_objects.get_child_count() == expected_effects,
		"Map effects are registered separately on the appropriate objects")
	var expected_cars := {4: "Tesla Model 3", 6: "Cybertruck у Supercharger", 9: "Tesla Model Y на станции Loop"}
	for kind in expected_cars:
		_check(map.objects[kind].display_name() == expected_cars[kind],
			"Vehicle must match the room and visible inspection name")

	for object in map.objects:
		var texture: Texture2D = game._dungeon_view.object_texture(object)
		_check(texture != null and texture.get_size() == Vector2(256, 256), "Object needs separate 2×2 art")
		var approach := _find_tile(map, object, true)
		_check(approach != Vector2i(-1, -1), "Object in fifth biome has no approach")
		world.player.cell = approach
		game._refresh()
		game._object_button.pressed.emit()
		_check(game._object_view.object == object and game._object_view.visible, "Wrong SpaceX object opened")
		_check((game._object_view._ambient != null) == not AmbientAnimations.recipe(object.biome, object.kind).is_empty(),
			"Interaction scene does not show the same optical components")
		game._object_view._inspect.pressed.emit()
		_check(game._object_view._description.text == FieldObject.SPACE_INSPECTIONS[object.kind],
			"SpaceX object is missing its specific inspection")
		game._object_view._back.pressed.emit()
		_check(world.player.cell == approach and game._turns.turn_count == 0,
			"Object inspection must not advance space exploration")
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("OBJECT_INTERACTION_OK")
	quit(0 if _failures == 0 else 1)


func _find_tile(map: DungeonMap, target: FieldObject, approach: bool) -> Vector2i:
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			if not map.is_floor(cell):
				continue
			var chosen := map.adjacent_object(cell)
			if (approach and chosen == target) or (not approach and chosen == null):
				return cell
	return Vector2i(-1, -1)
