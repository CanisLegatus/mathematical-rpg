class_name StudyProblem
extends RefCounted
## Bounded templates with an exact answer and an explanation, no remote generator.
var prompt := ""
var explanation := ""
var numerator := 0
var denominator := 1

static func generate(rng: RandomNumberGenerator, rank: int, allow_fraction := true) -> StudyProblem:
	var p := StudyProblem.new()
	var a := rng.randi_range(2, 8 + rank * 2)
	var b := rng.randi_range(2, 8 + rank)
	var c := rng.randi_range(2, 4 + rank)
	var kind := rng.randi_range(4 if rank >= 8 else 0, 2 if rank <= 2 else 4 if rank < 6 else 7)
	match kind:
		0: p._make("%d + %d" % [a, b], a + b, "Сложи %d и %d." % [a, b])
		1: p._make("%d − %d" % [a, b], a - b, "Вычти %d из %d." % [b, a])
		2: p._make("%d × %d" % [a, b], a * b, "Умножь %d на %d." % [a, b])
		3: p._make("%d ÷ %d" % [a * b, b], a, "%d × %d = %d." % [a, b, a * b])
		4: p._make("%d × %d + %d" % [a, b, c], a * b + c, "Сначала умножь: %d. Потом прибавь %d." % [a * b, c])
		5: p._make("(%d + %d) × %d" % [a, b, c], (a + b) * c, "В скобках %d. Умножь на %d." % [a + b, c])
		6: p._make("%d² − %d × %d" % [a, b, c], a * a - b * c, "Сначала вычисли %d² = %d и произведение %d." % [a, a * a, b * c])
		_:
			if not allow_fraction:
				p._make("(%d − %d) × %d + %d" % [a, b, c, b], (a - b) * c + b, "Скобки дают %d. Умножь на %d и прибавь %d." % [a - b, c, b])
			else:
				var den := [2, 4, 5, 8][rng.randi_range(0, 3)] as int
				p._make("%d/%d + %d/%d" % [a, den, b, den], a + b, "Сложи числители, знаменатель остаётся %d." % den, den)
	return p

func _make(text: String, solution: int, why: String, den := 1) -> void:
	prompt = text + " = ?"
	numerator = solution
	denominator = den
	explanation = why

func answer() -> String:
	return str(numerator) if denominator == 1 else "%d/%d" % [numerator, denominator]

func accepts(input: String) -> bool:
	var text := input.strip_edges().replace("−", "-").replace(",", ".")
	if text.length() > 18:
		return false
	if "/" in text:
		var ratio := text.split("/")
		if ratio.size() != 2 or not ratio[0].is_valid_int() or not ratio[1].is_valid_int() or ratio[1].to_int() == 0 				or ratio[0].length() > 8 or ratio[1].length() > 8:
			return false
		return ratio[0].to_int() * denominator == numerator * ratio[1].to_int()
	if not text.is_valid_float():
		return false
	return absf(text.to_float() - float(numerator) / denominator) < 0.000001
