extends SceneTree

var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_errors += 1
		push_error(message)

func _actor(role: String, tile: Vector2i, group: int, game: Node) -> EnemyState:
	var actor := EnemyState.new(OutpostCombat.profile_for(role), tile, 1, false, game.BALANCE)
	actor.outpost_role = role
	actor.neutral = true
	actor.outpost_squad = group
	return actor

func _run() -> void:
	root.size = Vector2i(444, 888)
	var game := (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	var save_path := "user://outpost-integration-%d.save" % Time.get_ticks_usec()
	game._save_path = save_path
	root.add_child(game)
	await process_frame
	game._seed_input.text = "42"
	game._start()
	var turns: TurnSystem = game._turns
	var world := turns.world
	var room := DungeonMap.new(Vector2i(28, 24))
	room.biome = RoomCatalog.Biome.STARTER
	room.start = Vector2i(9, 8)
	room.exit = WorldState.NO_EXIT
	for y in range(3, 20):
		for x in range(3, 23):
			room.carve(Vector2i(x, y))
	world.map = room
	world.player.cell = room.start
	world.enemies.clear()
	var local := _actor("resident_baker", Vector2i(9, 9), 101, game)
	var guard := _actor("guard", Vector2i(10, 8), 102, game)
	var captain := _actor("captain", Vector2i(12, 8), 102, game)
	var stranger := _actor("guard", Vector2i(10, 10), 103, game)
	var citizen := _actor("citizen", Vector2i(9, 7), 104, game)
	citizen.crowd_variant = 1
	var merchant := _actor("merchant_magic", Vector2i(8, 8), 105, game)
	merchant.home_bounds = Rect2i(7, 7, 2, 4)
	world.enemies.assign([local, guard, captain, stranger, citizen, merchant])
	world._residents[world.coordinates] = {"map": room, "enemies": world.enemies}
	world.reveal_from_player()
	game._refresh()
	var sprite: Sprite2D = game._dungeon_view._sprite_by_foe.get(citizen)
	_check(sprite != null and sprite.texture != null and sprite.texture.resource_path.ends_with("/crowd_1/field.png"),
		"The live dungeon uses the actual anonymous resident cutout")

	_check(game._route_visible_enemies(world).is_empty() and not world.meditation_blocked(), "Neutral actors do not interrupt routes or meditation")
	_check(not turns.move(Vector2i.RIGHT, 0) and turns.phase == TurnSystem.Phase.PLAYER, "Walking into the guard does not accidentally start combat")
	_check(turns.resident_context(merchant.cell).get("can_swap") == false, "Cannot swap a shopkeeper out of the shop")
	_check(turns.resident_context(citizen.cell).get("role") == "citizen", "An anonymous citizen has their own interaction")
	game._route_to(local.cell)
	_check(game._resident_menu.visible, "Tapping an adjacent baker opens the real context menu")
	game._resident_action(&"talk")
	_check(game._outpost_dialogue.visible and not game._game.visible and turns.turn_count == 0, "Opening dialogue does not advance the world")
	_check(game._outpost_dialogue._art.texture != null and game._outpost_dialogue._art.texture.resource_path.ends_with("/baker/portrait.png"),
		"The dialogue panel uses the baker portrait, not a fallback")
	game._outpost_dialogue.dismiss()
	_check(not game._outpost_dialogue.visible and game._game.visible, "Closing dialogue returns to the map")
	_check(turns.attack_resident(guard.cell), "Explicit confirmation can attack neutral guards")
	_check(not guard.neutral and not captain.neutral and stranger.neutral and local.neutral and citizen.neutral and merchant.neutral,
		"Only the attacked patrol changes disposition")
	if turns.field_encounter != null:
		_check(turns.field_encounter.roster.has(captain) and not turns.field_encounter.roster.has(stranger),
			"The captain joins his squad, not unrelated guards")
		_check(turns.accept_field_combat(), "The standoff starts the modern arena")
	else:
		_check(turns.skeleton_duel != null, "The confirmed attack enters the modern arena")
	game._refresh()
	_check(turns.phase == TurnSystem.Phase.COMBAT and game._professor_arena.visible, "The real scene displays the fight")
	var rig: Control = game._professor_arena._rigs[0]
	_check(rig.neutral_art != null and rig.neutral_art.resource_path.ends_with("/guard/battle.png"),
		"The guard displayed in the live arena has the approved battle pose")
	# A second authored fixture forces a neutral patrol contact and validates
	# that the same live records survive animated field and arena transitions.
	game._professor_arena.hide()
	turns.phase = TurnSystem.Phase.PLAYER
	turns.skeleton_duel = null
	guard.neutral = true
	guard.profile = OutpostCombat.profile_for("guard")
	captain.neutral = true
	captain.profile = OutpostCombat.profile_for("captain")
	guard.cell = Vector2i(12, 8)
	captain.cell = Vector2i(12, 9)
	var skeleton := EnemyState.new(game.SKELETON, Vector2i(13, 8), 1, false, game.BALANCE)
	world.enemies.append(skeleton)
	turns.turn_count = 4
	room.outpost_populated = true
	turns.wait_turn(0)
	var clash := world.map.npc_battle
	_check(clash != null and clash.locks(guard) and clash.locks(skeleton)
		and clash.side_relations[0] == NpcBattle.Relation.NEUTRAL, "Adjacent neutral patrol and undead can start a joinable clash")
	if clash != null:
		var encoded := clash.encode(world.enemies)
		var resumed := NpcBattle.decode(encoded, world.enemies, room)
		_check(resumed != null and resumed.locks(guard) and resumed.field_allies.values().has(guard),
			"Saved skirmish reconnects allies to existing field records")
		_check(clash.allies[0].hp == guard.hp, "Field damage reaches the actual guard")
	print("OUTPOST_NEUTRAL_INTEGRATION: %d checks, %d failures" % [_checks, _errors])
	game.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	quit(int(_errors > 0))
