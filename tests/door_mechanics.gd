extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")
const ENTRY := Vector2i(2, 3)
const DOOR := Vector2i(3, 3)
const TRACK := Vector2i(4, 3)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_obstacle()
	_test_turns_and_fog()
	_test_locked()
	_test_occupied()
	_test_swing()
	_test_foley()
	_test_charge_engages_before_a_second_step()
	_test_gateway_charge()
	_test_persistence()
	if _failures == 0:
		print("DOOR_MECHANICS_OK: %d checks" % _checks)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _fixture() -> WorldState:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(10, 7))
	world.map.biome = RoomCatalog.Biome.STARTER
	world.map.start = ENTRY
	world.map.exit = WorldState.NO_EXIT
	for x in range(2, 9):
		world.map.carve(Vector2i(x, 3))
	world.player.cell = ENTRY
	world.reveal_from_player()
	return world


func _test_locked() -> void:
	var world := _fixture()
	var door := DungeonDoor.new(DOOR, Vector2i.RIGHT, DungeonDoor.State.LOCKED)
	_check(world.map.add_door(door), "A locked door may occupy a valid opening")
	world.reveal_from_player()
	_check(not world.map.can_step(ENTRY, DOOR) and not world.visible_cells().has(TRACK),
		"Locks block both movement and vision")
	var snapshot := ExpeditionSave.encode_local(world.map, [])
	var decoded := ExpeditionSave.decode_local(snapshot, REGULAR, ELITE, RULES)
	_check(not decoded.is_empty() and decoded["map"].door_at(DOOR).state == DungeonDoor.State.LOCKED,
		"Locked state survives saving and loading")
	var turns := TurnSystem.new(world, MATH)
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.OPEN, 100) and turns.turn_count == 0,
		"A lock cannot be opened and attempting it does not spend a turn")
	_check(turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 200) and turns.turn_count == 1
		and door.state == DungeonDoor.State.BROKEN and world.player.cell == DOOR,
		"Forcing a locked door advances one tile and spends one turn")


func _test_obstacle() -> void:
	var world := _fixture()
	var map := world.map
	var door := DungeonDoor.new(DOOR, Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	_check(map.add_door(door) and map.door_at(DOOR) == door and map.adjacent_door(ENTRY) == door,
		"Door lookup and cardinal adjacency")
	_check(map.is_surface(DOOR) and not map.is_floor(DOOR), "Door preserves floor art but blocks movement")
	_check(ExplorationMap.route(world, TRACK).is_empty() and not map.can_step(ENTRY, DOOR),
		"Path traversal and steps cannot cross a closed door")
	_check(map.movement_distances(ENTRY)[map.index(TRACK)] == -1, "Enemy movement graph respects closed doors")
	var diagonal_target := DOOR + Vector2i.UP
	map.carve(diagonal_target)
	map.carve(ENTRY + Vector2i.UP)
	_check(not map.can_step(ENTRY, diagonal_target), "Diagonal cannot cut a closed-door flank")
	_check(map.adjacent_door(ENTRY + Vector2i.UP) == null, "Diagonal proximity does not expose a door")
	_check(not map.add_door(DungeonDoor.new(DOOR, Vector2i.RIGHT))
		and not map.add_door(DungeonDoor.new(TRACK, Vector2i(1, 1)))
		and not map.add_door(DungeonDoor.new(Vector2i.ZERO, Vector2i.RIGHT)), "Reject duplicate, invalid direction, or no floor")
	door.state = DungeonDoor.State.OPEN
	_check(map.can_step(ENTRY, diagonal_target), "Opening restores legal diagonal without altering terrain")
	door.state = DungeonDoor.State.BROKEN
	_check(ExplorationMap.route(world, TRACK) == [DOOR, TRACK], "Broken door stays permanently passable")


func _test_turns_and_fog() -> void:
	var world := _fixture()
	# Reset the fixture's knowledge before testing visibility from behind a new barrier.
	world._known_cells.clear()
	var door := DungeonDoor.new(DOOR, Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	world.map.add_door(door)
	world.reveal_from_player()
	_check(world.visible_cells().has(DOOR) and not world.visible_cells().has(TRACK),
		"Closed door is visible while floor behind it is occluded")
	var enemy := EnemyState.new(REGULAR, Vector2i(6, 3), 1, false, RULES)
	enemy.behavior = EnemyState.Behavior.CHASE
	enemy.field_step_remainder = 25
	world.enemies.append(enemy)
	var turns := TurnSystem.new(world, MATH)
	_check(not turns.move(Vector2i.RIGHT, 100) and turns.turn_count == 0,
		"Bumping a closed door does not open it or spend a turn")
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 100)
		and not turns.act_on_door(TRACK, DungeonDoor.Action.OPEN, 100)
		and not turns.act_on_door(DOOR, 99, 100) and turns.turn_count == 0, "Invalid action spends no turn")
	_check(turns.act_on_door(DOOR, DungeonDoor.Action.OPEN, 200) and door.state == DungeonDoor.State.OPEN
		and turns.turn_count == 1 and world.player.cell == ENTRY and enemy.cell == Vector2i(5, 3),
		"Opening spends one turn, doesn't move the player, and gives a chasing enemy its turn")
	_check(world.visible_cells().has(TRACK), "Opening immediately restores view through the door")
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 250) and door.state == DungeonDoor.State.OPEN
		and turns.turn_count == 1, "Only a closed door can be forced open")
	_check(turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 300) and door.state == DungeonDoor.State.CLOSED
		and turns.turn_count == 2 and enemy.cell == Vector2i(5, 3), "Closing spends one turn and blocks pursuit")
	_check(not world.visible_cells().has(TRACK) and world.explored_cells().has(TRACK),
		"Closing hides live vision but does not erase explored map memory")
	_check(turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 400) and door.state == DungeonDoor.State.BROKEN
		and turns.turn_count == 3 and enemy.cell == TRACK and world.player.cell == DOOR,
		"Breaking advances into the opening in one turn and reopens pursuit")
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 500)
		and not turns.act_on_door(DOOR, DungeonDoor.Action.OPEN, 500)
		and not turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 500)
		and turns.turn_count == 3, "Broken door cannot be operated again")
	_check(turns.move(Vector2i.RIGHT, 600) and turns.phase == TurnSystem.Phase.COMBAT
		and turns.combat.enemy == enemy, "Movement through a broken door can lead to normal combat")


