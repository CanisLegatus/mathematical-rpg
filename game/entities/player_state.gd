class_name PlayerState
extends RefCounted

var cell: Vector2i
var level: int = 1
var hp: int
var max_hp: int
var strength: int
var defense: int
var agility: int
var intellect: int
var experience: int = 0
var experience_target: int
var stamina_spent := 0
var wound_hp := 0
var inventory := FieldInventory.new()
var knowledge := Knowledge.new()


func _init(balance: GameBalance) -> void:
	max_hp = balance.initial_health
	hp = max_hp
	strength = balance.initial_strength
	defense = balance.initial_defense
	agility = balance.initial_agility
	intellect = balance.initial_intellect
	knowledge.set_energy(Knowledge.MATH, knowledge.capacity(Knowledge.MATH, intellect), intellect)
	experience_target = maxi(1, balance.initial_experience_target)


func effective_defense() -> int:
	return defense + inventory.armor()


func field_stamina_max() -> int:
	return clampi(12 + roundi(maxi(1, strength) / 6.0), 12, 36)


func field_stamina() -> int:
	return maxi(0, field_stamina_max() - stamina_spent)


func recoverable_hp() -> int:
	return maxi(1, max_hp - wound_hp)


func heal(amount: int) -> void:
	hp = mini(recoverable_hp(), hp + maxi(0, amount))


func use_medkit() -> void:
	wound_hp = 0
	hp = max_hp


static func serious_wound(damage: int, maximum: int, current_wounds: int, charged: bool, roll: int) -> int:
	# A d100 roll of zero is the rare ordinary hit. Wounds lock half of dealt
	# damage (rounding up), never more than the remaining maximum above 1 HP.
	if damage <= 0 or (not charged and roll != 0):
		return 0
	return clampi(ceili(float(damage) * 0.5), 0, maxi(0, maximum - current_wounds - 1))
