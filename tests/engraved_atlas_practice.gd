extends SceneTree
## Exercise the same scene signals and back-navigation used by the mobile UI.

const MAIN = preload("res://game/ui/main.tscn")
var _fails := 0
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error(message)

func _frames() -> void:
	await process_frame
	await process_frame
	await process_frame

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(360, 720)
	var game := MAIN.instantiate()
	game._save_path = "user://engraved-study-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await _frames()
	game._seed_input.text = "0"
	game._start()
	await _frames()
	var world: WorldState = game._turns.world
	world.enemies.clear()
	game._refresh()
	game._atlas_button.pressed.emit()
	await _frames()
	var atlas: AtlasView = game._atlas_view
	_check(atlas.visible and atlas._heading.text == "Атлас экспедиции", "New atlas opens from map dock")
	for viewport: Vector2i in [Vector2i(360, 720), Vector2i(444, 936), Vector2i(888, 444)]:
		root.size = viewport
		await _frames()
		var footer := atlas._back.get_global_rect()
		_check(footer.end.x <= viewport.x and footer.end.y <= viewport.y and footer.size.y >= 44.0,
			"Atlas return button fits %s: %s" % [viewport, footer])
		_check(atlas._map_frame.get_global_rect().size.y >= 175.0, "Map area does not collapse")
	atlas._local_tab.pressed.emit()
	_check(atlas._local and not atlas._rings.visible, "Floor plan hides world-rank controls")
	atlas._back.pressed.emit()
	_check(game._game.visible and not atlas.visible and game._dungeon_view._input_enabled, "Footer back returns to interactive field")
	root.size = Vector2i(360, 720)
	await _frames()
	game._meditate_button.pressed.emit()
	await _frames()
	var practice: KnowledgePractice = game._practice_view
	_check(practice.visible and practice._settings.visible and not practice._clock.visible, "Preparation shows difficulty; idle has no timer")
	practice._action.pressed.emit()
	await _frames()
	_check(practice._clock.visible and practice._clock.fraction > 0.9 and not practice._settings.visible, "Meditation starts actual dial and moves controls out of the way")
	var keys := practice._answers.get_child(1) as GridContainer
	_check(keys.get_child_count() == 14 and practice._action.get_global_rect().end.y < 720.0, "All keys and submit fit on 360×720")
	(keys.get_child(0) as Button).pressed.emit()
	(keys.get_child(11) as Button).pressed.emit()
	(keys.get_child(1) as Button).pressed.emit()
	_check(practice._input.text == "1/2", "Touch keypad preserves fractional input")
	(keys.get_child(13) as Button).pressed.emit()
	_check(practice._input.text == "1/", "Backspace keeps working with visible directional glyph")
	practice.close()
	practice.present(world.player, true, world.seed_value)
	practice._action.pressed.emit()
	_check(practice._deadline_ms == 0 and not practice._clock.visible, "Study remains untimed")
	practice.close()
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await _frames()
	print("ENGRAVED_ATLAS_PRACTICE: %d checks, %d failures" % [_checks, _fails])
	quit(int(_fails > 0))
