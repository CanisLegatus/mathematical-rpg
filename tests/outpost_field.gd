extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	_footprints_and_turns()
	_running_impact()
	_telegraph_and_dodge()
	_portal_stops_flight()
	_mentor_impact()
	_pack_and_door_rules()
	print("OUTPOST_FIELD_OK: ", checks, ", failures: ", failures)
	quit(1 if failures else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _fixture(width := 22, height := 18) -> WorldState:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(width, height))
	world.map.biome = RoomCatalog.Biome.STARTER
	world.map.exit = Vector2i(-1, -1)
	world.map.mentor_cell = Vector2i(-1, -1)
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			world.map.carve(Vector2i(x, y))
	world.map.start = Vector2i(2, 2)
	world.player.cell = world.map.start
	world._residents[world.coordinates] = {"map": world.map, "enemies": world.enemies}
	world.reveal_from_player()
	return world


func _footprints_and_turns() -> void:
	var world := _fixture()
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(4, 4), 1, false, RULES)
	world.enemies.append(giant)
	_check(giant.occupied_cells().size() == 4 and world.enemy_at(Vector2i(5, 5)) == giant
		and world.enemy_occupancy().size() == 4 and giant.field_center() == Vector2(4.5, 4.5), "All four footprint cells count as the same enemy")
	var occupied := world.traversal_occupancy()
	_check(EnemyFieldGeometry.can_step(world.map, giant.cell, Vector2i(5, 5), 2, occupied), "A giant can advance diagonally through a broad floor")
	world.map.block(Vector2i(6, 4))
	_check(not EnemyFieldGeometry.can_step(world.map, giant.cell, Vector2i(5, 5), 2, occupied),
		"A diagonal anchor alone cannot slide the giant's shoulder through a corner")
	world.map.carve(Vector2i(6, 4))
	world.map.portals[Vector2i(6, 5)] = Vector3i.ZERO
	_check(not EnemyFieldGeometry.can_step(world.map, giant.cell, Vector2i(5, 4), 2, occupied), "A giant cannot straddle a portal")
	world.map.portals.clear()

	giant.start_charge_step(Vector2i.LEFT)
	giant.gain_field_charge()
	var speed_boost := giant.charge_speed_bonus
	_check(giant.charge_can_correct(Vector2i(-1, 1)) and giant.charge_can_correct(Vector2i(-1, -1)),
		"Heading 4 admits the 1 and 7 key lanes")
	_check(not giant.start_charge_step(Vector2i(-1, -1)) and giant.charge_heading == Vector2i.LEFT
		and giant.charge_speed_bonus == speed_boost, "An allowed diagonal correction preserves the original reference vector")
	_check(giant.start_charge_step(Vector2i.UP) and giant.charge_speed_bonus == 0,
		"Turning to 8 from original 4 breaks momentum even if the previous step was 7")
	giant.gain_field_charge()
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var local := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	var saved_foes: Array = local.get("enemies", [])
	var loaded: EnemyState = null if saved_foes.is_empty() else saved_foes[0]
	_check(loaded != null and loaded.profile.kind == EnemyProfile.Kind.DROWNED and loaded.field_footprint() == 2
		and loaded.charge_heading == Vector2i.UP and loaded.charge_speed_bonus == giant.charge_speed_bonus,
		"Save keeps the stable archetype, entire body and current momentum")
	world.player.cell = Vector2i(6, 5)
	var turns := TurnSystem.new(world, MATH, true, true)
	_check(turns.move(Vector2i.LEFT, 1) and turns.phase == TurnSystem.Phase.STANDOFF
		and turns.field_encounter.leader == giant, "The player can initiate combat by attacking a non-anchor footprint cell")


func _running_impact() -> void:
	var world := _fixture(20, 12)
	for y in range(1, 11):
		if y != 4 and y != 5:
			for x in range(1, 19):
				world.map.block(Vector2i(x, y))
	world.map.start = Vector2i(12, 4)
	world.player.cell = world.map.start
	world.player.max_hp = 90
	world.player.hp = 70
	world.player.wound_hp = 5
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(2, 4), 1, false, RULES)
	world.enemies.append(giant)
	var turns := TurnSystem.new(world, MATH, true, true)
	var peak := 0
	var events: Array[Dictionary] = []
	for n in range(1, 14):
		turns.wait_turn(n)
		peak = maxi(peak, giant.charge_speed_bonus)
		events = turns.take_field_impacts()
		if not events.is_empty() or turns.phase != TurnSystem.Phase.PLAYER:
			break
	_check(peak >= EnemyState.CHARGE_READY, "A long visible pursuit organically earns running speed")
	var event: Dictionary = events.front() if not events.is_empty() else {}
	_check(events.size() == 1 and event.get("victim") == &"player" and event.get("wall") == true
		and event.get("origin") == Vector2i(12, 4) and event.get("finish") == Vector2i(18, 4)
		and event.get("impact") == Vector2i(19, 4) and event.get("path", []).size() == 6,
		"Field collision emits authoritative origin, entire empty route, and first wall")
	_check(world.player.hp == 35 and world.player.cell == Vector2i(18, 4) and world.player.wound_hp == 5
		and giant.charge_speed_bonus == 0 and turns.phase == TurnSystem.Phase.PLAYER and turns.take_field_impacts().is_empty(),
		"Wall slam deals exactly half current HP once, leaves wounds intact, and does not enter the arena")


