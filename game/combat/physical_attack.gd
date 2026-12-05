class_name PhysicalAttack
extends RefCounted
## Pure two-roll rules, shared by players and NPCs. Random inputs come from
## combat, not from the generator that establishes permanent individual stats.

enum Move { STRIKE, BOOK, SWORD, SHIELD, HEAVY, RAM, COUNTER }

const STANCE_EVASION := 0.20


static func freshness(stamina: int, maximum: int) -> float:
	return clampf(float(stamina) / float(maxi(1, maximum)), 0.0, 1.0)


static func hit_chance(aim: float, evasion: float, attacker_energy: float,
		defender_energy: float, guarding := false) -> float:
	# Bounded relative skill: every ordinary attack still has a chance to hit and miss.
	var relative := (aim - evasion) / maxf(2.0, aim + evasion)
	var odds := 0.80 + 0.12 * attacker_energy - 0.09 * defender_energy + 0.30 * relative
	return clampf(odds - (STANCE_EVASION if guarding else 0.0), 0.10, 0.98)


static func bounds(strength: float, level: int, move: Move) -> Vector2i:
	var power := maxf(1.0, strength) + 0.50 * float(maxi(0, level - 1))
	var scale := Vector2(0.48, 1.57)
	match move:
		Move.BOOK:
			scale = Vector2(0.56, 1.46)
		Move.SWORD:
			power += 3.0
		Move.SHIELD:
			power += 3.0
			scale = Vector2(0.62, 1.42)
		Move.HEAVY:
			scale = Vector2(1.22, 2.45)
		Move.RAM:
			power = maxf(17.0, strength * 3.0) + 9.0 + float(maxi(0, level - 1))
			scale = Vector2(0.72, 1.14)
		Move.COUNTER:
			scale = Vector2(0.63, 2.04)
	var low := maxi(1, roundi(power * scale.x))
	return Vector2i(low, maxi(low + 1, roundi(power * scale.y)))


static func damage_roll(window: Vector2i, energy: float, uniform: float) -> int:
	# A fresh fighter trends high and a tired one trends low, but both still
	# have support over the full window. Do not apply a second fatigue penalty.
	var exponent := lerpf(1.85, 0.53, clampf(energy, 0.0, 1.0))
	var weight := pow(clampf(uniform, 0.0, 1.0), exponent)
	return roundi(lerpf(float(window.x), float(window.y), weight))


static func mitigate(raw: int, armor: int, blocked := false, charged := false) -> int:
	if raw <= 0 or (blocked and not charged):
		return 0
	var unblocked := roundi(float(raw) * 0.42) if blocked else raw
	return maxi(1, unblocked - maxi(0, armor))
