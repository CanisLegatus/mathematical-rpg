extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")

var failed := 0
var checks := 0


func _initialize() -> void:
	exercise.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(label)


func exercise() -> void:
	root.size = Vector2i(444, 888)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://outpost-impact-ui-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(20, 12))
	world.map.biome = RoomCatalog.Biome.STARTER
	for x in range(1, 19):
		for y in range(3, 8):
			world.map.carve(Vector2i(x, y))
	world.map.start = Vector2i(11, 5)
	world.player.cell = world.map.start
	world.player.max_hp = 90
	world.player.hp = 70
	world.player.wound_hp = 5
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(9, 5), 1, false, RULES)
	giant.charge_heading = Vector2i.RIGHT
	giant.charge_speed_bonus = 144
	world.enemies.append(giant)
	world._residents[world.coordinates] = {"map": world.map, "enemies": world.enemies}
	world.reveal_from_player()
	game._begin_world(world, 0)
	await process_frame
	await process_frame
	var view := game._dungeon_view as DungeonView
	var sprite: Sprite2D = view._sprite_by_foe.get(giant)
	_check(sprite != null and sprite.has_meta(&"outpost_actor") and sprite.texture != null and sprite.visible,
		"2×2 drowned is actually rendered with new art")
	if sprite != null and sprite.texture != null:
		_check(is_equal_approx(sprite.scale.x * sprite.texture.get_width(), float(view.CELL * 2))
			and sprite.position.is_equal_approx((view._tile_position(Vector2i(9, 5)) + view._tile_position(Vector2i(10, 6))) / 2.0),
			"Drowned art is centered on the footprint and sized to two full tiles")
	_check(view._body_impact_fx._warning_surge and not view._body_impact_fx._warning_cells.is_empty(),
		"Ready charge telegraphs visible threatened floor")
	game._wait_button.pressed.emit()
	_check(world.player.hp == 35 and world.player.cell == Vector2i(18, 5)
		and world.player.wound_hp == 5 and game._field_impact_playing,
		"Regular Wait button produces field damage and starts presentation, not an arena")
	var sparked := false
	var hud_on_contact := false
	var moved_visually := false
	for i in range(32):
		sparked = sparked or (view._body_impact_fx._damage == 35 and view._body_impact_fx._specks.size() >= 20)
		hud_on_contact = hud_on_contact or (sparked and game._field_impact_playing and game._health_label.text.begins_with(" 35/"))
		moved_visually = moved_visually or (view.hero_visual_position().x > view._tile_position(Vector2i(11, 5)).x + 1.0
			and view.hero_visual_position().x < view._tile_position(Vector2i(18, 5)).x - 1.0)
		if not game._field_impact_playing:
			break
		await create_timer(0.034).timeout
	_check(sparked and moved_visually, "Hero flies through intermediate positions before the burst of impact particles")
	_check(hud_on_contact, "HUD displays the new HP at impact before the animation settles")
	_check(not game._field_impact_playing and not game._professor_arena.visible and view.hero_visual_position().is_equal_approx(view._tile_position(world.player.cell)),
		"Wall sequence settles on the authoritative cell and unlocks exploration")
	game.queue_free()
	await process_frame
	print("OUTPOST_FIELD_UI_OK: ", checks, ", failures: ", failed)
	quit(1 if failed else 0)
