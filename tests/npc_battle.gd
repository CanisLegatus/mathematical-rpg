extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")

var _errors := 0
var _checks := 0

func _initialize() -> void:
	_test_live_and_join()
	_test_procedural_approach()
	_test_generated_seed()
	_test_two_sided_reinforcements()
	_test_blocked_reinforcements()
	_test_generated_reinforcement()
	_test_late_arrival()
	_test_defeated_resident()
	_test_save()
	_test_protected_active_battle()
	_test_fatigue()
	_test_side_relations()
	_test_arsenal()
	if _errors == 0:
		print("NPC_BATTLE_OK: %d checks" % _checks)
	quit(int(_errors > 0))

func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(why)

func _fixture() -> TurnSystem:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(16, 16))
	world.map.biome = RoomCatalog.Biome.STARTER
	world.map.start = Vector2i(3, 8)
	world.map.exit = WorldState.NO_EXIT
	for y in range(2, 14):
		for x in range(2, 14):
			world.map.carve(Vector2i(x, y))
	world.player.cell = world.map.start
	world.map.mentor_cell = Vector2i(8, 8)
	world.enemies.clear()
	world.enemies.append(EnemyState.new(REGULAR, Vector2i(9, 8), 1, false, RULES))
	world._residents[world.coordinates] = {"map": world.map, "enemies": world.enemies}
	world.reveal_from_player()
	return TurnSystem.new(world, MATH, true, true)

func _test_live_and_join() -> void:
	var turns := _fixture()
	var world := turns.world
	var foe := world.enemies[0]
	var before_hero_hp := world.player.hp
	var before_exp := world.player.experience
	turns.wait_turn(1)
	var match_ := world.map.npc_battle
	_check(match_ != null and match_.is_active() and match_.elapsed_turns == 1
		and match_.duration_turns == 15 and foe.cell == Vector2i(9, 8),
		"Ordinary world Wait starts a live clash, with 15-turn stamina budget")
	if match_ == null:
		return
	_check(match_.last_exchange.size() == 2 and match_.last_exchange[0]["target"] == foe
		and match_.last_exchange[1]["source"] == foe and match_.last_exchange[0]["damage"] > 0
		and match_.last_exchange[1]["damage"] > 0 and foe.hp < foe.max_hp
		and world.map.mentor_battle_hp < FieldEncounter.MENTOR_MAX_HP,
		"Both parties simultaneously lose real HP on the first world turn")
	_check(not turns.can_join_npc_battle() and not turns.join_npc_battle(1)
		and world.player.hp == before_hero_hp and world.player.experience == before_exp and turns.turn_count == 1,
		"Distant observer cannot teleport into the fight or receive damage/XP")
	for i in range(4):
		turns.move(Vector2i.RIGHT, i+2)
	_check(world.player.cell == Vector2i(7, 8) and match_.elapsed_turns == 5 and foe.cell == Vector2i(9, 8)
		and turns.phase == TurnSystem.Phase.PLAYER and turns.can_join_npc_battle(), "Moving nearby advances the clash; locked foe is not a map ambusher")
	var foe_hp := foe.hp
	var foe_energy := foe.field_battle_stamina
	var ally := match_.allies[0]
	var ally_hp := ally.hp
	var ally_energy := ally.stamina
	var hero_energy := world.player.stamina_spent
	_check(not turns.join_npc_battle(9, 1) and turns.phase == TurnSystem.Phase.PLAYER,
		"Hostile side is rejected without consuming a world turn")
	_check(turns.join_npc_battle(9, 0) and turns.phase == TurnSystem.Phase.COMBAT and not match_.is_active(),
		"Joining supported side switches to the actual cinematic combat")
	var duel := turns.skeleton_duel
	_check(duel != null and duel.hp_at(0) == foe_hp and foe.field_battle_stamina == foe_energy
		and duel.friendly_actors[0].hp == ally_hp and duel.friendly_actors[0].stamina == ally_energy
		and world.player.stamina_spent == hero_energy, "Neither side's accumulated damage or fatigue resets on entry")
	if duel != null:
		duel.professor_hp = 0
		var notes: Array[String] = []
		duel._check_finished(notes)
		_check(turns.finish_skeleton_duel(11) == foe.experience and foe.hp == 0
			and world.map.mentor_battle_hp == ally_hp, "Joined battle awards newly defeated opponents only and preserves result")

