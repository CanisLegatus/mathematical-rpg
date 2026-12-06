class_name Knowledge
extends RefCounted
## Rules and serializable player state. Spell costs are keyed by school ID.
const MATH := "math"
const SCHOOLS := {
	"math": ["Математика", "Исчисление", "#4b99e8"], "physics": ["Физика", "Физика", "#a871df"],
	"chemistry": ["Химия", "Химия", "#ef9857"], "biology": ["Биология", "Биология", "#78ba63"],
	"linguistics": ["Лингвистика", "Лингвистика", "#c4cad2"], "computing": ["Информатика", "Информатика", "#48bab2"],
	"history": ["История", "История", "#edc66d"], "geography": ["География", "География", "#bb7b35"],
}
const FORCE := [
	{"tier": 1, "bounds": Vector2(5, 15), "cost": {"math": 2}, "requires": {"math": 2}},
	{"tier": 2, "bounds": Vector2(9, 23), "cost": {"math": 4}, "requires": {"math": 6}},
	{"tier": 3, "bounds": Vector2(14, 33), "cost": {"math": 6}, "requires": {"math": 10}},
]
const SPELLS := {
	"force": {"name": "Силовой удар", "category": "attack", "target": "enemy",
		"description": "Снаряд по одной цели. Его можно отразить или поглотить.",
		"tiers": FORCE},
	"heal": {"name": "Зелёный виток", "category": "defense", "target": "any",
		"description": "Лечит одну живую цель: себя, союзника или врага. Не снимает тяжёлые ранения и не воскрешает.",
		"tiers": [
			{"tier": 1, "bounds": Vector2(6, 12), "cost": {"math": 3}, "requires": {"math": 1}},
			{"tier": 2, "bounds": Vector2(10, 19), "cost": {"math": 5}, "requires": {"math": 4}},
			{"tier": 3, "bounds": Vector2(15, 27), "cost": {"math": 7}, "requires": {"math": 8}},
		]},
	"starfall": {"name": "Звездопад", "category": "attack", "target": "enemies",
		"description": "Кометы бьют по всем живым противникам. Не задевает союзников; наземный удар нельзя отразить.",
		"tiers": [
			{"tier": 1, "bounds": Vector2(5, 10), "cost": {"math": 5}, "requires": {"math": 3}},
			{"tier": 2, "bounds": Vector2(8, 15), "cost": {"math": 7}, "requires": {"math": 6}},
			{"tier": 3, "bounds": Vector2(12, 21), "cost": {"math": 10}, "requires": {"math": 10}},
		]},
}
const ROMAN := ["I", "II", "III"]
const MAX_RANK := 50
const MEDITATION_LENGTH := 3
const STUDY_LENGTH := 15
const MANA_BASE := 16
const LEGACY_MANA_BASE := 8
const CONCENTRATION_MAX := 2
const CONCENTRATION_TURNS := 12

var points: Dictionary = {}
var mana: Dictionary = {}
var skills: Dictionary = {}
var library_bonuses: Dictionary = {}
var difficulty := 2
var practice_serial := 0
var concentration := CONCENTRATION_MAX
var concentration_turns := 0
var mana_locks: Dictionary = {}
var quick_spell_id := "force"
var quick_spell_tier := 1

static func spell(id: String, tier: int) -> Dictionary:
	if not SPELLS.has(id) or tier < 1:
		return {}
	var family: Dictionary = SPELLS[id]
	var tiers: Array = family["tiers"]
	if tier > tiers.size():
		return {}
	var info: Dictionary = tiers[tier - 1].duplicate(true)
	info["id"] = id
	for key in ["name", "category", "target", "description"]:
		info[key] = family[key]
	return info

static func spell_specs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in SPELLS.keys():
		var tiers: Array = SPELLS[id]["tiers"]
		for i in range(tiers.size()):
			result.append(spell(id, i + 1))
	return result

static func spell_title(spec: Dictionary) -> String:
	return "%s %s" % [spec.get("name", ""), ROMAN[clampi(int(spec.get("tier", 1)) - 1, 0, ROMAN.size() - 1)]]

func set_quick_spell(id: String, tier: int) -> bool:
	if spell(id, tier).is_empty():
		return false
	quick_spell_id = id
	quick_spell_tier = tier
	return true