func _test_charge_engages_before_a_second_step() -> void:
	var world := _fixture()
	var door := DungeonDoor.new(DOOR, Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	world.map.add_door(door)
	var enemy := EnemyState.new(REGULAR, TRACK, 1, false, RULES)
	world.enemies.append(enemy)
	var turns := TurnSystem.new(world, MATH)
	_check(turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 100),
		"Hero rams an unoccupied doorway")
	_check(world.player.cell == DOOR and door.state == DungeonDoor.State.BROKEN and turns.turn_count == 1
		and turns.combat != null and turns.combat.enemy == enemy,
		"Enemy engages from the hero's new position in the same one-turn action")


func _charge_fixture_gate() -> Dictionary:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true)
	for foe: EnemyState in world.enemies:
		foe.hp = 0
		foe.behavior = EnemyState.Behavior.DEAD
	for cell: Vector2i in world.map.portals:
		var door := world.map.door_at(cell)
		if door == null:
			continue
		var inward := cell - door.axis
		if world.map.is_floor(inward):
			door.state = DungeonDoor.State.CLOSED
			world.player.cell = inward
			world.reveal_from_player()
			return {"world": world, "cell": cell}
	return {}


func _test_gateway_charge() -> void:
	var fixture := _charge_fixture_gate()
	if fixture.is_empty():
		_check(false, "Generated expedition lacks a horizontal, approachable door")
		return
	var world: WorldState = fixture["world"]
	var cell: Vector2i = fixture["cell"]
	var origin := world.coordinates
	var target: Vector3i = world.map.portals[cell]
	var turns := TurnSystem.new(world, MATH)
	_check(turns.act_on_door(cell, DungeonDoor.Action.BREAK, 100) and turns.turn_count == 1
		and world.player.cell == cell and world.coordinates == origin and world.generated_sector_count() == 1,
		"Ramming an exterior gate stops in its opening without loading a new sector")
	_check(turns.can_cross_broken_gateway(), "Broken exterior gate has a deliberate onward action")
	var path := "user://door-charge-gate-%d.save" % Time.get_ticks_usec()
	_check(world.save_expedition(turns.turn_count, path) == OK, "Save while standing in rammed exterior gateway")
	var saved := WorldState.load_expedition(RULES, SETTINGS, REGULAR, ELITE, path)
	_check(saved.has("world"), "Reload while standing in rammed exterior gateway")
	if saved.has("world"):
		var restored: WorldState = saved["world"]
		turns = TurnSystem.new(restored, MATH)
		turns.turn_count = saved["turn_count"]
		_check(restored.player.cell == cell and restored.coordinates == origin and turns.can_cross_broken_gateway()
			and turns.cross_broken_gateway() and restored.coordinates == target and turns.turn_count == 2,
			"Explicit crossing still works after reload and spends a separate turn")
	ExpeditionSave.clear(path)

	fixture = _charge_fixture_gate()
	world = fixture["world"]
	cell = fixture["cell"]
	origin = world.coordinates
	target = world.map.portals[cell]
	turns = TurnSystem.new(world, MATH)
	var outward := Vector2i(target.x - origin.x, target.y - origin.y)
	_check(turns.act_on_door(cell, DungeonDoor.Action.BREAK, 100)
		and turns.move(outward, 200) and world.coordinates == target and turns.turn_count == 2,
		"Outward cardinal key after the charge crosses the gate in its own turn")