func _test_procedural_approach() -> void:
	var turns := _fixture()
	var world := turns.world
	var foe := world.enemies[0]
	foe.cell = Vector2i(12, 8)
	turns.wait_turn(1)
	_check(foe.cell == Vector2i(12, 8) and world.map.npc_battle == null,
		"An interested skeleton still needs accumulated normal field movement")
	var mentor_after_first := world.map.mentor_cell
	var traced: Array[Vector2i] = []
	for n in range(2, 5):
		if world.map.npc_battle != null:
			break
		turns.wait_turn(n)
		traced.append_array(foe.field_step_path)
	_check(mentor_after_first != Vector2i(8, 8) and not traced.is_empty()
		and foe.cell.distance_squared_to(world.map.mentor_cell) <= 2
		and world.map.npc_battle != null and world.map.npc_battle.is_active(),
		"Both actors close by legal normal steps before natural contact")
	var other := _fixture()
	other.world.player.cell = Vector2i(11, 8)
	other.world.enemies[0].cell = Vector2i(10, 8)
	other.wait_turn(1)
	_check(other.phase == TurnSystem.Phase.STANDOFF and other.world.map.npc_battle == null,
		"An adjacent hero is still prioritized over the mentor")

func _test_generated_seed() -> void:
	var world := WorldState.new(30, RULES, SETTINGS, REGULAR, ELITE, true, true, true, false)
	var turns := TurnSystem.new(world, MATH, true, true)
	var post := world.map.mentor_cell
	for i in range(3):
		turns.wait_turn(i+1)
	var match_ := world.map.npc_battle
	_check(match_ != null and match_.is_active() and world.visible_cells().has(world.map.mentor_cell)
		and world.map.mentor_cell != post and world.player.cell == Vector2i(40, 90),
		"Generated expedition seed 30 has a visible natural battle after the resident moves into contact")
	if match_ == null:
		return
	_check(not turns.npc_help_offer().is_empty() and match_.allies[0].hp < match_.allies[0].max_hp
		and match_.opponents[0].hp < match_.opponents[0].max_hp,
		"The help offer leads to a real ongoing exchange of damage")
	var foe_hp := match_.opponents[0].hp
	var ally_hp := match_.allies[0].hp
	_check(turns.accept_npc_help(4, match_) and turns.skeleton_duel != null and turns.skeleton_duel.hp_at(0) == foe_hp
		and turns.skeleton_duel.friendly_actors[0].hp == ally_hp, "The natural generated battle transitions to the real damaged encounter")

func _test_late_arrival() -> void:
	var turns := _fixture()
	turns.wait_turn(1)
	var match_ := turns.world.map.npc_battle
	if match_ == null:
		return
	for i in range(1, match_.duration_turns + 1):
		turns.wait_turn(1 + i)
	var terminal_hp := turns.world.map.mentor_battle_hp
	_check(not match_.is_active() and match_.elapsed_turns <= match_.duration_turns
		and not turns.can_join_npc_battle() and not turns.join_npc_battle(40)
		and turns.world.player.experience == 0, "Expired or won background battle cannot be joined and gives no XP")
	match_.advance()
	_check(terminal_hp == turns.world.map.mentor_battle_hp, "Finished outcomes no longer tick")

func _test_defeated_resident() -> void:
	var turns := _fixture()
	var world := turns.world
	var cell := world.map.mentor_cell
	var mentor := FieldEncounter.mentor_snapshot(world.map)
	mentor.hp = 1
	var clash := NpcBattle.new([mentor], [world.enemies[0]])
	world.map.npc_battle = clash
	turns.wait_turn(1)
	_check(mentor.hp == 0 and world.map.mentor_battle_hp == 0 and world.map.mentor_cell == WorldState.NO_EXIT
		and not world.traversal_occupancy().has(cell), "A defeat in an NPC-only clash releases the mentor tile")

	var generated := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true)
	var raw := ExpeditionSave.encode_local(generated.map, generated.enemies)
	_check(generated.map.is_floor(raw["mentor_cell"]) and not RoomDungeon.topology(generated.map).is_empty(),
		"The legacy fixture has a real mentor position and the topology that normally spawns him")
	raw["mentor_battle_hp"] = 0
	var restored := ExpeditionSave.decode_local(raw, REGULAR, ELITE, RULES)
	_check(not restored.is_empty() and restored["map"].mentor_cell == WorldState.NO_EXIT,
		"A legacy zero-HP mentor is removed during decoding")
	if restored.is_empty():
		return
	var current: DungeonMap = restored["map"]
	var saved := ExpeditionSave.encode_local(current, restored["enemies"])
	restored = ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	generated._activate(WorldAtlas.ORIGIN, restored, current.start)
	_check(generated.map.mentor_battle_hp == 0 and generated.map.mentor_cell == WorldState.NO_EXIT,
		"A defeated mentor remains absent after saving again and activating the starting sector")


