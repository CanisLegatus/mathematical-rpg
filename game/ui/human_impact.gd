class_name HumanImpact
extends RefCounted
## A visual response to an already-resolved powerful hit. Distances are
## expressed in body height rather than raw pixels. No HP or initiative here.

# Horizontal carry, lift, flight time, floor slide and settle time. Distinct
# recovery timing complements the silhouettes authored for each actor.
const PROFILES := {
	"hero": [0.61, 0.20, 0.27, 0.16, 0.19],
	"mentor": [0.62, 0.14, 0.26, 0.19, 0.23],
	"guard": [0.53, 0.15, 0.23, 0.22, 0.23],
	"captain": [0.40, 0.09, 0.20, 0.29, 0.27],
	"magic": [0.69, 0.26, 0.30, 0.14, 0.20],
	"knowledge": [0.56, 0.14, 0.23, 0.20, 0.26],
	"weapons": [0.48, 0.12, 0.22, 0.16, 0.21],
	"haberdashery": [0.74, 0.23, 0.29, 0.26, 0.19],
	"keykeeper": [0.51, 0.13, 0.24, 0.17, 0.32],
	"courier": [0.94, 0.31, 0.32, 0.25, 0.17],
	"baker": [0.56, 0.11, 0.24, 0.32, 0.28],
	"mason": [0.49, 0.10, 0.21, 0.21, 0.28],
	"crowd_1": [0.64, 0.18, 0.25, 0.24, 0.19],
	"crowd_2": [0.71, 0.22, 0.29, 0.17, 0.26],
	"crowd_3": [0.83, 0.26, 0.31, 0.19, 0.20],
	"crowd_4": [0.58, 0.13, 0.24, 0.28, 0.23],
}


static func plan(art_id: String, feet: Vector2, height: float, arena: Vector2, toward: Vector2,
		outline_half: float) -> Dictionary:
	var motion: Array = PROFILES.get(art_id, PROFILES["mentor"])
	var side := -1.0 if toward.x < 0.0 else 1.0
	var left := clampf(outline_half, 2.0, arena.x * 0.5)
	var right := arena.x - left
	var room := maxf(0.0, right - feet.x if side > 0 else feet.x - left)
	var intended := height * float(motion[0])
	var arrival := minf(room, intended)
	var remaining := room - arrival
	return {
		"side": side, "carry": arrival * side, "lift": height * float(motion[1]),
		"air_time": float(motion[2]), "slide": minf(remaining, height * float(motion[3])) * side,
		"settle": float(motion[4]), "wall": room < intended * 0.84,
	}


static func flight(route: Dictionary, t: float) -> Vector2:
	var elapsed := clampf(t, 0.0, 1.0)
	var carry := float(route["carry"]) * (1.0 - pow(1.0 - elapsed, 1.45))
	var lift := 4.0 * float(route["lift"]) * elapsed * (1.0 - elapsed)
	return Vector2(carry, -lift)


# The Traveler and mentor have an original 3-cel sheet with their usual
# character pivots. Other human rigs use the equivalent indexed atlas cels.
static func authored_pose(cel: int) -> int:
	match cel:
		15, 16: return 0
		17, 25: return 1
		26: return 2
	return -1
