extends SceneTree

var _checks := 0
var _fails := 0
var _game: Node
var _arena: ProfessorArena
var _capture := OS.get_cmdline_user_args().has("capture")
var _frames: Array[Image] = []
const ARTS := ["guard", "captain", "magic", "knowledge", "weapons", "haberdashery",
	"keykeeper", "courier", "baker", "mason", "crowd_1", "crowd_2", "crowd_3", "crowd_4"]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error(what)


func _clip_samples(state: StringName, samples: Array[float]) -> Dictionary:
	var seen := {}
	for t in samples:
		seen[OutpostCombatArt.frame_at(state, t, 0.0)] = true
	return seen


func _verify_assets() -> void:
	for id in ARTS:
		var texture := OutpostCombatArt.texture(id, "combat")
		if texture == null:
			_check(false, "%s has its real combat atlas" % id)
			continue
		var art := texture.get_image()
		_check(art.get_size() == Vector2i(1392, 1160), "%s has exact atlas boundaries" % id)
		var usable := 0
		var signatures := {}
		for i in 30:
			@warning_ignore("integer_division")
			var frame := art.get_region(Rect2i(Vector2i(i % 6, i / 6) * 232, Vector2i(232, 232)))
			var bounds := frame.get_used_rect()
			if bounds.has_area() and bounds.position.x >= 2 and bounds.position.y >= 2 \
					and bounds.end.x <= 230 and bounds.end.y <= 230:
				usable += 1
			signatures[i] = hash(frame.get_data())
		_check(usable == 30, "%s has thirty padded atlas slots including held exposures" % id)
		_check(signatures[15] != signatures[16] and signatures[25] != signatures[26] \
			and signatures[15] != signatures[26], "%s has independent hit, loss-of-footing and grounded art" % id)
		_check(signatures[4] != signatures[6] and signatures[6] != signatures[8],
			"%s has separate loaded, contact and recovery art" % id)
	_check(OutpostCombatArt.frame_at(&"sword", 0.35, 0.0) == 6 and
		OutpostCombatArt.frame_at(&"shield_bash", 0.29, 0.0) == 27 and
		OutpostCombatArt.frame_at(&"sweep", 0.35, 0.0) == 29,
		"Contact clocks select the exact separate sword, shield and sweep cels")
	_check(_clip_samples(&"down", [0.02, 0.10, 0.21, 0.29, 0.42]).size() >= 4
		and _clip_samples(&"heavy_hurt", [0.03, 0.14, 0.26, 0.49, 0.62]).size() >= 4
		and OutpostCombatArt.frame_at(&"guard", 0.18, 0.0) != OutpostCombatArt.frame_at(&"dodge", 0.18, 0.0),
		"Fall, strong recoil and the two defensive outcomes have different silhouettes")


func _photo(rig: OutpostFoeAnimator, state: StringName, elapsed: float) -> void:
	if not _capture:
		return
	rig.paint_impact_cel(-1)
	rig.play(state)
	rig._time = elapsed
	rig.set_process(false)
	rig.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	_frames.append(root.get_texture().get_image())
	rig.set_process(true)


func _actor(role: String, tile: Vector2i, variant := 1) -> EnemyState:
	return OutpostPopulation._make(_game.BALANCE, tile, role, 81, variant)


