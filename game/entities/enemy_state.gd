class_name EnemyState
extends RefCounted

enum Behavior { IDLE, ALERT, CHASE, FIGHT, DEAD }

var profile: EnemyProfile
var cell: Vector2i
var level: int
var hp: int
var max_hp: int
var damage: int
var strength: float
var agility: float
var armor: int
var speed: int
var detection: int
var challenge_modifier: int
var traits_rolled := false
var _stamina_cap := 0
var _spell_reserve_override := -1
var _spell_damage_override := -1
var experience: int
var elite: bool
var behavior: Behavior = Behavior.IDLE
# Outpost residents share normal field occupancy and battle stats, but
# only an explicit attack makes their own squad hostile.
var outpost_role := ""
var crowd_variant := 1
var home_bounds := Rect2i()
var outpost_squad := 0
var neutral := false
var field_alarm := 0  # Brief pause in cover after civilian flight; transient.
var outpost_pause := false
var patrol_id := 0
var patrol_leader := false
var patrol_heading := Vector2i.ZERO
var patrol_target := Vector2i(-1, -1)
var patrol_memory := 0
# The quarry's observed heading is distinct from our own route around walls.
var trail_heading := Vector2i.ZERO
var trail_searching := false
# Only a live trail carries a target preference across a sector reload.
var field_focus := 0
var field_step_remainder := 0
var field_battle_stamina := -1
var field_step_origin: Vector2i
var field_step_path: Array[Vector2i] = []
# The heading is the fixed centre of the 90-degree charge cone, not the last step.
var charge_heading := Vector2i.ZERO
var charge_speed_bonus := 0

const CHARGE_GAIN := 48
const CHARGE_MAX := 192
const CHARGE_READY := 120

const FIELD_STEP_UNIT := 100


func _init(archetype: EnemyProfile, position: Vector2i, floor_number: int, is_elite: bool, balance: GameBalance) -> void:
	profile = archetype
	cell = position
	field_step_origin = position
	elite = is_elite
	var depth: int = floor_number - 1
	level = profile.level + depth
	max_hp = profile.health + depth * balance.enemy_health_per_floor
	hp = max_hp
	damage = profile.damage + depth * balance.enemy_damage_per_floor
	experience = profile.experience + depth * balance.enemy_experience_per_floor
	strength = float(damage)
	agility = profile.agility
	armor = profile.armor
	speed = profile.speed
	detection = profile.detection
	challenge_modifier = profile.challenge_modifier


func apply_birth_variation(identity_seed: int, shielded := false) -> void:
	if traits_rolled:
		return
	var rng := NpcTraits.roll(identity_seed)
	# Roll from the effective floor-scaled base, not from already rolled values.
	var hp_base := maxi(max_hp, 30 + 3 * maxi(0, level - 1)) if shielded else max_hp
	max_hp = maxi(1, NpcTraits.whole(hp_base, rng))
	hp = max_hp
	_stamina_cap = maxi(1, NpcTraits.whole(field_stamina_max(), rng))
	level = maxi(1, NpcTraits.whole(level, rng))
	strength = maxf(0.5, NpcTraits.vary(strength, rng))
	damage = maxi(1, roundi(strength))
	agility = NpcTraits.vary(agility, rng)
	armor = NpcTraits.whole(armor, rng)
	speed = maxi(1, NpcTraits.whole(speed, rng))
	detection = maxi(1, NpcTraits.whole(detection, rng))
	challenge_modifier = NpcTraits.whole(challenge_modifier, rng)
	experience = NpcTraits.whole(experience, rng)
	_spell_reserve_override = NpcTraits.whole(profile.spell_reserve, rng)
	_spell_damage_override = NpcTraits.whole(profile.spell_damage, rng)
	traits_rolled = true


func encode_traits() -> Dictionary:
	return {
		"rolled": traits_rolled, "strength": strength, "agility": agility, "armor": armor,
		"speed": speed, "detection": detection, "challenge": challenge_modifier, "stamina_cap": _stamina_cap,
		"spell_reserve": _spell_reserve_override, "spell_damage": _spell_damage_override,
	}