func _test_save() -> void:
	var turns := _fixture()
	turns.wait_turn(1)
	turns.wait_turn(2)
	var map := turns.world.map
	var match_ := map.npc_battle
	if match_ == null:
		return
	match_.help_request_seen = true
	var original_hp := turns.world.enemies[0].hp
	var original_stamina := turns.world.enemies[0].field_battle_stamina
	var raw := ExpeditionSave.encode_local(map, turns.world.enemies)
	var decoded := ExpeditionSave.decode_local(raw, REGULAR, ELITE, RULES)
	_check(not decoded.is_empty(), "Production sector codec reads an ongoing clash")
	if decoded.is_empty():
		return
	var restored: NpcBattle = decoded["map"].npc_battle
	_check(restored != null and restored.is_active() and restored.last_exchange.is_empty() and restored.elapsed_turns == 2
		and restored.opponents[0] == decoded["enemies"][0] and restored.opponents[0].hp == original_hp
		and restored.opponents[0].field_battle_stamina == original_stamina and restored.allies[0].hp == match_.allies[0].hp
		and restored.help_request_seen,
		"Save restores live actors by identity, timer, energy, health and offered help, not old visuals")
	match_.advance()
	if restored != null:
		restored.advance()
		_check(restored.opponents[0].hp == match_.opponents[0].hp and restored.allies[0].hp == match_.allies[0].hp,
			"Next exchange after save/load has identical losses")
	raw.erase("npc_battle")
	raw.erase("mentor_battle_stamina")
	raw["enemies"][0].erase("field_battle_stamina")
	decoded = ExpeditionSave.decode_local(raw, REGULAR, ELITE, RULES)
	_check(not decoded.is_empty() and decoded["map"].npc_battle == null and decoded["enemies"][0].field_battle_stamina == -1,
		"Legacy sectors load with no phantom clash or fabricated fatigue")
	turns.turn_count += 100
	turns._catch_up_npc_battle()
	_check(not match_.is_active() and match_.last_exchange.is_empty(),
		"Late return catches up elapsed world turns without replaying unseen effects")

func _test_protected_active_battle() -> void:
	var turns := _fixture()
	turns.wait_turn(1)
	var match_ := turns.world.map.npc_battle
	if match_ == null:
		return
	var world := turns.world
	world.player.cell = Vector2i(9, 7)
	var before := turns.turn_count
	_check(not turns.move(Vector2i.DOWN, 10) and turns.turn_count == before and not world.enemies[0].field_step_path.has(world.player.cell),
		"An already engaged NPC cannot be attacked by walking into the tile")
	turns.wait_turn(20)
	_check(turns.phase == TurnSystem.Phase.PLAYER and match_.elapsed_turns == 2,
		"The adjacent engaged foe cannot create a separate ambush")
	var unrelated := EnemyState.new(REGULAR, Vector2i(9, 6), 1, false, RULES)
	world.enemies.append(unrelated)
	turns.wait_turn(25)
	var encounter := turns.field_encounter
	_check(encounter != null and encounter.leader == unrelated and not encounter.roster.has(world.enemies[0])
		and encounter.friendlies.is_empty(), "Other standoffs cannot collect actors from an ongoing ambient battle")

func _test_fatigue() -> void:
	var window := PhysicalAttack.bounds(9.0, 1, PhysicalAttack.Move.SWORD)
	var exhausted := PhysicalAttack.damage_roll(window, PhysicalAttack.freshness(0, 15), 0.5)
	var fresh := PhysicalAttack.damage_roll(window, PhysicalAttack.freshness(15, 15), 0.5)
	_check(exhausted < fresh and exhausted >= window.x and fresh <= window.y,
		"Carried reserves bias arena weapon damage without moving the limits")

func _test_side_relations() -> void:
	var turns := _fixture()
	turns.wait_turn(1)
	var match_ := turns.world.map.npc_battle
	if match_ == null:
		return
	_check(match_.joinable_sides() == [0], "Authored allied-versus-hostile clash offers one legal side")
	match_.side_relations.assign([NpcBattle.Relation.NEUTRAL, NpcBattle.Relation.NEUTRAL])
	_check(match_.joinable_sides() == [0, 1], "The rules expose both eligible neutral parties to the picker")
	match_.side_relations.assign([NpcBattle.Relation.HOSTILE, NpcBattle.Relation.HOSTILE])
	_check(match_.joinable_sides().is_empty(), "Two hostile factions cannot be joined")

