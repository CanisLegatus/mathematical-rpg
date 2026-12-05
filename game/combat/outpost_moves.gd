class_name OutpostMoves
extends RefCounted
## Physical move ranges and common damage preparation for the new Outpost
## creatures. Initiative and live encounter state stay in the duel.

const CONFUSION_CHANCE := 0.13
const GRAB_ESCAPE_COST := 3
const BITE_CAP := 2

const LABELS := {
	"bite": "Укус", "arm_throw": "Бросок рукой", "palm": "Тяжёлая ладонь",
	"sweep": "Широкий взмах", "slam": "Удар о пол",
}


static func bounds(kind: String, strength: float, level: int) -> Vector2i:
	match kind:
		"bite":
			return Vector2i(1, BITE_CAP)
		"palm":
			return PhysicalAttack.bounds(strength, level, PhysicalAttack.Move.BOOK)
		"sweep":
			return PhysicalAttack.bounds(strength * 0.72, level, PhysicalAttack.Move.STRIKE)
		"slam":
			return PhysicalAttack.bounds(strength, level, PhysicalAttack.Move.HEAVY)
		_:
			return PhysicalAttack.bounds(strength, level, PhysicalAttack.Move.STRIKE)
