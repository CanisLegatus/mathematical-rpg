class_name CombatSystem
extends RefCounted

enum Action { ATTACK, POWER, GUARD }
enum Status { OPEN, VICTORY, DEFEAT, REPELLED }

class Round:
	var answer: MathEngine.Outcome
	var damage_dealt: int = 0
	var damage_received: int = 0
	var wound_added: int = 0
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


func _init(player: PlayerState, opponent: EnemyState, balance: GameBalance, engine: MathEngine, wound_seed := 1) -> void:
	_player = player
	enemy = opponent
	_balance = balance
	_math = engine
	_wound_rng.seed = wound_seed ^ 0x71ac599
	quick = enemy.hp <= player.strength
	enemy.behavior = EnemyState.Behavior.FIGHT


func choose(action: Action, now_ms: int) -> bool:
	if status != Status.OPEN or trial != null or (quick and action != Action.ATTACK):
		return false
	last_action = action
	var difficulty: int = _difficulty(action)
	var agility_time: float = minf(_balance.max_agility_seconds, _player.agility * _balance.seconds_per_agility)
	var seconds: float = _balance.base_seconds + (difficulty - 1) * _balance.seconds_per_difficulty + agility_time
	trial = _math.begin(difficulty, seconds, now_ms)
	return true


func resolve(input: String, now_ms: int) -> Round:
	if status != Status.OPEN or trial == null:
		return null
	var evaluation: MathEngine.Result = _math.evaluate(trial, input, now_ms)
	trial = null
	var round_result := Round.new()
	round_result.answer = evaluation.outcome
	var success: bool = evaluation.outcome == MathEngine.Outcome.CORRECT
	var fast: int = _balance.fast_bonus if evaluation.elapsed_fraction <= _balance.fast_fraction else 0
	if success and last_action != Action.GUARD:
		var base: int = _player.strength
		if last_action == Action.POWER:
			base = roundi(base * _balance.power_multiplier)
		round_result.damage_dealt = mini(enemy.hp, base + fast)
		enemy.hp -= round_result.damage_dealt
		if enemy.hp == 0:
			enemy.behavior = EnemyState.Behavior.DEAD
			status = Status.VICTORY
			round_result.experience = enemy.experience
			round_result.levels = ProgressionSystem.award(_player, enemy.experience, _balance)
			return round_result
	var damage: int = enemy.damage - _player.effective_defense()
	if success and last_action == Action.GUARD:
		damage = floori(damage * _balance.guard_multiplier) - fast
	round_result.damage_received = mini(_player.hp, maxi(_balance.minimum_damage, damage))
	_player.hp -= round_result.damage_received
	if round_result.damage_received > 0:
		round_result.wound_added = PlayerState.serious_wound(round_result.damage_received,
			_player.max_hp, _player.wound_hp, false, _wound_rng.randi_range(0, 99))
		_player.wound_hp += round_result.wound_added
	if _player.hp == 0:
		status = Status.DEFEAT
	elif quick:
		status = Status.REPELLED
		enemy.behavior = EnemyState.Behavior.CHASE
	return round_result


@warning_ignore("integer_division")
func _difficulty(action: Action) -> int:
	var enemy_pressure: int = (enemy.level - 1) / maxi(1, _balance.levels_per_difficulty)
	var reduction: int = mini(_balance.max_intellect_reduction, _player.intellect / maxi(1, _balance.intellect_per_difficulty))
	var difficulty: int = _balance.base_difficulty + enemy_pressure + enemy.profile.challenge_modifier - reduction
	var base: int = clampi(difficulty, 1, _balance.difficulty_limit)
	if action == Action.POWER:
		return mini(_balance.difficulty_limit + _balance.power_difficulty, base + _balance.power_difficulty)
	return base