func _run() -> void:
	_verify_assets()
	root.size = Vector2i(444, 888)
	_game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	_game._save_path = "user://outpost-motion-%d.save" % Time.get_ticks_usec()
	root.add_child(_game)
	await process_frame
	_game._seed_input.text = "42"
	_game._start()
	var turns: TurnSystem = _game._turns
	var world := turns.world
	var room := DungeonMap.new(Vector2i(23, 18))
	room.biome = RoomCatalog.Biome.STARTER
	room.outpost_populated = true
	room.start = Vector2i(8, 8)
	room.exit = WorldState.NO_EXIT
	for y in range(3, 15):
		for x in range(3, 21):
			room.carve(Vector2i(x, y))
	world.map = room
	world.player.cell = room.start
	var guard := _actor("guard", Vector2i(9,8))
	world.enemies.assign([guard])
	world._residents[world.coordinates] = {"map": room, "enemies": world.enemies}
	world.reveal_from_player()
	_game._refresh()
	_game._route_to(guard.cell)
	_check(_game._resident_menu.visible, "Actual map tap opens the real interaction")
	_check(turns.attack_resident(guard.cell), "Normal map attack starts a neutral arena encounter")
	if turns.field_encounter != null:
		_check(turns.accept_field_combat(), "Combat proceeds from the real field standoff")
	_game._dismiss_resident_menu()
	_game._refresh()
	_arena = _game._professor_arena
	_check(_arena.visible and _arena._rigs[0]._neutral_motion != null, "Generated guard selects its pose sheet in the actual arena")
	_arena._deadline_ms = -1
	var rig: OutpostFoeAnimator = _arena._rigs[0]
	var hit_count := [0]
	var finish_count := [0]
	rig.impact.connect(func(state: StringName) -> void:
		if state == &"sword":
			hit_count[0] += 1)
	rig.finished.connect(func(state: StringName) -> void:
		if state == &"sword":
			finish_count[0] += 1)
	rig.play(&"sword")
	rig._process_neutral(0.349)
	_check(hit_count[0] == 0, "Windup cannot resolve damage before contact")
	rig._process_neutral(0.002)
	rig.hold_contact(0.06)
	rig._process_neutral(0.04)
	_check(hit_count[0] == 1 and OutpostCombatArt.frame_at(rig._state, rig._time, 0.0) == 6,
		"Exactly one contact; hitstop holds the separate cut frame")
	rig._process_neutral(0.6)
	_check(finish_count[0] == 1 and rig._state == &"idle", "Completes and returns to idle once")
	for t in [0.05, 0.24, 0.35, 0.52]:
		await _photo(rig, &"sword", t)

	var citizen := _actor("citizen", Vector2i(9,8), 3)
	var captain := _actor("captain", Vector2i(7, 9))
	var friendly := OutpostCombat.as_ally(captain)
	var duel := ShieldSkeletonDuel.new(world.player, citizen, 7, 1, 2, 1, [], [friendly])
	_arena.present(duel)
	_arena._deadline_ms = -1
	rig = _arena._rigs[0]
	_check(rig.neutral_art != null and rig._neutral_motion.resource_path.ends_with("/crowd_3/combat.webp")
		and _arena._friendly_rigs[0]._neutral_motion.resource_path.ends_with("/captain/combat.webp"),
		"The real cinematic arena loads citizen and friendly captain art simultaneously")
	_arena._foe_reaction(0, Vector2.RIGHT, {"damage":2, "target_alive":true, "powerful":false})
	_check(rig._state == &"hurt", "Ordinary damage routes to flinch")
	_arena._foe_reaction(0, Vector2.RIGHT, {"damage":12, "target_alive":true, "powerful":true})
	_check(rig._state == &"heavy_hurt" and not rig._breaking, "Strong hit routes to human recoil, never skeleton fragments")
	_arena._foe_reaction(0, Vector2.RIGHT, {"damage":12, "target_alive":false, "powerful":true})
	await _arena._wait_for_heavy_foe()
	_check(rig._state == &"down" and rig.impact_cel == 26 and not rig._breaking,
		"Defeat flies and then holds the redrawn grounded pose without bone explosion")
	for state_time in [[&"sword",0.35], [&"dodge",0.18], [&"heavy_hurt",0.27], [&"down",0.36]]:
		await _photo(rig, state_time[0], state_time[1])
	var friendly_rig: ProfessorAnimator = _arena._friendly_rigs[0]
	friendly_rig.play(&"sweep")
	friendly_rig._frame = 4
	_check(friendly_rig._neutral_frame() == 29, "Friendly captain has a committed sweep pose")
	friendly_rig.play(&"ward")
	friendly_rig._frame = 1
	friendly_rig._frame_time = 0.13
	_check(friendly_rig._neutral_frame() in [18, 19, 20], "The friendly ward uses its support gesture, not a held static guard")
	if _capture and not _frames.is_empty():
		var tile := _frames[0].get_size() / 2
		var composite := Image.create_empty(tile.x * 4, tile.y * 2, false, Image.FORMAT_RGBA8)
		for i in _frames.size():
			var frame := _frames[i]
			frame.resize(tile.x, tile.y)
			@warning_ignore("integer_division")
			composite.blit_rect(frame, Rect2i(Vector2i.ZERO,tile), Vector2i(i % 4, i / 4) * tile)
		composite.save_png("/tmp/outpost-neutral-motion-runtime.png")
	WorldState.clear_saved_expedition(_game._save_path)
	_game.queue_free()
	await process_frame
	print("OUTPOST_NEUTRAL_MOTION: %d checks, %d failures." % [_checks, _fails])
	quit(int(_fails > 0))
