extends SceneTree
## Driven by the same rig and contact signals as ProfessorArena. Fixed steps
## make wall/floor bounces and staggered recovery deterministic in CI.

var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, why: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		push_error(why)

func _run() -> void:
	root.size = Vector2i(444, 888)
	var stage := Control.new()
	stage.size = Vector2(444, 440)
	root.add_child(stage)
	var names := {}
	for kind in [EnemyProfile.Kind.PRIEST, EnemyProfile.Kind.JESTER]:
		var rig := OutpostFoeAnimator.new()
		stage.add_child(rig)
		rig.size = Vector2(188, 240)
		var heading := 1.0 if kind == EnemyProfile.Kind.PRIEST else -1.0
		rig.position = Vector2(220 if heading > 0 else 31, 130)
		rig.configure(kind)
		rig.set_process(false)
		rig._rng.seed = 477
		var art := rig._bone_atlas
		_check(art != null and rig._bone_regions.size() == 16,
			"Every skeletal archetype has its own atlas of 16 distinct opaque parts")
		if art == null:
			continue
		names[art.resource_path] = true
		var overlap := false
		for i in range(rig._bone_regions.size()):
			for j in range(i):
				overlap = overlap or rig._bone_regions[i].intersects(rig._bone_regions[j])
		_check(not overlap, "Every fragment source is isolated from other bones")
		var stats: Array[Variant] = [0, 0, 0, Vector2.ZERO]
		rig.wall_impact.connect(func(point: Vector2, incoming: Vector2) -> void:
			stats[0] += 1
			stats[3] = Vector2(point.x, incoming.x)
		)
		rig.reassembly_started.connect(func() -> void: stats[1] += 1)
		rig.shatter_finished.connect(func() -> void: stats[2] += 1)
		rig.shatter(Vector2(heading, 0), true)
		_check(rig._fragments.size() == 16 and rig._fragments[0].vel.x * heading > 250.0,
			"The skull and fifteen other pieces start as separate bodies and travel with the hit")
		var skull := rig._fragments[0]
		var closest_floor := false
		for i in range(50):
			rig._process(1.0 / 60.0)
			closest_floor = closest_floor or is_equal_approx(rig._fragments[12].pos.y, rig._fragments[12].floor_y)
		var actual_wall: Vector2 = stats[3]
		_check(skull.wall_hits > 0 and skull.vel.x * heading <= 0.0 and stats[0] == 1
			and is_equal_approx(actual_wall.x, stage.size.x * (0.945 if heading > 0.0 else 0.055))
			and is_equal_approx(actual_wall.y, heading), "The head rebounds from the correct arena wall, emitting one actual contact")
		_check(closest_floor, "A separated foot reaches the floor plane before rebuilding")
		for i in range(38):
			rig._process(1.0 / 60.0)
		_check(stats[1] == 1 and rig._join_progress(12) > 0.99 and rig._join_progress(2) > 0.0
			and rig._join_progress(2) < 1.0 and rig._join_progress(0) == 0.0,
			"A survivor locks its foot first, then its ribs, while its head is still loose")
		for i in range(64):
			rig._process(1.0 / 60.0)
		_check(stats[2] == 1 and rig._alive and not rig._breaking and rig._fragments.is_empty(),
			"The survivor returns to its normal appearance exactly once")
		rig.shatter(Vector2(heading, 0), false)
		for i in range(150):
			rig._process(1.0 / 60.0)
		_check(stats[1] == 1 and stats[2] == 2 and not rig._alive and rig._fragments.size() == 16,
			"A lethal hit leaves settled pieces, without ever rebuilding")
		rig.queue_free()
	_check(names.size() == 2, "Priest and jester have different bone art rather than sharing a sprite")
	stage.queue_free()
	await process_frame
	if _errors == 0:
		print("OUTPOST_BONE_RIG_OK: %d checks" % _checks)
	quit(int(_errors > 0))
