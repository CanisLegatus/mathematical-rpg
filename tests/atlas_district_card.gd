extends SceneTree
## Exercise the zone card through the atlas entry point and real pointer events.
const MAIN = preload("res://game/ui/main.tscn")

class AtlasFixture extends WorldState:
	var cards: Dictionary = {}
	func atlas_sector(at: Vector3i) -> Dictionary:
		return cards.get(at, super.atlas_sector(at))

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _frames() -> void:
	for _index in range(5):
		await process_frame

func _tap(atlas: AtlasView, at: Vector3i) -> void:
	var cell := atlas._surface._cell_rect(Vector2i(at.x, at.y), atlas._surface._grid())
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = atlas._surface.get_global_transform() * cell.get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(360, 640)
	var game := MAIN.instantiate()
	game._save_path = "user://atlas-district-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await _frames()
	game._seed_input.text = "0"
	game._start()
	await _frames()
	game._atlas_button.pressed.emit()
	await _frames()
	var atlas: AtlasView = game._atlas_view
	_check(atlas.visible, "Atlas opens from the map dock")
	var world: WorldState = game._turns.world
	var fixture := AtlasFixture.new(world.seed_value, world.balance, world.dungeon_settings,
		world.regular_profile, world.elite_profile, false, true, false)
	fixture.coordinates = world.coordinates
	fixture.map = world.map
	fixture.player = world.player
	var current := world.coordinates
	var known := current + Vector3i(1, 0, 0)
	var unknown := current + Vector3i(0, 1, 0)
	fixture.cards[current] = {
		"status": WorldState.VISITED, "title": "Старая застава", "province": "Старая застава",
		"cell_type": "Казармы", "faction": "Караульные", "links": [known], "districts": [
			{"name": "Казарменный двор", "percent": 64},
			{"name": "Обозный двор", "percent": 12},
			{"name": "Старая водосборня", "percent": 8},
			{"name": "Дороги и переходы", "percent": 12},
			{"name": "Склеп", "percent": 4},
		],
	}
	fixture.cards[known] = {
		"status": WorldState.DISCOVERED, "title": "Пепельная деревня", "province": "Старая застава",
		"cell_type": "Заброшенная деревня", "links": [current],
		"districts": [{"name": "Катакомбы", "percent": 30}],
	}
	fixture.cards[unknown] = {"status": WorldState.UNKNOWN, "title": "СКРЫТО", "province": "СКРЫТО",
		"cell_type": "СКРЫТО", "districts": [{"name": "СКРЫТО", "percent": 100}]}
	atlas.present(fixture)
	await _frames()
	_check(atlas._province.text == "Провинция: Старая застава" and atlas._province.visible, "Known province is named")
	_check(atlas._cell_type.text == "Тип клетки: Казармы" and atlas._cell_type.visible, "Actual cell type is named")
	_check(atlas._district_rows.get_child_count() == 5 and atlas._district_rows.visible, "All five realized details are present")
	_check(atlas._district_rows.get_child(0).get_child(1).text.strip_edges() == "64%", "Card displays actual share")
	_check(atlas._card_scroll.get_v_scroll_bar().visible, "Overflow district list can be scrolled instead of squeezing the map")
	for viewport: Vector2i in [Vector2i(360, 640), Vector2i(444, 936), Vector2i(888, 444)]:
		root.size = viewport
		await _frames()
		var footer := atlas._back.get_global_rect()
		_check(footer.end.x <= viewport.x and footer.end.y <= viewport.y, "District details leave room for footer on %s: %s" % [viewport, footer])
		_check(atlas._map_frame.size.y >= 175.0, "District details leave map usable on %s" % viewport)
	_tap(atlas, known)
	await _frames()
	_check(atlas._selected == known and atlas._cell_type.text.ends_with("Заброшенная деревня"), "Tapping a cell changes the information card")
	_check(not atlas._district_rows.visible, "Atlas does not expose unvisited layout")
	_tap(atlas, unknown)
	await _frames()
	_check(atlas._selected == unknown and atlas._name.text == "Неизвестный сектор"
		and not atlas._province.visible and not atlas._cell_type.visible and not atlas._district_rows.visible,
		"Tapping an unknown cell does not reveal even provided metadata")
	atlas._home.pressed.emit()
	_check(atlas._selected == current and atlas._district_rows.visible, "Return to player restores current-cell distribution")
	atlas._local_tab.pressed.emit()
	_check(not atlas._district_rows.visible and atlas._province.visible, "Local plan retains location context without covering the map")
	atlas._back.pressed.emit()
	_check(not atlas.visible and game._dungeon_view._input_enabled, "Back returns control to the dungeon")
	WorldState.clear_saved_expedition(game._save_path)
	game.queue_free()
	await _frames()
	print("ATLAS_DISTRICT_CARD: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