func rank(school: String) -> int:
	return clampi(1 + floori(sqrt(float(points.get(school, 0)) / 12.0)), 1, MAX_RANK)

static func points_for_rank(level: int) -> int:
	var steps := clampi(level, 1, MAX_RANK) - 1
	return 12 * steps * steps

func total_capacity(school: String, intellect: int) -> int:
	return MANA_BASE + 2 * maxi(intellect, 1) + 2 * (rank(school) - 1) + int(library_bonuses.get(school, 0))

func locked(school: String, intellect: int) -> int:
	@warning_ignore("integer_division")
	return clampi(int(mana_locks.get(school, 0)), 0, total_capacity(school, intellect) / 2)

func capacity(school: String, intellect: int) -> int:
	return total_capacity(school, intellect) - locked(school, intellect)

func lock_mana(school: String, intellect: int) -> int:
	if not SCHOOLS.has(school):
		return 0
	var old_lock := locked(school, intellect)
	var old_energy := energy(school, intellect)
	mana_locks[school] = old_lock + 1
	var amount := locked(school, intellect)
	mana_locks[school] = amount
	set_energy(school, old_energy, intellect)
	return amount - old_lock

func unlock_study(school: String, correct: int, intellect: int) -> int:
	if not SCHOOLS.has(school):
		return 0
	var before := locked(school, intellect)
	@warning_ignore("integer_division")
	var removed := mini(before, clampi(correct, 0, STUDY_LENGTH) / 3)
	var old_energy := energy(school, intellect)
	mana_locks[school] = before - removed
	set_energy(school, old_energy, intellect)
	return removed

func spend_concentration() -> bool:
	if concentration <= 0:
		return false
	concentration -= 1
	return true

func advance_concentration() -> void:
	if concentration >= CONCENTRATION_MAX:
		return
	concentration_turns += 1
	if concentration_turns >= CONCENTRATION_TURNS:
		concentration += 1
		concentration_turns = 0

func concentration_wait() -> int:
	return 0 if concentration >= CONCENTRATION_MAX else CONCENTRATION_TURNS - concentration_turns

static func meditation_seconds(education: int) -> int:
	return 20 - 2 * clampi(education - 1, 0, 4)

func energy(school: String, intellect: int) -> int:
	return clampi(int(mana.get(school, capacity(school, intellect) if school == MATH else 0)), 0, capacity(school, intellect))

func set_energy(school: String, amount: int, intellect: int) -> void:
	if SCHOOLS.has(school):
		mana[school] = clampi(amount, 0, capacity(school, intellect))

func restore(school: String, amount: int, intellect: int) -> int:
	var before := energy(school, intellect)
	set_energy(school, before + maxi(0, amount), intellect)
	return energy(school, intellect) - before

func recover(school: String, correct: int, intellect: int) -> int:
	var missing := capacity(school, intellect) - energy(school, intellect)
	return restore(school, floori(float(missing * clampi(correct, 0, MEDITATION_LENGTH)) / MEDITATION_LENGTH), intellect)

func afford(costs: Dictionary, intellect: int) -> bool:
	for school: String in costs:
		if not SCHOOLS.has(school) or int(costs[school]) <= 0 or int(costs[school]) > energy(school, intellect):
			return false
	return not costs.is_empty()

func spend(costs: Dictionary, intellect: int) -> bool:
	if not afford(costs, intellect):
		return false
	for school: String in costs:
		set_energy(school, energy(school, intellect) - int(costs[school]), intellect)
	return true

func learn(school: String, amount: int, intellect: int) -> void:
	if SCHOOLS.has(school) and amount > 0:
		# Increasing capacity does not automatically refill it.
		var old := energy(school, intellect)
		points[school] = mini(30000, int(points.get(school, 0)) + amount)
		set_energy(school, old, intellect)

func award_cast(cost: Dictionary, intellect: int) -> void:
	for school: String in cost:
		learn(school, int(cost[school]), intellect)

func combined_scale(cost: Dictionary) -> float:
	var units := 0
	var weighted := 0.0
	for school: String in cost:
		var amount := maxi(0, int(cost[school]))
		units += amount
		weighted += scale(rank(school)) * amount
	return weighted / float(units) if units > 0 else scale(rank(MATH))

