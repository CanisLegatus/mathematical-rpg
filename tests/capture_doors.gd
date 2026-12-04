extends SceneTree
## Capture actual GUI actions and hinge motion in a generated expedition.

var _out := "/tmp/mrpg-door-capture"
var _frame := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://capture-doors-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await _frames(3)
	game._seed_input.text = "42"
	game._start()
	await _frames(3)
	var world: WorldState = game._turns.world
	var selected: DungeonDoor
	var approach := Vector2i.ZERO
	for door: DungeonDoor in world.map.doors.values():
		if world.map.portals.has(door.cell) or door.state != DungeonDoor.State.CLOSED:
			continue
		for delta: Vector2i in [door.axis, -door.axis]:
			var p := door.cell + delta
			if world.map.is_floor(p) and not world.map.portals.has(p):
				selected = door
				approach = p
				break
		if selected != null:
			break
	if selected == null:
		push_error("No accessible generated closed door for the capture")
		quit(1)
		return
	for enemy in world.enemies:
		enemy.hp = 0
	world.player.cell = approach
	world.reveal_from_player()
	game._refresh()
	var view: DungeonView = game._dungeon_view
	view.focus_on(approach)
	var area := Rect2(Vector2.ZERO, Vector2(world.map.size * DungeonView.CELL))
	view._camera.reset_to(view._tile_position(selected.cell), area)
	view._camera._manual_until_ms = Time.get_ticks_msec() + 12000
	var zoom := InputEventMouseButton.new()
	zoom.button_index = MOUSE_BUTTON_WHEEL_UP
	zoom.pressed = true
	for i in range(3):
		view._camera.handle_pointer(zoom, Vector2(view._viewport.size) * 0.5)
	await _frames(10)
	var sprite: DungeonDoorView = view._door_sprites[selected.cell]
	assert(game._door_main_button.text == "Открыть" and game._door_break_button.is_visible_in_tree())
	_save("closed.png")
	await _record(9)
	_click(game._door_main_button)
	assert(selected.state == DungeonDoor.State.OPEN)
	await _record(5)
	assert(absf(sprite._hinge.rotation) > 0.02 and absf(sprite._hinge.rotation) < DungeonDoorView.OPEN_ANGLE - 0.02)
	assert(sin(sprite._hinge.rotation) * Vector2(selected.cell - world.player.cell).rotated(-sprite.rotation).y > 0.0)
	_save("opening.png")
	await _record(17)
	assert(is_equal_approx(absf(sprite._hinge.rotation), DungeonDoorView.OPEN_ANGLE))
	_save("open.png")
	_click(game._door_main_button)
	assert(selected.state == DungeonDoor.State.CLOSED)
	await _record(19)
	assert(is_zero_approx(sprite._hinge.rotation))
	var hud_before := root.get_texture().get_image().get_pixel(24, 21)
	var hit_from := world.player.cell
	var before_charge: Vector2 = view.hero_visual_position()
	var impact_center: Vector2 = view._tile_position(selected.cell)
	var old_turn: int = game._turns.turn_count
	var old_sector := world.coordinates
	_click(game._door_break_button)
	assert(selected.state == DungeonDoor.State.BROKEN and world.player.cell == selected.cell
		and world.coordinates == old_sector and game._turns.turn_count == old_turn + 1)
	assert(is_instance_valid(sprite._burst) and not sprite._leaf.visible and world.map.is_floor(selected.cell))
	assert(view.hero_visual_position().is_equal_approx(before_charge) and game._door_strike_pending)
	var hit_in_world := sprite._burst._forward.rotated(sprite.rotation)
	assert(hit_in_world.dot(Vector2(selected.cell - hit_from)) > 0.99)
	var min_lateral := 0.0
	var max_lateral := 0.0
	var furthest := 0.0
	for bit in sprite._burst._fragments:
		var velocity: Vector2 = bit["velocity"]
		var forward := velocity.dot(sprite._burst._forward)
		var lateral := velocity.dot(sprite._burst._cross)
		assert(forward > 0.0)
		min_lateral = minf(min_lateral, lateral)
		max_lateral = maxf(max_lateral, lateral)
		furthest = maxf(furthest, forward)
	assert(min_lateral < -260.0 and max_lateral > 260.0 and furthest > 480.0, "Debris must fan out wide and forward")
	await _record(2)
	assert(not sprite._burst._hit and view._camera.offset.is_zero_approx() and view._field_surface.material == null)
	var facing := (impact_center - before_charge).normalized()
	var weight_shift: float = facing.dot(view.hero_visual_position() - before_charge)
	assert(weight_shift > 0.3 and weight_shift < 4.0, "Wind-up transfers weight forward without a bounce")
	await _record(3)
	assert(not sprite._burst._hit and view.hero_visual_position().distance_to(before_charge) > DungeonView.CELL * 0.55)
	await _record(1)
	assert(sprite._burst._hit and view._kick_time > 0.0 and not view._camera.offset.is_zero_approx())
	assert(view._field_surface.material == view._ram_lens and view._ram_lens.get_shader_parameter("strength") > 0.75)
	assert(root.get_texture().get_image().get_pixel(24, 21).is_equal_approx(hud_before))
	assert(view.hero_visual_position().distance_to(impact_center) < DungeonView.CELL * 0.28
		and view.hero_visual_position().distance_to(before_charge) > DungeonView.CELL * 0.65)
	assert(not view._input_enabled and game._door_strike_pending)
	_save("impact.png")
	await _record(10)
	assert(view._camera.offset.is_zero_approx() and view._field_surface.material == null)
	assert(is_instance_valid(sprite._burst) and sprite._burst._age > DoorBurst.SHATTER_AT)
	assert(view.hero_visual_position().is_equal_approx(impact_center) and not game._door_strike_pending)
	assert(view._hero.scale.is_equal_approx(view._hero_rest_scale) and is_zero_approx(view._hero.rotation))
	_save("shattering.png")
	await _record(23)
	assert(is_instance_valid(sprite._burst))
	_save("landed.png")
	await _record(31)
	assert(not is_instance_valid(sprite._burst) and not sprite._leaf.visible)
	var restored := DungeonDoorView.new()
	root.add_child(restored)
	restored.setup(selected, world.map.biome, DungeonView.CELL)
	assert(not restored._leaf.visible and not is_instance_valid(restored._burst))
	restored.queue_free()
	_save("broken.png")
	assert(not game._door_actions.visible)
	assert(game._wait_button.is_visible_in_tree())
	var waited_from := world.player.cell
	var before_wait: int = game._turns.turn_count
	_click(game._wait_button)
	assert(game._turns.turn_count == before_wait + 1 and world.player.cell == waited_from)
	_save("wait-button.png")
	game._open_atlas()
	await _frames(3)
	_save("atlas-global.png")
	game._atlas_view._local_tab.pressed.emit()
	await _frames(4)
	_save("atlas-local.png")
	game._return_to_menu()
	WorldState.clear_saved_expedition(game._save_path)
	print("DOOR_CAPTURE_OK: %d motion frames" % _frame)
	quit()


func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for state in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = position
		click.pressed = state
		root.push_input(click, true)


func _save(name: String) -> void:
	assert(root.get_texture().get_image().save_png(_out.path_join(name)) == OK)


func _record(count: int) -> void:
	for i in range(count):
		await _frames(1)
		assert(root.get_texture().get_image().save_jpg(_out.path_join("motion-%03d.jpg" % _frame), 0.91) == OK)
		_frame += 1


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
