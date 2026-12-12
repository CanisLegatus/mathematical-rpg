class_name AllyFormation
extends RefCounted
## A small number of ground-plane cohorts. Every combatant retains its
## combat slot; two bodies per cohort give the camera a legible silhouette.

const FRONT := [Vector2(0.350, 0.868), Vector2(0.238, 0.778), Vector2(0.142, 0.678)]
const REAR := [Vector2(0.397, 0.781), Vector2(0.284, 0.700), Vector2(0.094, 0.617)]


static func cohort_count(count: int) -> int:
	if count <= 2:
		return count
	return 3


static func actors(hp: Array[int], cohort: int, total_cohorts: int, active: int, other: int) -> Array[int]:
	var result: Array[int] = []
	for slot in [active, other]:
		if slot >= 0 and slot < hp.size() and slot % total_cohorts == cohort and not result.has(slot):
			result.append(slot)
	for slot in range(cohort, hp.size(), total_cohorts):
		if result.size() >= 2:
			break
		if hp[slot] > 0 and not result.has(slot):
			result.append(slot)
	return result


static func home(stage: Vector2, fighter_size: Vector2, cohort: int, behind: bool) -> Rect2:
	var pos: Vector2 = REAR[cohort] if behind else FRONT[cohort]
	# Depth is conveyed by the foot position and draw order, not by turning
	# one team's reserves into miniatures.
	var x := maxf(fighter_size.x * 0.66 + 2.0, stage.x * pos.x)
	var feet := stage.y * pos.y
	return Rect2(Vector2(x - fighter_size.x * 0.5, maxf(2.0, feet - fighter_size.y)), fighter_size)
