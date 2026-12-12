class_name OutpostCombat
extends RefCounted

# A profile carries its identity through both initiative and targeting.
const ROLES := {
	"guard": ["Стражник", "guard"],
	"captain": ["Капитан", "captain"],
	"merchant_magic": ["Торговец магией", "magic"],
	"merchant_knowledge": ["Книготорговец", "knowledge"],
	"merchant_weapons": ["Оружейник", "weapons"],
	"merchant_haberdashery": ["Галантерейщик", "haberdashery"],
	"resident_keys": ["Ключник", "keykeeper"],
	"resident_courier": ["Курьер", "courier"],
	"resident_baker": ["Пекарь", "baker"],
	"resident_mason": ["Каменщик", "mason"],
	"citizen": ["Обыватель", "crowd_1"],
}


static func profile_for(role_id: String, art_id := "") -> EnemyProfile:
	var profile := EnemyProfile.new()
	var row: Array = ROLES.get(role_id, ROLES["citizen"])
	profile.set_meta("role_id", role_id)
	profile.set_meta("art_id", row[1] if art_id.is_empty() else art_id)
	profile.title = row[0]
	profile.field_faction = &"outpost"
	profile.spell_impact = EnemyProfile.SpellImpact.RECOIL
	profile.health = 18
	profile.damage = 4
	profile.speed = 85
	profile.stamina = 10
	profile.experience = 0
	match role_id:
		"guard":
			profile.health = 38
			profile.damage = 8
			profile.armor = 3
			profile.speed = 96
			profile.stamina = 18
		"captain":
			profile.health = 58
			profile.damage = 12
			profile.armor = 4
			profile.speed = 102
			profile.stamina = 26
		"merchant_magic":
			profile.spell_damage = 9
			profile.spell_reserve = 6
			profile.can_dispel_spells = true
	return profile


static func as_ally(actor: EnemyState) -> BattleAlly:
	var ally := BattleAlly.new(actor.profile.title, actor.cell, actor.hp, actor.max_hp, actor.speed)
	ally.role_id = actor.profile.get_meta("role_id", "")
	ally.art_id = actor.profile.get_meta("art_id", "")
	ally.strength = actor.strength
	ally.agility = actor.agility
	ally.armor = actor.armor
	ally.level = actor.level
	ally.stamina_max = actor.field_stamina_max()
	ally.stamina = actor.field_battle_stamina if actor.field_battle_stamina >= 0 else ally.stamina_max
	ally.calc_max = actor.spell_reserve()
	ally.calc = ally.calc_max
	ally.spell_damage = actor.spell_damage()
	ally.can_reflect_spells = actor.profile.can_reflect_spells
	ally.can_dispel_spells = actor.profile.can_dispel_spells
	ally.heal_charges = 0
	return ally
