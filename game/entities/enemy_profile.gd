class_name EnemyProfile
extends Resource

@export var title: String = "Скелет"
@export_range(1, 100) var level: int = 1
@export_range(1, 10000) var health: int = 12
@export_range(1, 1000) var damage: int = 5
## Shared speed for initiative and field steps. 100 is one tile per field turn.
@export_range(35, 240) var speed: int = 100
@export_range(1, 50) var detection: int = 6
@export_range(0, 20) var challenge_modifier: int = 0
@export_range(0, 1000) var experience: int = 8
