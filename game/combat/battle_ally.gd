class_name BattleAlly
extends RefCounted
## Encounter-local snapshot of a friendly NPC. Its caller owns world persistence.

const DEFAULT_STAMINA := 15

var title: String
var role_id := ""
var art_id := ""
var cell: Vector2i
var hp: int
var max_hp: int
var speed: int
var strength := 9.0
var damage: int:
	get: return maxi(1, roundi(strength))
	set(value): strength = float(value)
var agility := 1.0
var level := 1
var armor := 2
var stamina_max := DEFAULT_STAMINA
var stamina := DEFAULT_STAMINA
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


## Use for a newly spawned ally, never for a new view of an existing one.
func apply_birth_variation(identity_seed: int) -> void:
	var rng := NpcTraits.roll(identity_seed)
	max_hp = maxi(1, NpcTraits.whole(max_hp, rng))
	hp = max_hp
	stamina_max = maxi(1, NpcTraits.whole(stamina_max, rng))
	stamina = stamina_max
	strength = NpcTraits.vary(strength, rng)
	agility = NpcTraits.vary(agility, rng)
	speed = maxi(1, NpcTraits.whole(speed, rng))
	armor = NpcTraits.whole(armor, rng)
	level = maxi(1, NpcTraits.whole(level, rng))
	calc_max = NpcTraits.whole(calc_max, rng)
	calc = calc_max
	spell_damage = NpcTraits.whole(spell_damage, rng)


func encode_traits() -> Dictionary:
	return {
		"max_hp": max_hp, "speed": speed, "strength": strength, "agility": agility,
		"damage": damage, "armor": armor, "stamina_max": stamina_max, "level": level,
		"calc_max": calc_max, "spell_damage": spell_damage,
		"reflect": can_reflect_spells, "dispel": can_dispel_spells,
	}


func restore_traits(data: Dictionary) -> void:
	max_hp = NpcTraits.integer(data, "max_hp", max_hp, 1, 20000)
	speed = NpcTraits.integer(data, "speed", speed, 1, 1000)
	var old_damage := NpcTraits.integer(data, "damage", damage, 1, 10000)
	strength = NpcTraits.number(data, "strength", float(old_damage), 0.1, 10000.0)
	agility = NpcTraits.number(data, "agility", agility, 0.05, 100.0)
	armor = NpcTraits.integer(data, "armor", armor, 0, 1000)
	stamina_max = NpcTraits.integer(data, "stamina_max", stamina_max, 1, 500)
	level = NpcTraits.integer(data, "level", level, 1, 1000)
	calc_max = NpcTraits.integer(data, "calc_max", calc_max, 0, 100)
	spell_damage = NpcTraits.integer(data, "spell_damage", spell_damage, 0, 10000)
	can_reflect_spells = data.get("reflect", can_reflect_spells) == true
	can_dispel_spells = data.get("dispel", can_dispel_spells) == true
