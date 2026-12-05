extends SceneTree

const RULES = preload("res://data/balance.tres")
const SETTINGS = preload("res://data/dungeon.tres")
const MATH = preload("res://data/arithmetic.tres")
const REGULAR = preload("res://data/skeleton.tres")
const ELITE = preload("res://data/elite.tres")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var caps := {}
	var aim := {}
	var movement := {}
	var opponent := {}
	var weakest := 2.0
	var strongest := 0.0
	var in_range := true
	for i in range(384):
		var foe := EnemyState.new(REGULAR, Vector2i(1, 1), 1, false, RULES)
		foe.apply_birth_variation(i, true)
		caps[foe.max_hp] = true
		aim[foe.agility] = true
		movement[foe.speed] = true
		opponent[foe.field_stamina_max()] = true
		weakest = minf(weakest, foe.strength / REGULAR.damage)
		strongest = maxf(strongest, foe.strength / REGULAR.damage)
		in_range = in_range and foe.max_hp >= roundi(30 * 0.85) and foe.max_hp <= roundi(30 * 1.15) \
			and foe.speed >= roundi(REGULAR.speed * 0.85) and foe.speed <= roundi(REGULAR.speed * 1.15) \
			and foe.hp == foe.max_hp and foe.spell_reserve() == 0 and foe.spell_damage() == 0
	_check(in_range and weakest >= 0.84999 and strongest <= 1.15001, "Rolls respect the archetype bounds and no ability is added")
	_check(caps.size() > 5 and aim.size() > 300 and movement.size() > 15 and opponent.size() > 3
		and weakest < 0.90 and strongest > 1.10, "Pool includes low/high rolls across the requested stats")
	_check(REGULAR.health == 9 and REGULAR.speed == 75 and REGULAR.damage == 5, "Creating individuals never mutates the shared profile")

	var copy_a := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true)
	var copy_b := WorldState.new(42, RULES, SETTINGS, REGULAR, ELITE, true, true)
	_check(not copy_a.map.mentor_traits.is_empty() and copy_a.map.mentor_traits == copy_b.map.mentor_traits,
		"The same expedition reproduces the authored ally's individual traits")
	var stable := copy_a.enemies.size() == copy_b.enemies.size() and not copy_a.enemies.is_empty()
	for i in range(copy_a.enemies.size()):
		var actual := copy_a.enemies[i]
		var again := copy_b.enemies[i]
		stable = stable and actual.traits_rolled and actual.encode_traits() == again.encode_traits() and actual.max_hp == again.max_hp
	_check(stable, "Initial production actors have stable rolled traits")

	var world_other := WorldState.new(43, RULES, SETTINGS, REGULAR, ELITE, true, true)
	_check(copy_a.map.mentor_traits != world_other.map.mentor_traits, "A new expedition rolls a different ally")
	var count := copy_b.enemies.size()
	var patrol_batch := SkeletonPatrols.new(copy_b)
	var batch := patrol_batch._spawn_batch(5, 23)
	var new_rolls := batch > 0
	for i in range(count, copy_b.enemies.size()):
		new_rolls = new_rolls and copy_b.enemies[i].traits_rolled
	_check(new_rolls, "New patrol arrivals use the same birth roll as initial enemies")

	var map := copy_a.map
	var mentor := FieldEncounter.mentor_snapshot(map)
	map.mentor_battle_hp = mentor.max_hp - 3
	map.mentor_battle_stamina = mentor.stamina_max - 2
	var sparring := FieldEncounter.mentor_snapshot(map, true)
	var sparring_view := ProfessorDuel.new(copy_a.player, 42, 1, 2, 1, sparring)
	_check(sparring_view.professor_hp_max == mentor.max_hp and sparring_view.professor_stamina_max == mentor.stamina_max
		and map.mentor_battle_hp != sparring_view.professor_hp, "Sparring uses the individual but does not heal their field injuries")

	var regular := copy_a.enemies[0]
	regular.hp -= 2
	regular.field_battle_stamina = regular.field_stamina_max() - 3
	regular.take_field_steps()
	var saved := ExpeditionSave.encode_local(map, copy_a.enemies)
	var restored := ExpeditionSave.decode_local(saved, REGULAR, ELITE, RULES)
	_check(not restored.is_empty(), "Modern save decodes")
	if not restored.is_empty():
		var restored_actor: EnemyState = restored["enemies"][0]
		_check(restored_actor.encode_traits() == regular.encode_traits() and restored_actor.hp == regular.hp
			and restored_actor.max_hp == regular.max_hp and restored_actor.field_battle_stamina == regular.field_battle_stamina
			and restored_actor.field_step_remainder == regular.field_step_remainder, "Save preserves stats, wounds, fatigue, and fractional steps")
		var restored_mentor := FieldEncounter.mentor_snapshot(restored["map"])
		_check(restored_mentor.encode_traits() == mentor.encode_traits() and restored_mentor.hp == mentor.max_hp - 3
			and restored_mentor.stamina == mentor.stamina_max - 2, "Ally retains the same traits and reserves after load")

	var old := saved.duplicate(true)
	old.erase("mentor_traits")
	for record: Dictionary in old["enemies"]:
		record.erase("traits")
	var legacy := ExpeditionSave.decode_local(old, REGULAR, ELITE, RULES)
	_check(not legacy.is_empty() and legacy["enemies"][0].hp == regular.hp
		and legacy["enemies"][0].speed == regular.profile.speed, "Legacy saves keep existing HP and use archetype defaults")
	var turns := TurnSystem.new(copy_a, MATH, true, true)
	var recovery := regular.field_battle_stamina
	turns._recover_npc_stamina()
	turns._recover_npc_stamina()
	_check(regular.field_battle_stamina == recovery + 1 and map.mentor_battle_stamina == mentor.stamina_max - 1,
		"An unoccupied turn restores NPC stamina once, even if the enemy phase resumes")
	var fight := NpcBattle.new([FieldEncounter.mentor_snapshot(map)], [regular])
	map.npc_battle = fight
	turns.turn_count += 1
	turns._recover_npc_stamina()
	_check(regular.field_battle_stamina == recovery + 1 and map.mentor_battle_stamina == mentor.stamina_max - 1,
		"Active clash participants cannot regain stamina through field recovery")
	print("NPC_TRAITS_OK: ", checks, ", failures: ", failures)
	quit(1 if failures else 0)
