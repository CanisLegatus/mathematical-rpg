extends SceneTree

const BALANCE := preload("res://data/balance.tres")
const SKELETON := preload("res://data/skeleton.tres")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(message)


func actor(role: String, tile: Vector2i) -> EnemyState:
	return OutpostPopulation._make(BALANCE, tile, role, 81, 3)


func verify_thresholds(duel: ShieldSkeletonDuel) -> void:
	check(not Knowledge.powerful(34, 100) and Knowledge.powerful(35, 100)
		and not Knowledge.powerful(0, 100), "Heavy-hit threshold is inclusive at 35 percent")
	for slot in [BattleInitiative.PLAYER, BattleInitiative.friendly_slot(0), 0, 1]:
		var max_hp := duel.player_hp_max if slot == BattleInitiative.PLAYER \
			else duel.opponents[slot].max_hp if slot >= 0 else duel.friendly_actors[0].max_hp
		var amount := ceili(float(max_hp) * 0.35)
		var hp := duel._slot_hp(slot)
		var damage := duel._damage_slot(slot, amount - 1)
		duel._event("player", "strike", {"target_slot": slot, "damage": damage})
		check(not duel.last_exchange[-1].powerful, "Sub-threshold damage remains a light hit: %d" % slot)
		duel.wards[slot] = ShieldSkeletonDuel.Ward.ABSOLUTE
		damage = duel._damage_slot(slot, amount, true)
		duel._event("player", "spell", {"target_slot": slot, "damage": damage})
		check(damage == 0 and not duel.last_exchange[-1].powerful and duel.last_exchange[-1].outcome == "block",
			"Absorption does not launch a target: %d" % slot)
		damage = duel._damage_slot(slot, amount, true)
		duel._event("player", "spell", {"target_slot": slot, "damage": damage})
		check(damage == amount and duel.last_exchange[-1].powerful and duel._slot_hp(slot) == hp - amount * 2 + 1,
			"Exactly the same heavy rule applies across both sides and damage types: %d" % slot)
		if slot == 1:
			check(duel.last_exchange[-1].shatter, "A heavy hit still requests the skeleton's bone shatter")
		elif slot == 0:
			check(not duel.last_exchange[-1].get("shatter", false), "A human hit never requests a bone shatter")


func make_duel() -> ShieldSkeletonDuel:
	var traveler := PlayerState.new(BALANCE)
	var townsperson := actor("resident_courier", Vector2i(12, 8))
	var guard := actor("guard", Vector2i(7, 8))
	var allies: Array[BattleAlly] = [OutpostCombat.as_ally(guard)]
	var enemies: Array[EnemyState] = [EnemyState.new(SKELETON, Vector2i(12, 9), 1, false, BALANCE)]
	return ShieldSkeletonDuel.new(traveler, townsperson, 7, 1, 2, 1, enemies, allies)


func run() -> void:
	var model := make_duel()
	verify_thresholds(model)
	var guard := HumanImpact.plan("guard", Vector2(220, 240), 100.0, Vector2(400, 300), Vector2.RIGHT, 40.0)
	var courier := HumanImpact.plan("courier", Vector2(220, 240), 100.0, Vector2(400, 300), Vector2.RIGHT, 40.0)
	var captain := HumanImpact.plan("captain", Vector2(220, 240), 100.0, Vector2(400, 300), Vector2.RIGHT, 40.0)
	var wall := HumanImpact.plan("baker", Vector2(44, 240), 100.0, Vector2(400, 300), Vector2.LEFT, 40.0)
	check(absf(guard.carry) > absf(captain.carry) and absf(courier.carry) > absf(guard.carry)
		and float(courier.lift) > float(guard.lift), "Armor is heavy; the courier flies higher and farther")
	check(wall.wall and is_equal_approx(wall.carry + wall.slide, -4.0)
		and HumanImpact.flight(wall, 0.5).y < 0 and HumanImpact.flight(wall, 1.0).y == 0.0,
		"The arc lands at floor height and is clipped by the actual edge, not the sprite center")
	root.size = Vector2i(444, 888)
	var arena := ProfessorArena.new()
	root.add_child(arena)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	arena.present(make_duel(), ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	await process_frame
	arena._deadline_ms = -1
	var rig: OutpostFoeAnimator = arena._rigs[0]
	var home := rig.position
	arena._foe_reaction(0, Vector2.RIGHT, {"damage":2, "target_alive":true, "powerful":false})
	check(not arena._human_impacts.has(rig), "A light impact uses the original flinch, no launch")
	await create_timer(0.52).timeout
	arena._foe_reaction(0, Vector2.RIGHT, {"damage":12, "target_alive":true, "powerful":true})
	await create_timer(0.14).timeout
	check(rig.position.x > home.x and rig.position.y < home.y and rig.impact_cel in [15, 16]
		and is_zero_approx(rig.rotation) and not rig._breaking,
		"The living courier flies in the live arena without body rotation, stretch, or fragments")
	await arena._wait_for_heavy_foe()
	check(rig.position.is_equal_approx(home) and rig.impact_cel == -1 and rig._state == &"idle",
		"Survivor lands and recovers before the event queue resumes")
	arena._foe_reaction(0, Vector2.RIGHT, {"damage":8, "target_alive":false, "powerful":true})
	await arena._wait_for_heavy_foe()
	check(rig.position.x > home.x and is_equal_approx(rig.position.y, home.y) and rig.impact_cel == 26,
		"Defeated human stays on the floor at the landing point")

	var friendly := arena._friendly_rigs[0]
	arena._friendly_hit(0, {"damage":20, "target_alive":true, "powerful":true, "friendly_hp":[18]})
	await create_timer(0.12).timeout
	check(arena._human_impacts.has(friendly) and friendly.position.y < arena._friendly_homes[0].y
		and friendly.impact_cel in [15, 16], "Friendly guard launches through the very same visual path")
	await arena._wait_for_heavy_foe()
	arena._human_impact(arena._hero, arena._hero_home, arena._shadow_home - arena._hero_home, Vector2.LEFT, false)
	await create_timer(0.13).timeout
	check(arena._hero._impact_pose == 0 and arena._hero.texture.atlas.resource_path.ends_with("/hero/impact.webp"),
		"The Traveler uses a dedicated redrawn frame when launched")
	await arena._wait_for_heavy_foe()
	check(arena._hero._impact_pose == 2, "The Traveler holds a grounded defeat pose on the third authored cel")
	arena.present(ProfessorDuel.new(PlayerState.new(BALANCE), 42))
	await process_frame
	arena._deadline_ms = -1
	check(arena._hero._impact_pose == -1, "A new scene clears the previous defeated pose")
	arena._human_impact(arena._professor, arena._professor_home, arena._professor.pose_origin(), Vector2.RIGHT, false)
	await arena._wait_for_heavy_foe()
	check(arena._professor.impact_cel == 26 and arena._professor._impact_sheet.resource_path.ends_with("/professor/impact.webp"),
		"The Professor has his own grounded pose, retaining face, clothes and book")
	arena.present(make_duel(), ProfessorArena.SkeletonBackdrop.HALL)
	await process_frame
	arena._deadline_ms = -1
	arena._foe_reaction(1, Vector2.RIGHT, {"damage":8, "target_alive":true, "powerful":true})
	check(arena._rigs[1]._breaking and not arena._human_impacts.has(arena._rigs[1]),
		"The skeleton response remains shatter, never a human fall")
	arena.queue_free()
	await process_frame
	print("HEAVY_IMPACT: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))
