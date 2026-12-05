extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")
const MATH = preload("res://data/arithmetic.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _fixture() -> WorldState:
	var world := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true, false)
	world.map = DungeonMap.new(Vector2i(16, 16))
	world.map.biome = RoomCatalog.Biome.STARTER
	for y in range(1, 15):
		for x in range(1, 15):
			world.map.carve(Vector2i(x, y))
	world.map.start = Vector2i(3, 8)
	world.player.cell = world.map.start
	world.map.mentor_cell = Vector2i(8, 8)
	world._residents[world.coordinates] = {"map": world.map, "enemies": world.enemies}
	world.reveal_from_player()
	return world


func _run() -> void:
	_test_relations_and_distance()
	_test_pursuit_redirect()
	_test_proactive_motion_and_save()
	await _test_resident_sprite()
	print("FIELD_AGGRO_OK: ", checks, ", failures: ", failures)
	quit(1 if failures else 0)


func _test_relations_and_distance() -> void:
	var world := _fixture()
	world.map.field_hostilities = {&"keepers": [&"raiders"], &"raiders": [&"keepers"]}
	var origin := Vector2i(3, 3)
	var near := FieldAggro.Target.new(11, Vector2i(5, 3), &"raiders")
	var far := FieldAggro.Target.new(12, Vector2i(3, 7), &"raiders")
	var neutral := FieldAggro.Target.new(13, Vector2i(3, 4), &"merchants")
	var targets: Array[FieldAggro.Target] = [near, far, neutral]
	var blockers: Dictionary = {}
	for y in range(1, 7):
		blockers[Vector2i(4, y)] = true  # Bodies do not occlude sight.
	var selection := FieldAggro.pick(world, origin, &"keepers", 8, targets, blockers, near.id)
	_check(selection != null and selection.target == far, "The shorter walk wins despite a nearer coordinate and an old target")
	selection = FieldAggro.pick(world, origin, &"merchants", 8, targets, {})
	_check(selection == null, "Unknown factions and merchants remain neutral")
	var tied := FieldAggro.Target.new(14, Vector2i(1, 3), &"raiders")
	targets = [near, tied]
	selection = FieldAggro.pick(world, origin, &"keepers", 8, targets, {}, tied.id)
	_check(selection != null and selection.target == tied, "Equal path lengths preserve an existing focus")
	selection = FieldAggro.pick(world, near.cell, &"raiders", 8, [FieldAggro.Target.new(1, origin, &"keepers")], {})
	_check(selection != null and selection.target.id == 1, "The reverse matchup uses the same faction rules")

	for y in range(1, 15):
		if y != 3:
			world.map.block(Vector2i(4, y))
	world.map.add_door(DungeonDoor.new(Vector2i(4, 3), Vector2i.RIGHT, DungeonDoor.State.CLOSED))
	selection = FieldAggro.pick(world, origin, &"keepers", 8, [near], {})
	_check(selection == null, "A shorter route behind a closed door is not a visible target")


func _test_pursuit_redirect() -> void:
	var world := _fixture()
	world.player.cell = Vector2i(6, 8)
	world.map.mentor_cell = Vector2i(5, 9)
	var foe := EnemyState.new(REGULAR, Vector2i(4, 8), 1, false, RULES)
	foe.behavior = EnemyState.Behavior.CHASE
	foe.patrol_memory = 6
	foe.patrol_target = world.player.cell
	foe.field_focus = SkeletonPatrols.HERO_ID
	world.enemies.append(foe)
	var turns := TurnSystem.new(world, MATH, true, true)
	var moved := turns.move(Vector2i.RIGHT, 1)
	var clash := world.map.npc_battle
	_check(moved and turns.phase == TurnSystem.Phase.PLAYER and turns.field_encounter == null
		and foe.field_focus == SkeletonPatrols.RESIDENT_ID and clash != null and clash.locks(foe)
		and clash.locks_mentor(world.map.mentor_cell), "A chasing skeleton intercepts the closer defender instead of continuing after the player")


func _test_proactive_motion_and_save() -> void:
	var world := _fixture()
	var slow := REGULAR.duplicate() as EnemyProfile
	slow.speed = 35
	var foe := EnemyState.new(slow, Vector2i(12, 8), 1, false, RULES)
	world.enemies.append(foe)
	world.map.mentor_traits["speed"] = 115
	var turns := TurnSystem.new(world, MATH, true, true)
	turns.wait_turn(1)
	var post := world.map.mentor_cell
	_check(post != Vector2i(8, 8) and post.distance_squared_to(foe.cell) < 16 and world.map.npc_battle == null
		and world.map.mentor_step_path == [post] and foe.cell == Vector2i(12, 8),
		"The defender proactively approaches before either actor is in striking range")
	var saved := ExpeditionSave.encode_local(world.map, world.enemies)
	var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	var map: DungeonMap = restored.get("map")
	_check(map != null and map.mentor_cell == post and map.mentor_step_remainder == 15,
		"The new resident position and fractional movement survive save and continue")
	for n in range(2, 6):
		if world.map.npc_battle != null:
			break
		turns.wait_turn(n)
	var clash := world.map.npc_battle
	_check(clash != null and clash.is_active() and world.map.mentor_cell.distance_squared_to(foe.cell) <= 2,
		"The defender's approach produces a real map clash at contact")


func _test_resident_sprite() -> void:
	root.size = Vector2i(444, 888)
	var game = (load("res://game/ui/main.tscn") as PackedScene).instantiate()
	game._save_path = "user://test-aggro-%d.save" % Time.get_ticks_usec()
	root.add_child(game)
	await process_frame
	var world := _fixture()
	world.player.cell = Vector2i(6, 8)
	world.enemies.append(EnemyState.new(REGULAR, Vector2i(12, 8), 1, false, RULES))
	world.reveal_from_player()
	game._begin_world(world, 0)
	await process_frame
	game._wait_button.pressed.emit()
	await create_timer(0.35).timeout
	var view: DungeonView = game._dungeon_view
	var sprite: Sprite2D = view._residents.get_node_or_null("ProfessorZhulben")
	_check(sprite != null and sprite.get_meta(&"cell") == world.map.mentor_cell
		and sprite.position.is_equal_approx(view._tile_position(world.map.mentor_cell))
		and world.map.mentor_cell != Vector2i(8, 8), "Player-facing map and interaction cell follow the resident's actual movement")
	game.queue_free()
	await process_frame
