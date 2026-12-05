class_name NpcTraits
extends RefCounted
## Independent rolls use a separate stream from terrain, patrol placement and combat.

const SPREAD := 0.15


static func roll(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"npc_traits_v1"])
	return rng


static func vary(base: float, rng: RandomNumberGenerator) -> float:
	return base * rng.randf_range(1.0 - SPREAD, 1.0 + SPREAD)


static func whole(base: int, rng: RandomNumberGenerator) -> int:
	return roundi(vary(float(base), rng))


static func number(data: Dictionary, key: String, fallback: float, minimum: float, maximum: float) -> float:
	var value: Variant = data.get(key)
	if value is int or (value is float and is_finite(value)):
		return clampf(float(value), minimum, maximum)
	return fallback


static func integer(data: Dictionary, key: String, fallback: int, minimum: int, maximum: int) -> int:
	var value: Variant = data.get(key)
	return clampi(value, minimum, maximum) if value is int else fallback
