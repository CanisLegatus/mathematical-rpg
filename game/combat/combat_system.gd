class_name CombatSystem
extends RefCounted

enum Action { ATTACK, POWER, GUARD }
enum Status { OPEN, VICTORY, DEFEAT, REPELLED }

class Round:
	var answer: MathEngine.Outcome
	var damage_dealt: int = 0
	var damage_received: int = 0
	var powerful_hit := false
	var powerful_received := false
	var attack_missed := false
	var enemy_missed := false
	var wound_added: int = 0
	var stamina_restored: int = 0
	var medkit_restored: int = 0
	var medkit_cured: int = 0
	var experience: int = 0
	var levels: int = 0


var status: Status = Status.OPEN
var enemy: EnemyState
var quick: bool
var trial: MathEngine.Trial
var last_action: Action = Action.ATTACK
var _player: PlayerState
var _balance: GameBalance
var _math: MathEngine
var _wound_rng := RandomNumberGenerator.new()
var _physical_rng := RandomNumberGenerator.new()
var _immediate_physical := false
var _pending_physical := false

func can_cast() -> bool:
	return not _immediate_physical or _player.knowledge.afford(Knowledge.FORCE[0]["cost"], _player.intellect)

func mana_caption() -> String:
	return "Исчисление %d/%d" % [_player.knowledge.energy(Knowledge.MATH, _player.intellect),
		_player.knowledge.capacity(Knowledge.MATH, _player.intellect)]


func _init(player: PlayerState, opponent: EnemyState, balance: GameBalance, engine: MathEngine, wound_seed := 1, immediate_physical := false) -> void:
	_player = player
	enemy = opponent
	_balance = balance
	_math = engine
	_wound_rng.seed = wound_seed ^ 0x71ac599
	_physical_rng.seed = wound_seed ^ 0x6da291
	_immediate_physical = immediate_physical
	quick = not _immediate_physical and enemy.hp <= player.strength
	enemy.behavior = EnemyState.Behavior.FIGHT


func choose(action: Action, now_ms: int) -> bool:
	if status != Status.OPEN or trial != null or _pending_physical or (quick and action != Action.ATTACK):
		return false
	if _immediate_physical and action == Action.POWER and not _player.knowledge.spend(Knowledge.FORCE[0]["cost"], _player.intellect):
		return false
	last_action = action
	if _immediate_physical and action in [Action.ATTACK, Action.GUARD]:
		_pending_physical = true
		return true
	var difficulty: int = _difficulty(action)
	var agility_time: float = minf(_balance.max_agility_seconds, _player.agility * _balance.seconds_per_agility)
	var seconds: float = _balance.base_seconds + (difficulty - 1) * _balance.seconds_per_difficulty + agility_time
	trial = _math.begin_study(difficulty, seconds, now_ms) if _immediate_physical and action == Action.POWER else _math.begin(difficulty, seconds, now_ms)
	return true


func immediate_action_pending() -> bool:
	return _pending_physical


func resolve(input: String, now_ms: int) -> Round:
	if status != Status.OPEN or (trial == null and not _pending_physical):
		return null
	var immediate := _pending_physical
	_pending_physical = false
	var round_result := Round.new()
	var fast := 0
	var remaining_fraction := 0.0
	if immediate:
		round_result.answer = MathEngine.Outcome.CORRECT
	else:
		var evaluation: MathEngine.Result = _math.evaluate(trial, input, now_ms)
		trial = null
		round_result.answer = evaluation.outcome
		remaining_fraction = 1.0 - evaluation.elapsed_fraction
		fast = _balance.fast_bonus if evaluation.elapsed_fraction <= _balance.fast_fraction else 0
	var success := round_result.answer == MathEngine.Outcome.CORRECT
	var player_energy := PhysicalAttack.freshness(_player.field_stamina(), _player.field_stamina_max())
	var enemy_stamina_max := enemy.field_stamina_max()
	var enemy_stamina := enemy_stamina_max if enemy.field_battle_stamina < 0 else enemy.field_battle_stamina
	var enemy_energy := PhysicalAttack.freshness(enemy_stamina, enemy_stamina_max)
	if last_action == Action.ATTACK:
		_player.stamina_spent = mini(_player.field_stamina_max(), _player.stamina_spent + 1)
	if success and last_action != Action.GUARD:
		var attack := 0
		if last_action == Action.POWER:
			if _immediate_physical:
				attack = Knowledge.spell_damage(Knowledge.FORCE[0]["bounds"], Knowledge.scale(_player.knowledge.rank(Knowledge.MATH)),
					remaining_fraction, _physical_rng.randf())
				_player.knowledge.award_cast(Knowledge.FORCE[0]["cost"], _player.intellect)
				_player.knowledge.train_skill("cast")
			else:
				attack = roundi(_player.strength * _balance.power_multiplier) + fast
		elif _physical_rng.randf() < PhysicalAttack.hit_chance(_player.agility, enemy.agility,
				player_energy, enemy_energy):
			var window := PhysicalAttack.bounds(_player.strength, _player.level, PhysicalAttack.Move.STRIKE)
			attack = PhysicalAttack.mitigate(PhysicalAttack.damage_roll(window, player_energy, _physical_rng.randf()),
				enemy.armor)
		else:
			round_result.attack_missed = true
		round_result.powerful_hit = Knowledge.powerful(attack, enemy.max_hp)
		if _immediate_physical and last_action == Action.ATTACK and attack > 0:
			_player.knowledge.train_skill("strike")
		round_result.damage_dealt = mini(enemy.hp, attack)
		enemy.hp -= round_result.damage_dealt
		if enemy.hp == 0:
			enemy.behavior = EnemyState.Behavior.DEAD
			status = Status.VICTORY
			round_result.experience = enemy.experience
			round_result.levels = ProgressionSystem.award(_player, enemy.experience, _balance)
			return round_result
	var defending := success and last_action == Action.GUARD
	_receive_enemy_turn(round_result, defending, immediate, fast, player_energy)
	if defending and _player.hp > 0:
		round_result.stamina_restored = mini(ProfessorDuel.DEFENSE_RECOVERY, _player.stamina_spent)
		_player.stamina_spent -= round_result.stamina_restored
	return round_result