func restore_traits(data: Variant) -> void:
	strength = float(damage)
	if not data is Dictionary:
		return
	traits_rolled = data.get("rolled", false) == true
	strength = NpcTraits.number(data, "strength", strength, 0.1, 10000.0)
	agility = NpcTraits.number(data, "agility", agility, 0.05, 100.0)
	armor = NpcTraits.integer(data, "armor", armor, 0, 2000)
	speed = NpcTraits.integer(data, "speed", speed, 1, 1000)
	detection = NpcTraits.integer(data, "detection", detection, 1, 120)
	challenge_modifier = NpcTraits.integer(data, "challenge", challenge_modifier, 0, 100)
	_stamina_cap = NpcTraits.integer(data, "stamina_cap", 0, 0, 500)
	_spell_reserve_override = NpcTraits.integer(data, "spell_reserve", -1, -1, 500)
	_spell_damage_override = NpcTraits.integer(data, "spell_damage", -1, -1, 500)


func spell_reserve() -> int:
	return profile.spell_reserve if _spell_reserve_override < 0 else _spell_reserve_override


func spell_damage() -> int:
	return profile.spell_damage if _spell_damage_override < 0 else _spell_damage_override


func is_shopkeeper() -> bool:
	return outpost_role.begins_with("merchant_")


func take_field_steps() -> int:
	# Drop all earned integer opportunities after this world turn, even when
	# terrain or a combat interrupt prevents their use. Only the fraction carries.
	field_step_origin = cell
	field_step_path = []
	var credit := field_step_remainder + maxi(0, speed + charge_speed_bonus)
	field_step_remainder = credit % FIELD_STEP_UNIT
	@warning_ignore("integer_division")
	return credit / FIELD_STEP_UNIT


func move_on_field(destination: Vector2i) -> void:
	if destination != cell:
		field_step_path.append(destination)
		cell = destination


func field_stamina_max() -> int:
	if _stamina_cap > 0:
		return _stamina_cap
	if profile.stamina > 0:
		return profile.stamina
	return clampi(14 + int(elite) * 3 + maxi(0, level - 1), 14, 24)


func field_footprint() -> int:
	return 2 if profile.kind == EnemyProfile.Kind.DROWNED else 1


func occupied_cells(anchor := Vector2i(-1, -1)) -> Array[Vector2i]:
	return EnemyFieldGeometry.cells(cell if anchor == Vector2i(-1, -1) else anchor, field_footprint())


func field_center() -> Vector2:
	return Vector2(cell) + Vector2.ONE * (float(field_footprint() - 1) * 0.5)


func charge_ready() -> bool:
	return profile.kind == EnemyProfile.Kind.DROWNED and charge_speed_bonus >= CHARGE_READY


func reset_field_charge() -> void:
	charge_heading = Vector2i.ZERO
	charge_speed_bonus = 0


func start_charge_step(direction: Vector2i) -> bool:
	# Return true if a large turn consumed the previous momentum.
	if direction == Vector2i.ZERO:
		reset_field_charge()
		return false
	var lost_momentum := charge_heading != Vector2i.ZERO and not charge_can_correct(direction)
	if charge_heading == Vector2i.ZERO or lost_momentum:
		reset_field_charge()
		charge_heading = direction
	return lost_momentum


func charge_can_correct(direction: Vector2i) -> bool:
	if charge_heading == Vector2i.ZERO or direction == Vector2i.ZERO:
		return false
	var dot := charge_heading.x * direction.x + charge_heading.y * direction.y
	# Square the cosine inequality to avoid float drift at exactly 45 degrees.
	return dot > 0 and 2 * dot * dot >= charge_heading.length_squared() * direction.length_squared()


func gain_field_charge() -> void:
	charge_speed_bonus = mini(CHARGE_MAX, charge_speed_bonus + CHARGE_GAIN)
