class_name EnemyProfile
extends Resource

enum Kind { SHIELD, RAT, JESTER, PRIEST, DROWNED }

@export var kind: Kind = Kind.SHIELD

@export var title: String = "Скелет"
@export var field_faction: StringName = &"marauders"
@export_range(1, 100) var level: int = 1
@export_range(1, 10000) var health: int = 12
@export_range(1, 1000) var damage: int = 5
@export_range(0.1, 20.0) var agility := 1.0
@export_range(0, 1000) var armor := 0
## Zero uses the archetype's ordinary endurance progression.
@export_range(0, 100) var stamina := 0
## Shared speed for initiative and field steps. 100 is one tile per field turn.
@export_range(35, 240) var speed: int = 100
@export_range(1, 50) var detection: int = 6
@export_range(0, 20) var challenge_modifier: int = 0
@export_range(0, 1000) var experience: int = 8

## Optional arena spell kit. Existing shield skeletons have no reserve and
## cannot cast, reflect or dispel. AUTO preserves their bone-shatter reaction.
enum SpellImpact { AUTO, BONES, RECOIL }
@export_range(0, 100) var spell_reserve := 0
@export_range(0, 100) var spell_damage := 0
@export var can_reflect_spells := false
@export var can_dispel_spells := false
@export var spell_impact := SpellImpact.AUTO


func shatters_on_spell() -> bool:
	match spell_impact:
		SpellImpact.BONES:
			return true
		SpellImpact.RECOIL:
			return false
	return spell_reserve == 0 and spell_damage == 0 and not can_reflect_spells and not can_dispel_spells
