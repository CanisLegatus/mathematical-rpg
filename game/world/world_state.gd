class_name WorldState
extends RefCounted

var map: DungeonMap
var player: PlayerState
var enemies: Array[EnemyState] = []
var floor_number: int = 1
var seed_value: int
var balance: GameBalance
var dungeon_settings: DungeonSettings
var regular_profile: EnemyProfile
var elite_profile: EnemyProfile
var _themed_run := false


func _init(run_seed: int, rules: GameBalance, settings: DungeonSettings, regular: EnemyProfile, elite: EnemyProfile, themed_run: bool = false) -> void:
	seed_value = run_seed
	balance = rules
	dungeon_settings = settings
	regular_profile = regular
	elite_profile = elite
	_themed_run = themed_run
	player = PlayerState.new(balance)
	_build_floor()


func enemy_at(cell: Vector2i) -> EnemyState:
	for enemy in enemies:
		if enemy.hp > 0 and enemy.cell == cell:
			return enemy
	return null


func descend() -> void:
	floor_number += 1
	player.hp = mini(player.max_hp, player.hp + balance.recovery_per_floor)
	_build_floor()


func _build_floor() -> void:
	var floor_seed := seed_value ^ (floor_number - 1) * 0x5bd1e995
	if _themed_run:
		var biome := ((floor_number - 1) / 2) % RoomCatalog.KEYS.size()
		map = RoomDungeon.generate(biome, floor_number, floor_seed)
	else:
		map = WorldGenerator.generate(dungeon_settings, floor_seed)
	player.cell = map.start
	enemies.clear()
	for i in range(map.enemy_spawns.size()):
		var elite: bool = (i + 1) % maxi(1, balance.elite_interval) == 0
		var profile: EnemyProfile = elite_profile if elite else regular_profile
		enemies.append(EnemyState.new(profile, map.enemy_spawns[i], floor_number, elite, balance))
