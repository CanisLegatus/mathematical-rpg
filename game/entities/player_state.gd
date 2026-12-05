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


func _init(balance: GameBalance) -> void:
	max_hp = balance.initial_health
	hp = max_hp
	strength = balance.initial_strength
	defense = balance.initial_defense
	agility = balance.initial_agility
	intellect = balance.initial_intellect
	experience_target = maxi(1, balance.initial_experience_target)


func field_stamina_max() -> int:
	return clampi(12 + roundi(maxi(1, strength) / 6.0), 12, 36)


func field_stamina() -> int:
	return maxi(0, field_stamina_max() - stamina_spent)