func _test_occupied() -> void:
	var world := _fixture()
	var door := DungeonDoor.new(DOOR, Vector2i.LEFT)
	world.map.add_door(door)
	var enemy := EnemyState.new(REGULAR, DOOR, 1, false, RULES)
	world.enemies.append(enemy)
	var turns := TurnSystem.new(world, MATH)
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 100) and door.state == DungeonDoor.State.OPEN
		and turns.turn_count == 0, "Cannot close onto a living enemy")
	world.player.cell = DOOR
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 200) and turns.turn_count == 0,
		"Cannot close while standing in the opening")
	world.player.cell = ENTRY + Vector2i.UP
	world.map.carve(world.player.cell)
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 300) and turns.turn_count == 0,
		"Cannot work on a door diagonally")
	world.player.cell = ENTRY
	_check(turns.move(Vector2i.RIGHT, 400) and turns.phase == TurnSystem.Phase.COMBAT,
		"Fixture starts combat by stepping toward the enemy")
	_check(not turns.act_on_door(DOOR, DungeonDoor.Action.BREAK, 500) and turns.turn_count == 1,
		"Door actions cannot interrupt combat")


func _test_swing() -> void:
	for axis: Vector2i in DungeonMap.DIRECTIONS:
		var world := _fixture()
		var blade := DungeonDoor.new(DOOR, axis, DungeonDoor.State.CLOSED)
		world.map.add_door(blade)
		var turns := TurnSystem.new(world, MATH)
		for away: Vector2i in [axis, -axis]:
			world.map.carve(DOOR - away)
			world.player.cell = DOOR - away
			_check(turns.act_on_door(DOOR, DungeonDoor.Action.OPEN, 100)
				and blade.swing_direction == away, "Opening swings away from all four approaches")
			var visual := DungeonDoorView.new()
			visual.setup(blade, RoomCatalog.Biome.STARTER, 128.0)
			var open_tip := Vector2.RIGHT.rotated(visual._hinge.rotation + visual.rotation)
			_check(open_tip.dot(Vector2(away)) > 0.99, "Rendered leaf ends on the far side of the door")
			visual.free()
			_check(turns.act_on_door(DOOR, DungeonDoor.Action.CLOSE, 200), "Closing allows a subsequent push from the opposite side")
			var encoded := ExpeditionSave.encode_local(world.map, [])
			var saved := ExpeditionSave.decode_local(encoded, REGULAR, ELITE, RULES)
			_check(saved["map"].door_at(DOOR).swing_direction == away, "Opening side survives saving")


