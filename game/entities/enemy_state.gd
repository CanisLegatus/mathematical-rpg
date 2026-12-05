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
var patrol_id := 0
var patrol_leader := false
var patrol_heading := Vector2i.ZERO
var patrol_target := Vector2i(-1, -1)
var patrol_memory := 0
var field_step_remainder := 0
var field_battle_stamina := -1
var field_step_origin: Vector2i
var field_step_path: Array[Vector2i] = []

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


func take_field_steps() -> int:
	# Drop all earned integer opportunities after this world turn, even when
	# terrain or a combat interrupt prevents their use. Only the fraction carries.
	field_step_origin = cell
	field_step_path = []
	var credit := field_step_remainder + maxi(0, profile.speed)
	field_step_remainder = credit % FIELD_STEP_UNIT
	@warning_ignore("integer_division")
	return credit / FIELD_STEP_UNIT


func move_on_field(destination: Vector2i) -> void:
	if destination != cell:
		field_step_path.append(destination)
		cell = destination


func field_stamina_max() -> int:
	return clampi(14 + int(elite) * 3 + maxi(0, level - 1), 14, 24)