func can_open_combat_inventory() -> bool:
	return status == Status.OPEN and not quick and trial == null and not _pending_physical and _player.hp > 0


func can_use_combat_medkit() -> bool:
	return can_open_combat_inventory() and (_player.hp < _player.max_hp or _player.wound_hp > 0) \
		and int(_player.inventory.bag.get("medkit", 0)) > 0


func use_combat_medkit() -> Round:
	if not can_use_combat_medkit() or not _player.inventory.consume("medkit"):
		return null
	var round_result := Round.new()
	round_result.answer = MathEngine.Outcome.CORRECT
	round_result.medkit_restored = _player.max_hp - _player.hp
	round_result.medkit_cured = _player.wound_hp
	_player.use_medkit()
	var player_energy := PhysicalAttack.freshness(_player.field_stamina(), _player.field_stamina_max())
	_receive_enemy_turn(round_result, false, false, 0, player_energy)
	return round_result


func _receive_enemy_turn(round_result: Round, guarding: bool, immediate: bool, fast: int, player_energy: float) -> void:
	var enemy_stamina_max := enemy.field_stamina_max()
	var enemy_stamina := enemy_stamina_max if enemy.field_battle_stamina < 0 else enemy.field_battle_stamina
	var enemy_energy := PhysicalAttack.freshness(enemy_stamina, enemy_stamina_max)
	enemy.field_battle_stamina = maxi(0, enemy_stamina - 1)
	if _physical_rng.randf() < PhysicalAttack.hit_chance(enemy.agility, _player.agility,
			enemy_energy, player_energy, guarding):
		var window := PhysicalAttack.bounds(enemy.strength, enemy.level, PhysicalAttack.Move.STRIKE)
		var damage := PhysicalAttack.damage_roll(window, enemy_energy, _physical_rng.randf())
		damage = PhysicalAttack.mitigate(damage, _player.effective_defense())
		if guarding:
			damage = 0 if immediate else floori(damage * _balance.guard_multiplier) - fast
		var minimum := 0 if guarding and immediate else _balance.minimum_damage
		round_result.powerful_received = Knowledge.powerful(maxi(minimum, damage), _player.max_hp)
		round_result.damage_received = mini(_player.hp, maxi(minimum, damage))
		if _immediate_physical and guarding:
			_player.knowledge.train_skill("block")
		_player.hp -= round_result.damage_received
	else:
		round_result.enemy_missed = true
		if _immediate_physical:
			_player.knowledge.train_skill("dodge")
	if round_result.damage_received > 0:
		round_result.wound_added = PlayerState.serious_wound(round_result.damage_received,
			_player.max_hp, _player.wound_hp, false, _wound_rng.randi_range(0, 99))
		_player.wound_hp += round_result.wound_added
	if _player.hp == 0:
		status = Status.DEFEAT
	elif quick:
		status = Status.REPELLED
		enemy.behavior = EnemyState.Behavior.CHASE


@warning_ignore("integer_division")
func _difficulty(action: Action) -> int:
	var enemy_pressure: int = (enemy.level - 1) / maxi(1, _balance.levels_per_difficulty)
	var reduction: int = mini(_balance.max_intellect_reduction, _player.intellect / maxi(1, _balance.intellect_per_difficulty))
	var difficulty: int = _balance.base_difficulty + enemy_pressure + enemy.challenge_modifier - reduction
	var base: int = clampi(difficulty, 1, _balance.difficulty_limit)
	if action == Action.POWER:
		if _immediate_physical:
			return Knowledge.test_rank(2, _player.knowledge.rank(Knowledge.MATH), _player.knowledge.difficulty)
		return mini(_balance.difficulty_limit + _balance.power_difficulty, base + _balance.power_difficulty)
	return base