func _test_arsenal() -> void:
	var turns := _fixture()
	var one := turns.world.enemies[0]
	var two := EnemyState.new(REGULAR, Vector2i(9, 9), 1, false, RULES)
	one.hp = 60
	one.max_hp = 60
	two.hp = 60
	two.max_hp = 60
	var mentor := BattleAlly.new()
	mentor.spell_damage = 25
	var duel := ShieldSkeletonDuel.new(turns.world.player, one, 1, 1, 2, 1, [two], [mentor])
	var notes: Array[String] = []
	duel._load_slot(1)
	duel.professor_guarding = true
	duel.professor_charged = true
	duel._load_slot(0)
	var max_calc := mentor.calc
	duel._perform_friendly_turn(0, notes)
	var magic: Dictionary = duel.last_exchange[-1]
	_check(magic["kind"] == "spell" and magic["source_slot"] == BattleInitiative.friendly_slot(0)
		and magic["target_slot"] == 1 and magic["outcome"] == "hit" and magic["interrupted"]
		and magic["shatter"] and magic["hops"] == 0 and mentor.calc == max_calc - ProfessorDuel.FORCE_COST,
		"Mentor prioritizes a charged skeleton, pays his own math and hits without player input/reflection")
	_check(duel.hp_at(0) == 60 and duel.hp_at(1) == 60 - int(magic["damage"]) and not duel.professor_charged
		and not duel.professor_guarding and duel._reassembling, "The targeted foe scatters and loses its charge, not the untouched foe")
	duel._perform_enemy_turn(notes)
	_check(duel.last_exchange[-1]["kind"] == "reassemble" and not duel._reassembling,
		"The surviving skeleton spends exactly its next scheduled turn reassembling")

	duel._load_slot(0)
	duel.professor_hp = 60
	duel.professor_charged = false
	mentor.hp = 7
	duel._perform_friendly_turn(0, notes)
	_check(duel.last_exchange[-1]["kind"] == "heal" and duel.last_exchange[-1]["amount"] == 10
		and mentor.hp == 17 and mentor.heal_charges == 0, "Injured mentor can use his limited healing")
	mentor.hp = 38
	mentor.stamina = 1
	mentor.calc = 0
	duel._perform_friendly_turn(0, notes)
	_check(duel.last_exchange[-1]["kind"] == "rest" and mentor.stamina == 6, "Mentor catches breath when out of stamina")
	duel.professor_charged = true
	duel._load_slot(1)
	duel.professor_charged = true
	duel._perform_friendly_turn(0, notes)
	_check(duel.last_exchange[-1]["kind"] == "guard" and mentor.guarding, "A dry mentor guards against prepared attacks")
	duel._load_slot(0)
	duel.professor_charged = false
	duel._load_slot(1)
	duel.professor_charged = false
	mentor.turns_taken = 8
	duel._perform_friendly_turn(0, notes)
	_check(duel.last_exchange[-1]["kind"] == "charge" and mentor.charged and not mentor.guarding, "The heavy book attack winds up")
	duel._perform_friendly_turn(0, notes)
	_check(duel.last_exchange[-1]["kind"] == "book" and duel.last_exchange[-1]["charged"]
		and not mentor.charged and mentor.stamina == 3, "The charged book swing executes and spends reserves")

