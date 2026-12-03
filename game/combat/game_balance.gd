class_name GameBalance
extends Resource

@export_group("Персонаж")
@export var initial_health: int = 52
@export var initial_strength: int = 9
@export var initial_defense: int = 2
@export var initial_agility: int = 1
@export var initial_intellect: int = 1
@export var health_growth: int = 10
@export var strength_growth: int = 2
@export var defense_growth: int = 1
@export var agility_growth: int = 1
@export var intellect_growth: int = 1
@export var initial_experience_target: int = 24
@export var experience_target_growth: int = 10

@export_group("Этаж")
@export var elite_interval: int = 4
@export var enemy_health_per_floor: int = 2
@export var enemy_damage_per_floor: int = 1
@export var enemy_experience_per_floor: int = 2
@export var recovery_per_floor: int = 14

@export_group("Испытание")
@export var base_difficulty: int = 1
@export var difficulty_limit: int = 8
@export var levels_per_difficulty: int = 2
@export var intellect_per_difficulty: int = 3
@export var max_intellect_reduction: int = 3
@export var power_difficulty: int = 2
@export var base_seconds: float = 10.0
@export var seconds_per_difficulty: float = 1.35
@export var seconds_per_agility: float = 0.55
@export var max_agility_seconds: float = 5.0
@export_range(0.0, 1.0) var fast_fraction: float = 0.35
@export var fast_bonus: int = 2
@export var power_multiplier: float = 1.7
@export_range(0.0, 1.0) var guard_multiplier: float = 0.4
@export var minimum_damage: int = 1