func _telegraph_and_dodge() -> void:
	var world := _fixture()
	world.player.cell = Vector2i(9, 8)
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(6, 8), 1, false, RULES)
	giant.charge_heading = Vector2i.RIGHT
	giant.charge_speed_bonus = 96
	world.enemies.append(giant)
	var turns := TurnSystem.new(world, MATH, true, true)
	var hp := world.player.hp
	turns.wait_turn(1)
	_check(giant.charge_ready() and turns.phase == TurnSystem.Phase.PLAYER and turns.take_field_impacts().is_empty()
		and world.player.hp == hp, "Crossing the threshold at melee range waits for a real player decision")
	# From the corner of the threatened sweep, one sideways step makes the
	# next strike point 90 degrees from original 6 rather than admissible 9.
	world.player.cell = Vector2i(9, 7)
	world.reveal_from_player()
	_check(turns.move(Vector2i.LEFT, 2) and turns.take_field_impacts().is_empty() and world.player.hp == hp,
		"The player can sidestep the telegraphed lane rather than take automatic wall damage")


func _portal_stops_flight() -> void:
	var world := _fixture()
	world.player.cell = Vector2i(11, 6)
	var portal := Vector2i(14, 6)
	world.map.portals[portal] = world.coordinates + Vector3i.RIGHT
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(9, 6), 1, false, RULES)
	giant.charge_heading = Vector2i.RIGHT
	giant.charge_speed_bonus = 144
	world.enemies.append(giant)
	var turns := TurnSystem.new(world, MATH, true, true)
	var hp := world.player.hp
	turns.wait_turn(1)
	var events := turns.take_field_impacts()
	_check(events.size() == 1 and events[0]["wall"] == false and events[0]["damage"] == 0
		and world.player.hp == hp and world.player.cell == Vector2i(13, 6) and events[0]["impact"] == portal,
		"Knockback can travel up to a sector boundary, but never changes sector or fabricates a wall hit")


func _mentor_impact() -> void:
	var world := _fixture(18, 14)
	world.map.mentor_cell = Vector2i(11, 6)
	world.map.mentor_battle_hp = 32
	world.player.cell = Vector2i(3, 10)
	var giant := EnemyState.new(OutpostRoster.DROWNED, Vector2i(9, 6), 1, false, RULES)
	giant.charge_heading = Vector2i.RIGHT
	giant.charge_speed_bonus = 144
	world.enemies.append(giant)
	var turns := TurnSystem.new(world, MATH, true, true)
	turns.wait_turn(1)
	var events := turns.take_field_impacts()
	_check(events.size() == 1 and events[0]["victim"] == &"mentor" and world.map.mentor_battle_hp == 16
		and world.map.mentor_cell == Vector2i(16, 6) and world.map.npc_battle == null,
		"The same charge targets and throws an ally, without changing it into a hero-only arena")


func _pack_and_door_rules() -> void:
	var world := _fixture(60, 42)
	var wave := SkeletonPatrols.new(world)
	var rats := wave._spawn_batch(11, 2, false, EnemyProfile.Kind.RAT)
	_check(rats >= 5 and world.enemies.all(func(e: EnemyState) -> bool:
		return e.profile.kind == EnemyProfile.Kind.RAT and e.patrol_id > 0),
		"Rat spawn requests produce packs, not lone skulls or mixed undead")
	var before := world.enemies.size()
	var mixed := wave._spawn_batch(10, 4, true, EnemyProfile.Kind.JESTER)
	var made_jester := mixed >= 2 and world.enemies[-1].profile.kind == EnemyProfile.Kind.JESTER and world.enemies[before].profile.kind == EnemyProfile.Kind.SHIELD
	before = world.enemies.size()
	mixed = wave._spawn_batch(10, 5, true, EnemyProfile.Kind.PRIEST)
	_check(made_jester and mixed >= 2 and world.enemies[-1].profile.kind == EnemyProfile.Kind.PRIEST
		and world.enemies[before].profile.kind == EnemyProfile.Kind.SHIELD, "Specialists can accompany regular shield patrols")
	_check(wave._spawn_batch(1, 6, false, EnemyProfile.Kind.DROWNED) == 1 and world.enemies[-1].field_footprint() == 2,
		"The rare giant deployment picks a tested wide spawn")

	var corridor := _fixture(16, 12)
	for y in range(1, 11):
		if y != 4:
			for x in range(1, 15):
				corridor.map.block(Vector2i(x, y))
	corridor.map.start = Vector2i(12, 4)
	corridor.player.cell = corridor.map.start
	var door := DungeonDoor.new(Vector2i(7, 4), Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	corridor.map.add_door(door)
	var rat := EnemyState.new(OutpostRoster.RAT, Vector2i(6, 4), 1, false, RULES)
	rat.behavior = EnemyState.Behavior.CHASE
	rat.patrol_target = corridor.player.cell
	rat.patrol_memory = 6
	corridor.enemies.append(rat)
	var turns := TurnSystem.new(corridor, MATH, true, true)
	for n in range(1, 4):
		turns.wait_turn(n)
	_check(door.state == DungeonDoor.State.CLOSED and rat.cell.x < 7 and turns.phase == TurnSystem.Phase.PLAYER,
		"A rat with active pursuit memory cannot open or smash a closed door")
