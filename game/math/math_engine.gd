class_name MathEngine
extends RefCounted

enum Operation { ADD, SUBTRACT, MULTIPLY, DIVIDE }
enum Outcome { CORRECT, WRONG, TIMEOUT }

class Problem:
	var operation: Operation
	var left: int
	var right: int
	var answer: int
	var custom_expression := ""

	func expression() -> String:
		if not custom_expression.is_empty(): return custom_expression
		return "%d %s %d" % [left, ["+", "−", "×", "÷"][operation], right]


class Trial:
	var problem: Problem
	var started_ms: int
	var duration_ms: int

	func remaining(now_ms: int) -> int:
		return clampi(started_ms + duration_ms - now_ms, 0, duration_ms)


class Result:
	var outcome: Outcome
	var elapsed_ms: int
	var elapsed_fraction: float


var _rng := RandomNumberGenerator.new()
var _settings: MathSettings


func _init(seed_value: int, settings: MathSettings) -> void:
	_rng.seed = seed_value
	_settings = settings


func generate(difficulty: int) -> Problem:
	var rank: int = clampi(difficulty, 1, 100)
	var choices: Array[Operation] = [Operation.ADD, Operation.SUBTRACT]
	if rank >= _settings.multiplication_difficulty:
		choices.append(Operation.MULTIPLY)
	if rank >= _settings.division_difficulty:
		choices.append(Operation.DIVIDE)
	var problem := Problem.new()
	problem.operation = choices[_rng.randi_range(0, choices.size() - 1)]
	# Keep configurable operands in a range that fits the integer answer input.
	var low: int = clampi(_settings.minimum_operand, 1, 999)
	var add_high: int = clampi(_settings.addition_start + (rank - 1) * _settings.addition_step, low, 999)
	var factor_high: int = clampi(_settings.factor_start + (rank - 1) * _settings.factor_step, low, 999)
	var high: int = add_high if problem.operation <= Operation.SUBTRACT else factor_high
	var a: int = _rng.randi_range(low, high)
	var b: int = _rng.randi_range(low, high)
	problem.left = a
	problem.right = b
	match problem.operation:
		Operation.ADD:
			problem.answer = a + b
		Operation.SUBTRACT:
			problem.left = maxi(a, b)
			problem.right = mini(a, b)
			problem.answer = absi(a - b)
		Operation.MULTIPLY:
			problem.answer = a * b
		Operation.DIVIDE:
			problem.left = a * b
			problem.answer = a
	return problem


func begin(difficulty: int, seconds: float, now_ms: int) -> Trial:
	var trial := Trial.new()
	trial.problem = generate(difficulty)
	trial.started_ms = now_ms
	trial.duration_ms = maxi(1, roundi(seconds * 1000))
	return trial


func begin_study(difficulty: int, seconds: float, now_ms: int) -> Trial:
	var question := StudyProblem.generate(_rng, difficulty, false)
	var problem := Problem.new()
	problem.answer = question.numerator
	problem.custom_expression = question.prompt.trim_suffix(" = ?")
	var trial := Trial.new()
	trial.problem = problem
	trial.started_ms = now_ms
	trial.duration_ms = maxi(1, roundi(seconds * 1000))
	return trial


static func evaluate(trial: Trial, input: String, now_ms: int) -> Result:
	var result := Result.new()
	result.elapsed_ms = clampi(now_ms - trial.started_ms, 0, trial.duration_ms)
	result.elapsed_fraction = float(result.elapsed_ms) / trial.duration_ms
	if trial.remaining(now_ms) == 0:
		result.outcome = Outcome.TIMEOUT
	elif _matches(trial.problem.answer, input):
		result.outcome = Outcome.CORRECT
	else:
		result.outcome = Outcome.WRONG
	return result


static func _matches(answer: int, input: String) -> bool:
	var digits: String = input.strip_edges().replace("−", "-")
	return digits.length() <= 9 and digits.is_valid_int() and digits.to_int() == answer
