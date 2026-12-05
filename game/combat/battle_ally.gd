class_name BattleAlly
extends RefCounted
## Encounter-local snapshot of a friendly NPC. Its caller owns world persistence.

var title: String
var cell: Vector2i
var hp: int
var max_hp: int
var speed: int
var damage := 9
var armor := 2


func _init(display_title: String = "Профессор Жульбэн", location: Vector2i = Vector2i.ZERO,
		health: int = 38, maximum_health: int = 38, initiative_speed: int = 100) -> void:
	title = display_title
	cell = location
	max_hp = maxi(1, maximum_health)
	hp = clampi(health, 0, max_hp)
	speed = initiative_speed
