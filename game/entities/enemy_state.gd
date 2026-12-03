class_name EnemyState
extends RefCounted

enum Behavior { IDLE, ALERT, CHASE, FIGHT, DEAD }

var profile: EnemyProfile
var cell: Vector2i
var level: int
var hp: int
var max_hp: int
var damage: int
var experience: int
var elite: bool
var behavior: Behavior = Behavior.IDLE


func _init(archetype: EnemyProfile, position: Vector2i, floor_number: int, is_elite: bool, balance: GameBalance) -> void:
	profile = archetype
	cell = position
	elite = is_elite
	var depth: int = floor_number - 1
	level = profile.level + depth
	max_hp = profile.health + depth * balance.enemy_health_per_floor
	hp = max_hp
	damage = profile.damage + depth * balance.enemy_damage_per_floor
	experience = profile.experience + depth * balance.enemy_experience_per_floor
