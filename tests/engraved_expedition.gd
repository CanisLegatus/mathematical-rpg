extends SceneTree

var count := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	count += 1
	if not ok:
		failed += 1
		push_error(detail)

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(420, 840)
	var game = preload("res://game/ui/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._save_path = "user://engraved-test-expedition.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game._save_path))
	game._show_menu_page(0)
	await process_frame
	_check(game._menu_home.visible and game._menu_cover.texture != null and not game._resume_button.visible,
		"Fresh home shows the cover and no phantom resume")
	game._new_menu_run.pressed.emit()
	await process_frame
	_check(game._menu_setup.visible and not game._menu_home.visible and game._seed_input.is_visible_in_tree(),
		"New expedition navigates to seed input")
	game._seed_input.text = "invalid"
	game._request_start()
	_check(game._menu.visible and game._turns == null and "целое число" in game._menu_summary.text,
		"Invalid code is explained without starting an expedition")
	game._seed_input.text = "42"
	game._request_start()
	await process_frame
	_check(game._turns != null and game._game.visible and not game._menu.visible, "Valid seed opens the actual expedition")
	_check(not game._field_stamina_label.text.is_empty() and not game._field_mana_label.text.is_empty(),
		"HUD shows live stamina and mana")
	var fixed: Array[Vector2] = []
	for b in [game._stop_button, game._wait_button, game._rest_button, game._meditate_button, game._inventory_button]:
		fixed.append(b.global_position)
	game._context.show()
	await process_frame
	for i in 5:
		var b: Button = [game._stop_button, game._wait_button, game._rest_button, game._meditate_button, game._inventory_button][i]
		_check(b.global_position.is_equal_approx(fixed[i]), "Context never moves dock slot %d" % i)
	game._return_to_menu()
	await process_frame
	_check(game._resume_button.visible and game._menu_home.visible, "Returning to title retains a resume")
	game._show_menu_page(2)
	await process_frame
	var grid: VBoxContainer = game._cases_scroll.get_child(game._cases_scroll.get_child_count()-1)
	# Scrollbars are native internal children; the custom list is a normal child.
	if grid == null:
		_check(false, "Biome list exists")
	else:
		_check(grid.get_child_count() == ExplorationMap.NAMES.size(), "All showcases are reachable")
		(grid.get_child(0) as Button).pressed.emit()
		await process_frame
		_check(not game._menu.visible and game._preview_biome == 0, "Catalog opens the real biome preview")
		game._return_to_menu()
		await process_frame
		_check(game._menu.visible and game._menu_cases.visible, "Preview returns to the catalog")
	game._show_menu_page(0)
	game._resume_button.pressed.emit()
	await process_frame
	_check(game._turns != null and game._turns.world.seed_value == 42, "Biome preview did not replace expedition")
	game._return_to_menu()
	game._new_menu_run.pressed.emit()
	game._request_start()
	_check(game._new_confirmation.visible, "New expedition still asks before replacing a save")
	game._new_confirmation.hide()
	for view in [Vector2i(360, 720), Vector2i(888, 444)]:
		root.size = view
		game._show_menu_page(2)
		await process_frame
		await process_frame
		_check(game._menu.get_global_rect().end.y <= view.y + 1 and game._cases_scroll.size.y > 105,
			"Catalog and back fit %s, got %s" % [view, game._menu.get_global_rect()])
	game.queue_free()
	await process_frame
	print("ENGRAVED_EXPEDITION: %d checks, %d failures" % [count, failed])
	quit(1 if failed else 0)