func train_skill(skill: String) -> void:
	skills[skill] = mini(9999, int(skills.get(skill, 0)) + 1)

func skill_bonus(skill: String) -> float:
	return minf(6.0, floorf(sqrt(float(skills.get(skill, 0)) / 5.0)))

func encode() -> Dictionary:
	return {"points": points.duplicate(), "mana": mana.duplicate(), "skills": skills.duplicate(),
		"library": library_bonuses.duplicate(), "difficulty": difficulty, "practice_serial": practice_serial,
		"mana_locks": mana_locks.duplicate(), "concentration": concentration, "concentration_turns": concentration_turns,
		"quick_spell": quick_spell_id, "quick_tier": quick_spell_tier}

func decode(value: Variant, intellect: int) -> void:
	if not (value is Dictionary):
		return
	points.clear(); mana.clear(); skills.clear(); library_bonuses.clear(); mana_locks.clear()
	_decode_counts(value.get("points", {}), points, 30000, SCHOOLS.keys())
	_decode_counts(value.get("skills", {}), skills, 9999, ["strike", "block", "dodge", "cast", "reflect", "absorb"])
	_decode_counts(value.get("library", {}), library_bonuses, 10, SCHOOLS.keys())
	_decode_counts(value.get("mana", {}), mana, 256, SCHOOLS.keys())
	_decode_counts(value.get("mana_locks", {}), mana_locks, 256, SCHOOLS.keys())
	for school: String in mana_locks.keys():
		mana_locks[school] = locked(school, intellect)
	var saved_concentration: Variant = value.get("concentration", CONCENTRATION_MAX)
	var saved_turns: Variant = value.get("concentration_turns", 0)
	concentration = clampi(saved_concentration if saved_concentration is int else CONCENTRATION_MAX, 0, CONCENTRATION_MAX)
	concentration_turns = clampi(saved_turns if saved_turns is int else 0, 0, CONCENTRATION_TURNS - 1) if concentration < CONCENTRATION_MAX else 0
	var saved_spell: Variant = value.get("quick_spell", "force")
	var saved_tier: Variant = value.get("quick_tier", 1)
	if saved_spell is String and saved_tier is int and not set_quick_spell(saved_spell, saved_tier):
		set_quick_spell("force", 1)
	var legacy: bool = not value.has("mana_locks")
	for school: String in mana.keys():
		# A 0.10.7 expedition gets the expanded Math reserve without erasing its existing deficit.
		var extra := MANA_BASE - LEGACY_MANA_BASE if legacy and school == MATH else 0
		set_energy(school, int(mana[school]) + extra, intellect)
	if value.get("difficulty") is int: difficulty = clampi(value["difficulty"], 1, 5)
	if value.get("practice_serial") is int: practice_serial = clampi(value["practice_serial"], 0, 0x7ffffff0)

static func _decode_counts(value: Variant, dest: Dictionary, max_value: int, allowed: Array) -> void:
	if value is Dictionary:
		for key: String in allowed:
			if value.get(key) is int:
				dest[key] = clampi(value[key], 0, max_value)

static func powerful(damage: int, target_maximum: int) -> bool:
	return damage > 0 and damage * 100 >= maxi(1, target_maximum) * 35

static func timer_weight(remaining_fraction: float) -> float:
	var left := clampf(remaining_fraction, 0.0, 1.0)
	if left >= 0.7: return 1.0
	if left >= 0.3: return lerpf(0.3, 1.0, (left - 0.3) / 0.4)
	return left

static func spell_damage(bounds: Vector2, strength: float, remaining_fraction: float, variance: float) -> int:
	var amount := lerpf(bounds.x, bounds.y, timer_weight(remaining_fraction)) * strength
	return maxi(1, roundi(amount * lerpf(0.95, 1.05, clampf(variance, 0.0, 1.0))))

static func reaction_ms(source_rank: int, defender_rank: int, hops: int) -> int:
	return clampi(8000 - (source_rank - defender_rank) * 470 - hops * 460, 2300, 11000)

static func test_rank(required: int, actual: int, education: int, extra := 0) -> int:
	return clampi(education + maxi(0, required - actual) * 2 + extra, 1, 14)

static func scale(school_rank: int) -> float:
	return 1.0 + 0.08 * maxi(0, school_rank - 1)