func _test_persistence() -> void:
	var world := _fixture()
	var map := world.map
	var closed_gate := Vector2i(5, 3)
	var broken_gate := Vector2i(6, 3)
	var portal_target: Vector3i = world.global_map.neighbors(world.coordinates)[0]
	map.portals[closed_gate] = portal_target
	map.add_door(DungeonDoor.new(DOOR, Vector2i.RIGHT))
	map.add_door(DungeonDoor.new(closed_gate, Vector2i.LEFT, DungeonDoor.State.CLOSED))
	map.add_door(DungeonDoor.new(broken_gate, Vector2i.UP, DungeonDoor.State.BROKEN))
	# A dead foe, unlike a living one, does not prevent closing a door.
	var corpse := EnemyState.new(REGULAR, closed_gate, 1, false, RULES)
	corpse.hp = 0
	corpse.behavior = EnemyState.Behavior.DEAD
	world.enemies.append(corpse)
	world._residents[world.coordinates] = {"map": map, "enemies": world.enemies}
	var path := "user://door-mechanics-%d.save" % Time.get_ticks_usec()
	_check(world.save_expedition(13, path) == OK, "Write current expedition save")
	var restored := WorldState.load_expedition(RULES, SETTINGS, REGULAR, ELITE, path)
	_check(restored.has("world") and restored.get("turn_count") == 13, "Read current save with closed gate and corpse")
	if restored.has("world"):
		var reload: WorldState = restored["world"]
		_check(reload.map.doors.size() == 3 and reload.map.door_at(DOOR).state == DungeonDoor.State.OPEN
			and reload.map.door_at(closed_gate).state == DungeonDoor.State.CLOSED
			and reload.map.door_at(closed_gate).axis == Vector2i.LEFT
			and reload.map.door_at(broken_gate).state == DungeonDoor.State.BROKEN,
			"Every precise door state and signed approach survives serialization")
		_check(reload.map.portals[closed_gate] == portal_target and reload.map.is_surface(closed_gate)
			and not reload.map.is_floor(closed_gate) and reload.enemies.size() == 1 and reload.enemies[0].hp == 0,
			"Closed door does not erase the paired portal, ground or corpse")

	var raw := ExpeditionSave.read(path)
	if not raw.is_empty():
		var legacy: Dictionary = raw["locals"][world.coordinates]
		legacy.erase("doors")
		_check(ExpeditionSave.write(path, raw) == OK, "Write v0.5.0-shaped fixture with no doors field")
		var old := WorldState.load_expedition(RULES, SETTINGS, REGULAR, ELITE, path)
		_check(old.has("world") and old["world"].map.doors.is_empty() and old["world"].map.tiles == map.tiles
			and old["world"].map.portals == map.portals and old["world"].map.is_floor(closed_gate),
			"v0.5.0 fixture loads exactly without inserting new barriers")
	ExpeditionSave.clear(path)

	var invalid := ExpeditionSave.encode_local(map, world.enemies)
	invalid["doors"][0]["axis"] = Vector2i(1, 1)
	_check(ExpeditionSave.decode_local(invalid, REGULAR, ELITE, RULES).is_empty(), "Reject invalid state metadata")
	invalid = ExpeditionSave.encode_local(map, world.enemies)
	invalid["doors"].append(invalid["doors"][0].duplicate())
	_check(ExpeditionSave.decode_local(invalid, REGULAR, ELITE, RULES).is_empty(), "Reject duplicated saved door")
	invalid = ExpeditionSave.encode_local(map, world.enemies)
	invalid["enemies"][0]["hp"] = 1
	_check(ExpeditionSave.decode_local(invalid, REGULAR, ELITE, RULES).is_empty(), "Reject living foe occupying a closed door from corrupted save")


func _test_foley() -> void:
	var door := DungeonDoor.new(DOOR, Vector2i.RIGHT, DungeonDoor.State.CLOSED)
	var view := DungeonDoorView.new()
	root.add_child(view)
	view.setup(door, RoomCatalog.Biome.STARTER, 128.0)
	_check(view._foley == null, "Rebuilding a sector does not play an interaction sound")
	view.sync(door)
	_check(view._foley == null, "An unchanged door state stays silent")
	door.state = DungeonDoor.State.OPEN
	view.sync(door)
	var player := view._foley
	_check(player != null and player.stream == DungeonDoorView.OPEN_SFX and player.playing,
		"Swinging the door open plays the hinge recording")
	door.state = DungeonDoor.State.CLOSED
	view.sync(door)
	_check(player != null and player.stream == DungeonDoorView.CLOSE_SFX and player.playing,
		"Swinging shut plays its own latch recording")
	if player != null:
		player.stop()
	view.sync(door)
	_check(player != null and not player.playing, "Refreshing the same state does not replay the latch")
	door.state = DungeonDoor.State.BROKEN
	view.sync(door, true, Vector2.RIGHT)
	_check(view._burst != null and player != null and not player.playing,
		"Breaking the door uses the existing burst, not opening or closing Foley")
	view.free()
