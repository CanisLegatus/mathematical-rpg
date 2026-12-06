extends SceneTree

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(why)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://inventory-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var world: WorldState = game._turns.world
	var player := world.player
	var inventory := player.inventory
	var panel = game._inventory_panel
	var base_def := player.defense
	var location := player.cell
	_check(game._inventory_button.is_visible_in_tree() and game._inventory_button.icon != null,
		"Expedition HUD displays a real backpack sprite")
	_check(inventory.equipped.get("cloak") == "cloak" and inventory.bag.get("ward") == 1, "Starter equipment is real")

	# Container geometry settles on a real frame, not during the world refresh.
	await process_frame
	await process_frame
	var wait_rect: Rect2 = game._wait_button.get_global_rect()
	var rest_rect: Rect2 = game._rest_button.get_global_rect()
	var bag_rect: Rect2 = game._inventory_button.get_global_rect()
	_check(is_equal_approx(wait_rect.end.y, rest_rect.end.y) and is_equal_approx(wait_rect.end.y, bag_rect.end.y)
		and wait_rect.end.x <= rest_rect.position.x and rest_rect.end.x <= bag_rect.position.x
		and is_equal_approx(wait_rect.end.y, root.get_visible_rect().end.y - 14),
		"Wait, Rest and Backpack share one bottom-aligned touch row")

	# A held pictogram explains itself without spending the field action.
	var pointer := InputEventMouseButton.new()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.position = wait_rect.get_center()
	pointer.pressed = true
	root.push_input(pointer, true)
	await create_timer(0.60).timeout
	pointer.pressed = false
	root.push_input(pointer, true)
	_check(game._turns.turn_count == 0 and "пропустить ход (Пробел)" in game._toast_label.text,
		"A hold explains Wait without passing a turn or leaking input")

	# Stage a real accessible pickup, then use the same controls as the setting.
	world.map.medkits[location] = true
	game._refresh()
	_check(game._kit_pickup_button.is_visible_in_tree(), "Adjacent medkit can be collected even at full health")
	await process_frame
	await process_frame
	_check(wait_rect.is_equal_approx(game._wait_button.get_global_rect())
		and bag_rect.is_equal_approx(game._inventory_button.get_global_rect()),
		"Context actions do not move the fixed dock")
	root.size = Vector2i(320, 700)
	await process_frame
	await process_frame
	await process_frame
	var context_rect: Rect2 = game._door_actions.get_global_rect()
	var pickup_rect: Rect2 = game._kit_pickup_button.get_global_rect()
	_check(context_rect.end.x <= root.get_visible_rect().end.x and context_rect.position.x >= 0.0
		and pickup_rect.size.y >= 48.0 and context_rect.end.y < game._inventory_button.get_global_rect().position.y
		and not context_rect.intersects(game._inventory_button.get_global_rect()),
		"Narrow HUD keeps both medkit actions reachable above the dock")
	root.size = Vector2i(444, 888)
	await process_frame
	game._kit_pickup_button.pressed.emit()
	_check(inventory.bag.get("medkit") == 1 and not world.map.medkits.has(location)
		and game._turns.turn_count == 1, "Picking up consumes one turn and removes the map entity")
	var base_zoom: Vector2 = game._dungeon_view._camera.zoom
	game._inventory_button.pressed.emit()
	await create_timer(0.23).timeout
	_check(game._dungeon_view._camera.zoom.x > base_zoom.x and player.cell == location,
		"The live inventory lens draws the hero larger without moving the player")
	_check(panel.is_open() and game._game.visible and not game._dungeon_view.is_processing_input(),
		"Bag leaves the real world visible and disables its pointer input")
	var turn: int = game._turns.turn_count
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	root.push_input(key)
	await process_frame
	_check(game._turns.turn_count == turn and player.cell == location, "Inventory blocks keyboard movement")
	panel.item_action_requested.emit("medkit", "use")
	_check(inventory.bag.get("medkit") == 1 and game._turns.turn_count == turn, "Full health does not waste a carried kit")
	player.wound_hp = 10
	player.hp = player.max_hp - 15
	game._refresh()
	panel.update_state(game._inventory_rows(), game._inventory_equipped())
	if "--capture" in OS.get_cmdline_user_args():
		panel._select_bag(1)
		await create_timer(0.24).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/KRPG-Рюкзак.png")
	panel.item_action_requested.emit("medkit", "use")
	_check(player.hp == player.max_hp and player.wound_hp == 0 and not inventory.bag.has("medkit")
		and game._turns.turn_count == turn + 1, "Kit cures wounds and uses exactly one turn and one item")
	_check(panel.is_open() and not game._dungeon_view.is_processing_input(), "Refreshing HP does not unlock movement")
	panel.item_action_requested.emit("ward", "equip")
	_check(player.effective_defense() == base_def + 1 and not inventory.bag.has("ward"), "Equipped amulet changes real armor")
	if "--capture" in OS.get_cmdline_user_args():
		panel.present(game._inventory_rows(), game._inventory_equipped(), "equipment")
		panel._select_wear("amulet")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/KRPG-Снаряжение.png")
	var disk := game._save_path as String
	_check(world.save_expedition(game._turns.turn_count, disk) == OK, "Save writes equipment and bag")
	var snapshot := ExpeditionSave.read(disk)
	_check(not snapshot.is_empty(), "Save can be parsed")
	var resumed := WorldState.load_expedition(game.BALANCE, game.DUNGEON, game.SKELETON, game.ELITE, disk)
	var resumed_world: WorldState = resumed.get("world")
	_check(resumed_world != null and resumed_world.player.inventory.equipped.get("amulet") == "ward"
		and resumed_world.player.effective_defense() == base_def + 1, "Loaded equipped item still modifies armor")
	var legacy := ExpeditionSave.encode_player(player)
	legacy.erase("inventory")
	var old_player := PlayerState.new(game.BALANCE)
	_check(ExpeditionSave.decode_player(old_player, legacy, world.map)
		and old_player.inventory.equipped.get("cloak") == "cloak", "Old saves still load without inventory data")
	panel.item_action_requested.emit("ward", "unequip")
	_check(inventory.bag.get("ward") == 1 and player.effective_defense() == base_def, "Unequip returns item exactly once")
	panel.closed.emit()
	_check(not panel.is_open() and game._dungeon_view.is_processing_input(), "Closing restores game input")
	_check(game._dungeon_view._camera.zoom.is_equal_approx(base_zoom)
		and game._dungeon_view._camera.offset.is_zero_approx(), "Closing restores the exact exploration lens")
	_check(not inventory.equip("invalid"), "Unknown item cannot be equipped")
	inventory.decode({"bag": {"medkit": 999, "unknown": 2, "ward": 1}, "equipped": {"amulet": "ward", "head": "ward"}})
	_check(inventory.bag.get("medkit") == 99 and inventory.bag.size() == 1 and inventory.equipped.size() == 1,
		"Malformed save values cannot duplicate, overstack, or mis-equip")
	game._save_timer.stop()
	game._medkit_sound.stop()
	await create_timer(0.11).timeout
	ExpeditionSave.clear(disk)
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("FIELD_INVENTORY_OK: %d checks" % _checks)
	quit.call_deferred(int(_failures > 0))
