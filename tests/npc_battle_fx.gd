extends SceneTree

const RULES = preload("res://data/balance.tres")
const DUNGEON = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const HERO := Vector2i(6, 8)
const MENTOR := Vector2i(8, 8)
const FOE := Vector2i(9, 8)

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(444, 888)
	var view := DungeonView.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var world := WorldState.new(42, RULES, DUNGEON, REGULAR, ELITE, true, true, false)
	var map := DungeonMap.new(Vector2i(20, 17))
	map.biome = RoomCatalog.Biome.STARTER
	map.start = HERO
	map.mentor_cell = MENTOR
	for y in range(3, 14):
		for x in range(3, 15):
			map.carve(Vector2i(x, y))
	world.map = map
	world.player.cell = HERO
	world.enemies.clear()
	var enemy := EnemyState.new(REGULAR, FOE, 1, false, RULES)
	world.enemies.append(enemy)
	world.reveal_from_player()
	var friendly := BattleAlly.new("Профессор Жульбэн", MENTOR)
	var battle := NpcBattle.new([friendly], [enemy])
	map.npc_battle = battle
	view.draw_state(world, map.biome)
	var layer := view._npc_battle_fx
	layer.set_process(false)
	_check(layer.markers.size() == 1 and layer.exchange_count == 0,
		"The live visible pair gets one swords marker but no hit before a world tick")
	battle.advance()
	view.draw_state(world, map.biome)
	_check(layer.exchange_count == 1 and layer._source.visible and layer._target.visible and layer._pending.size() == 1,
		"One resolved tick drives a visible lunge followed by the counterblow")
	var active := layer._current
	view.draw_state(world, map.biome)
	_check(layer.exchange_count == 1 and is_same(active, layer._current) and layer._pending.size() == 1,
		"A second renderer refresh cannot restart the tick")
	layer._process(NpcBattleFx.CONTACT + 0.016)
	view._process(0.0)
	_check(layer._source.position != view._tile_position(MENTOR) and layer._target.position != view._tile_position(FOE)
		and layer._target.self_modulate.b > 1.0, "Lunge, recoil and blue-white flash reach the actual resolved cells")
	_check(not view._npc_camera_bias.is_zero_approx(), "Only a visible impact on screen has a restrained recoil")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		layer.queue_redraw()
		await create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/KRPG-NPC-Clash.png")
		view._viewport.get_texture().get_image().save_png("/tmp/KRPG-NPC-Clash-raw.png")
	layer._process(NpcBattleFx.DURATION)
	_check(layer.exchange_count == 2 and layer._pending.is_empty(), "Counterblow follows the first hit rather than overlaying it")
	for y in range(3, 14):
		map.block(Vector2i(7, y))
	world.reveal_from_player()
	battle.advance()
	view.draw_state(world, map.biome)
	view._process(0.0)
	_check(layer.markers.is_empty() and not layer._source.visible and not layer._target.visible
		and layer.exchange_count == 2 and view._npc_camera_bias.is_zero_approx(),
		"Fight behind a solid wall neither marks, flashes nor shakes the view")
	for y in range(3, 14):
		map.carve(Vector2i(7, y))
	world.reveal_from_player()
	view.draw_state(world, map.biome)
	_check(layer.markers.size() == 1 and layer.exchange_count == 2, "Regaining vision shows the live icon, not historical strikes")
	battle.release()
	view.draw_state(world, map.biome)
	_check(layer.markers.is_empty(), "Finished fights remove the live swords marker immediately")
	view.queue_free()
	await process_frame
	if failures == 0:
		print("NPC_BATTLE_FX_OK: %d checks" % checks)
	quit(int(failures > 0))
