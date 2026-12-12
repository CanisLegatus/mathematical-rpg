extends SceneTree

var game: Node
var world: WorldState
var turns: TurnSystem
var room: DungeonMap
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(message)


func fixture(start: Vector2i, open_room := true) -> void:
	game._seed_input.text = "42"
	game._start()
	turns = game._turns
	world = turns.world
	room = DungeonMap.new(Vector2i(24, 21))
	room.biome = RoomCatalog.Biome.STARTER
	room.outpost_populated = true
	room.start = start
	room.exit = WorldState.NO_EXIT
	if open_room:
		for y in range(2, 19):
			for x in range(2, 22):
				room.carve(Vector2i(x, y))
	world.map = room
	world.player.cell = start
	world.enemies.clear()
	world._residents[world.coordinates] = {"map": room, "enemies": world.enemies}


func reveal() -> void:
	world.reveal_from_player()
	for y in room.size.y:
		for x in room.size.x:
			var tile := Vector2i(x, y)
			if room.is_floor(tile):
				world.explored_cells()[tile] = true
	game._refresh()


func actor(role: String, tile: Vector2i, speed := 100) -> EnemyState:
	var result := OutpostPopulation._make(game.BALANCE, tile, role, 10, 1)
	result.speed = speed
	world.enemies.append(result)
	return result


func skeleton(tile: Vector2i) -> EnemyState:
	var foe := EnemyState.new(game.SKELETON, tile, 1, false, game.BALANCE)
	foe.speed = 0
	foe.behavior = EnemyState.Behavior.CHASE
	world.enemies.append(foe)
	return foe


func test_reserve_rally() -> void:
	fixture(Vector2i(12, 8))
	var guard := actor("guard", Vector2i(7, 9))
	var captain := actor("captain", Vector2i(6, 12), 0)
	var other_watch := actor("guard", Vector2i(7, 13), 0)
	other_watch.outpost_squad = 99
	var citizen := actor("citizen", Vector2i(7, 10), 0)
	var leader := skeleton(Vector2i(8, 9))
	var first := skeleton(Vector2i(12, 9))
	var rear := skeleton(Vector2i(13, 10))
	var committed := skeleton(Vector2i(5, 9))
	committed.behavior = EnemyState.Behavior.FIGHT
	guard.outpost_pause = false
	for foe in [leader, first, rear]:
		foe.patrol_id = 41
		FieldAggro.observe(foe, SkeletonPatrols.HERO_ID, world.player.cell)
	leader.patrol_leader = true
	var hero_hp := world.player.hp
	reveal()
	turns.wait_turn(0)
	var clash := room.npc_battle
	check(clash != null and clash.is_active(), "Staging the three-skeleton pursuit starts a real Watch encounter")
	if clash != null:
		check(clash.opponents == [leader, first, rear] and clash.locks(first) and clash.locks(rear)
			and first.field_focus == 0 and rear.field_focus == 0,
			"All three pursuing skeletons commit to the same clash and drop the hero trail")
		check(clash.field_allies.values().has(captain) and clash.field_allies.values().has(other_watch)
			and not clash.locks(citizen), "Both same and nearby other squads rally; unarmed citizens aren't conscripted")
		check(not clash.locks(committed) and turns.phase == TurnSystem.Phase.PLAYER and world.player.hp == hero_hp,
			"A committed fighter is not borrowed; an adjacent reserve does not open a second fight with the hero")
		check(clash.approaches.size() >= 3 and clash.elapsed_turns == 1, "Real reinforcement routes are queued for the field presentation")
		var saved := NpcBattle.decode(clash.encode(world.enemies), world.enemies, room)
		check(saved != null and saved.opponents == clash.opponents and saved.locks(captain),
			"The committed roster remains intact through a save round-trip")
		if clash.is_active():
			world.player.cell = Vector2i(7, 8)
			world.reveal_from_player()
			check(turns.join_npc_battle(1) and turns.skeleton_duel.opponents.size() == 3
				and turns.skeleton_duel.friendly_actors.size() >= 2,
				"Player can join the same live roster, with damage carried into the arena")

	fixture(Vector2i(19, 8), false)
	for x in range(2, 22):
		room.carve(Vector2i(x, 8))
	for x in range(17, 22):
		room.carve(Vector2i(x, 7))
	guard = actor("guard", Vector2i(5, 8), 0)
	captain = actor("captain", Vector2i(3, 8), 0)
	leader = skeleton(Vector2i(6, 8))
	first = skeleton(Vector2i(8, 8))
	rear = skeleton(Vector2i(11, 8))
	var door := DungeonDoor.new(Vector2i(12, 8), Vector2i.RIGHT, DungeonDoor.State.LOCKED)
	room.add_door(door)
	var cut_off := skeleton(Vector2i(13, 8))
	for foe in [leader, first, rear, cut_off]:
		foe.patrol_id = 56
	leader.patrol_leader = true
	reveal()
	turns.wait_turn(0)
	clash = room.npc_battle
	check(clash != null and clash.opponents == [leader, first, rear] and clash.locks(captain),
		"Both sides queue behind their own front rank in a one-tile corridor")
	if clash != null:
		check(rear.cell == Vector2i(11, 8) and captain.cell in [Vector2i(3, 8), Vector2i(4, 8)] and not clash.locks(cut_off) \
			and not door.passable(), "Back ranks remain on their legal cells and cannot rally through a locked door")
		check(clash.living_foes().all(func(foe: EnemyState) -> bool: return world.enemy_at(foe.cell) == foe),
			"Every recruited actor retains an exclusive footprint")


