class_name ProgressionSystem
extends RefCounted


static func award(player: PlayerState, amount: int, balance: GameBalance) -> int:
	player.experience += amount
	var gained: int = 0
	while player.experience >= player.experience_target:
		player.experience -= player.experience_target
		player.level += 1
		gained += 1
		player.experience_target += maxi(0, balance.experience_target_growth)
		player.max_hp += balance.health_growth
		player.hp = mini(player.hp + balance.health_growth, player.max_hp)
		player.strength += balance.strength_growth
		player.defense += balance.defense_growth
		player.agility += balance.agility_growth
		player.intellect += balance.intellect_growth
	return gained
