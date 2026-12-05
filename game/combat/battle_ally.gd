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
var stamina_max := 15
var stamina := 15
var use_fatigue := true
var calc_max := 8
var calc := 8
var spell_damage := 13
var can_reflect_spells := true
var can_dispel_spells := true
var heal_charges := 1
var guarding := false
var charged := false
var turns_taken := 0


func _init(display_title: String = "Профессор Жульбэн", location: Vector2i = Vector2i.ZERO,
		health: int = 38, maximum_health: int = 38, initiative_speed: int = 100) -> void:
	title = display_title
	cell = location
	max_hp = maxi(1, maximum_health)
	hp = clampi(health, 0, max_hp)
	speed = initiative_speed