func _test_two_sided_reinforcements() -> void:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(26, 19))
	world.map.biome = RoomCatalog.Biome.STARTER
	for y in range(7, 17):
		for x in range(2, 25):
			world.map.carve(Vector2i(x, y))
	world.map.carve(Vector2i(10, 4))
	world.map.mentor_cell = Vector2i(12, 10)
	world.player.cell = Vector2i(3, 15)
	world.enemies.clear()
	var mentor := BattleAlly.new("Жульбэн", world.map.mentor_cell)
	var leader := EnemyState.new(REGULAR, Vector2i(13, 10), 1, false, RULES)
	leader.patrol_id = 7
	var within_7 := EnemyState.new(REGULAR, Vector2i(18, 11), 1, false, RULES)
	var same_patrol := EnemyState.new(REGULAR, Vector2i(22, 10), 1, false, RULES)
	same_patrol.patrol_id = 7
	var too_far := EnemyState.new(REGULAR, Vector2i(22, 11), 1, false, RULES)
	var cut_off := EnemyState.new(REGULAR, Vector2i(10, 4), 1, false, RULES)
	world.enemies.assign([leader, within_7, same_patrol, too_far, cut_off])
	var near := BattleAlly.new("Первый дружественный наблюдатель", Vector2i(8, 10))
	var far := BattleAlly.new("Второй дружественный наблюдатель", Vector2i(3, 11))
	var match_ := NpcBattle.new([mentor], [leader])
	var duration := match_.duration_turns
	var occupied := world.traversal_occupancy()
	for ally in [mentor, near, far]:
		occupied[ally.cell] = true
	occupied[world.player.cell] = true
	match_.gather_reinforcements(world, [near, far], {mentor: 3, far: 3})
	_check(match_.opponents == [leader, same_patrol, within_7] and match_.allies == [mentor, far, near]
		and match_.approaches.size() == 4, "Both sides gather, giving same patrols priority and 11 instead of 7 tiles")
	_check(match_.elapsed_turns == 0 and match_.last_exchange.is_empty() and match_.duration_turns > duration
		and match_.opponents.all(func(actor: EnemyState) -> bool: return actor.hp == actor.max_hp)
		and match_.allies.all(func(actor: BattleAlly) -> bool: return actor.hp == actor.max_hp),
		"Gather changes only positions/reserves and duration, never spends a turn or damages anyone")
	var routes_legal := true
	var endpoints := {}
	for approach in match_.approaches:
		var actor: Variant = approach["actor"]
		var origin: Vector2i = approach["origin"]
		var route: Array[Vector2i] = approach["route"]
		var p := origin
		var blocking := occupied.duplicate()
		blocking.erase(origin)
		for tile in route:
			routes_legal = routes_legal and world.map.can_step(p, tile, blocking)
			p = tile
		routes_legal = routes_legal and p == actor.cell and not endpoints.has(p)
		endpoints[p] = true
		occupied[p] = true
	_check(routes_legal and endpoints.size() == 4, "Every displayed route contains legal tiles and exclusively reserved arrivals")
	match_.gather_reinforcements(world, [near, far])
	_check(match_.opponents.size() == 3 and match_.allies.size() == 3 and match_.approaches.size() == 4,
		"Refreshing the initial call never recruits or relocates twice")

func _test_blocked_reinforcements() -> void:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(24, 15))
	world.map.biome = RoomCatalog.Biome.STARTER
	for x in range(2, 22):
		world.map.carve(Vector2i(x, 8))
	world.map.mentor_cell = Vector2i(12, 8)
	world.player.cell = Vector2i(20, 8)
	world.map.add_door(DungeonDoor.new(Vector2i(9, 8), Vector2i.RIGHT, DungeonDoor.State.LOCKED))
	world.enemies.clear()
	var leader := EnemyState.new(REGULAR, Vector2i(13, 8), 1, false, RULES)
	var blocked_foe := EnemyState.new(REGULAR, Vector2i(7, 8), 1, false, RULES)
	world.enemies.assign([leader, blocked_foe])
	var mentor := BattleAlly.new("Жульбэн", world.map.mentor_cell)
	var blocked_ally := BattleAlly.new("Дозорный", Vector2i(6, 8))
	var match_ := NpcBattle.new([mentor], [leader])
	match_.gather_reinforcements(world, [blocked_ally])
	_check(match_.allies == [mentor] and match_.opponents == [leader] and match_.approaches.is_empty()
		and blocked_foe.cell == Vector2i(7, 8) and blocked_ally.cell == Vector2i(6, 8),
		"A shut door blocks reinforcement of either side; actors aren't teleported through it")

func _test_generated_reinforcement() -> void:
	var world := WorldState.new(32, RULES, SETTINGS, REGULAR, ELITE, true, true, true, false)
	var turns := TurnSystem.new(world, MATH, true, true)
	for i in range(5):
		turns.wait_turn(i+1)
	var match_ := world.map.npc_battle
	# Population and pursuit alter exactly which wandering actors arrive in a
	# given seed. Explicit earlier fixtures assert two-sided recruitment.
	_check(match_ != null and match_.is_active() and match_.side_relations[0] == NpcBattle.Relation.ALLIED
		and world.visible_cells().has(world.map.mentor_cell), "Seed 32 shows a generated clash involving the mentor")
	if match_ == null:
		return
	var elapsed := match_.elapsed_turns
	var living_foes := match_.living_foes()
	var mentor_hp := match_.living_friends()[0].hp
	_check(turns.accept_npc_help(6, match_) and turns.skeleton_duel != null and turns.skeleton_duel.opponents == living_foes
		and match_.elapsed_turns == elapsed and turns.skeleton_duel.friendly_actors[0].hp == mentor_hp
		and mentor_hp < turns.skeleton_duel.friendly_actors[0].max_hp,
		"Answering a generated call retains the living roster and actual battle damage without a bonus exchange")