func run() -> void:
	root.size = Vector2i(444, 888)
	game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://outpost-reactions-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	game.set_process(false)

	fixture(Vector2i(4, 4))
	var guard := actor("guard", Vector2i(8, 10))
	var foe := skeleton(Vector2i(11, 10))
	reveal()
	var initial := guard.cell.distance_squared_to(foe.cell)
	turns.wait_turn(0)
	check(guard.cell.distance_squared_to(foe.cell) < initial and guard.neutral,
		"The neutral patrol advances on a visible skeleton already in CHASE")
	turns.wait_turn(0)
	check(room.npc_battle != null and room.npc_battle.locks(guard) and room.npc_battle.locks(foe)
		and turns.turn_count == 2, "Watch engages on contact, without a modulo-four delay or player attack")

	fixture(Vector2i(7, 8))
	guard = actor("guard", Vector2i(8, 9))
	var captain := actor("captain", Vector2i(7, 11))
	var bystander := actor("citizen", Vector2i(6, 9))
	foe = skeleton(Vector2i(8, 8))
	reveal()
	turns.wait_turn(0)
	var encounter := turns.field_encounter
	check(encounter != null and not encounter.player_initiated and room.npc_battle == null,
		"A direct ambush becomes one shared battle, not two independent clashes")
	if encounter != null:
		check(encounter.field_friends.values().has(guard) and encounter.field_friends.values().has(captain)
			and not encounter.field_friends.values().has(bystander), "Visible watch joins the hero, civilians do not")
		check(turns.accept_field_combat(), "Accepting opens the same arena with the recruited watch")
		var duel := turns.skeleton_duel
		if duel != null:
			for participant in duel.friendly_actors:
				if encounter.field_friends[participant] == guard:
					participant.hp = 0
				else:
					participant.hp -= 4
					participant.stamina = 1
			duel._load_slot(0)
			duel.professor_hp = 0
			duel.phase = ProfessorDuel.Phase.VICTORY
			turns.finish_skeleton_duel(40)
			check(guard.hp == 0 and world.enemy_at(guard.cell) == null and captain.hp == captain.max_hp - 4
				and captain.field_battle_stamina == 1, "Arena casualties, health and stamina reach actual field actors")

	fixture(Vector2i(3, 5), false)
	for x in range(2, 14):
		room.carve(Vector2i(x, 5))
	for y in range(6, 12):
		room.carve(Vector2i(12, y))
	bystander = actor("citizen", Vector2i(10, 5))
	foe = skeleton(Vector2i(7, 5))
	reveal()
	for _turn in 4:
		turns.wait_turn(0)
	check(bystander.cell.y > 5 and not world._visible_from(foe.cell, bystander.cell),
		"Civilian runs down the legal corridor and takes cover behind the wall")
	var shelter := bystander.cell
	turns.wait_turn(0)
	check(shelter == bystander.cell and bystander.field_alarm > 0, "A moment in cover before resuming idle behavior")

	fixture(Vector2i(4, 6))
	var merchant := actor("merchant_magic", Vector2i(12, 9))
	merchant.home_bounds = Rect2i(11, 8, 4, 4)
	foe = skeleton(Vector2i(9, 9))
	reveal()
	var before := merchant.cell
	for _turn in 4:
		turns.wait_turn(0)
	check(merchant.home_bounds.has_point(merchant.cell) and before != merchant.cell,
		"A scared merchant retreats inside the shop, never outside it")

	fixture(Vector2i(4, 8))
	bystander = actor("resident_baker", Vector2i(8, 8), 0)
	reveal()
	game._route_to(bystander.cell)
	check(game._route_resident == bystander and world.player.cell != room.start and not game._resident_menu.visible,
		"One map tap starts tracking a distant resident, not attacking")
	bystander.cell = Vector2i(8, 10)
	world.reveal_from_player()
	game._advance_route(4.0)
	check(game._resident_menu.visible and game._resident_menu_cell == bystander.cell
		and not turns.resident_context(bystander.cell).is_empty()
		and world.player.cell != bystander.cell, "Replanning opens the actual menu next to the moved resident")
	if game._resident_menu.visible:
		game._dismiss_resident_menu()

	fixture(Vector2i(4, 8))
	bystander = actor("resident_baker", Vector2i(8, 8), 0)
	reveal()
	game._route_to(bystander.cell)
	game._stop_walking()
	game._advance_route(4.0)
	check(turns.turn_count == 1 and not game._tracking_resident() and not game._resident_menu.visible,
		"The Stop action cancels both ongoing movement and the follow target")

	fixture(Vector2i(4, 8))
	bystander = actor("resident_baker", Vector2i(8, 8), 0)
	foe = skeleton(Vector2i(11, 8))
	reveal()
	check(not world.visible_cells().has(foe.cell), "Ambush fixture starts with the threat out of sight")
	game._route_to(bystander.cell)
	game._advance_route(4.0)
	check(turns.turn_count == 1 and not game._tracking_resident() and not game._resident_menu.visible,
		"Newly visible hostile cancels the follow even before the target menu")

	fixture(Vector2i(4, 8))
	bystander = actor("resident_baker", Vector2i(8, 8), 0)
	reveal()
	game._route_to(bystander.cell)
	bystander.cell = Vector2i(16, 8)
	game._advance_route(4.0)
	check(turns.turn_count == 1 and not game._tracking_resident(), "A lost target is not tracked through fog")

	test_reserve_rally()

	var save_path: String = game._save_path
	game.queue_free()
	await process_frame
	WorldState.clear_saved_expedition(save_path)
	print("OUTPOST_REACTIONS: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))
