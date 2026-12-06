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
const MAX_RANK := 50
const MEDITATION_LENGTH := 3
const STUDY_LENGTH := 15

var points: Dictionary = {}
var mana: Dictionary = {}
var skills: Dictionary = {}
var library_bonuses: Dictionary = {}
var difficulty := 2
var practice_serial := 0

func rank(school: String) -> int:
	return clampi(1 + floori(sqrt(float(points.get(school, 0)) / 12.0)), 1, MAX_RANK)

static func points_for_rank(level: int) -> int:
	var steps := clampi(level, 1, MAX_RANK) - 1
	return 12 * steps * steps

func capacity(school: String, intellect: int) -> int:
	return 8 + 2 * maxi(intellect, 1) + 2 * (rank(school) - 1) + int(library_bonuses.get(school, 0))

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
		"library": library_bonuses.duplicate(), "difficulty": difficulty, "practice_serial": practice_serial}

func decode(value: Variant, intellect: int) -> void:
	if not (value is Dictionary):
		return
	points.clear(); mana.clear(); skills.clear(); library_bonuses.clear()
	_decode_counts(value.get("points", {}), points, 30000, SCHOOLS.keys())
	_decode_counts(value.get("skills", {}), skills, 9999, ["strike", "block", "dodge", "cast", "reflect", "absorb"])
	_decode_counts(value.get("library", {}), library_bonuses, 10, SCHOOLS.keys())
	_decode_counts(value.get("mana", {}), mana, 256, SCHOOLS.keys())
	for school: String in mana.keys():
		set_energy(school, int(mana[school]), intellect)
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
