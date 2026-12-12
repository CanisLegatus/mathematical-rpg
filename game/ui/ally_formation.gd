class_name AllyFormation
extends RefCounted
## A small number of ground-plane cohorts. Every combatant retains its
## combat slot; two bodies per cohort give the camera a legible silhouette.

const WIDTH_RATIO := 0.76
const FRONT := [Vector2(0.350, 0.868), Vector2(0.238, 0.778), Vector2(0.125, 0.678)]
const REAR := [Vector2(0.397, 0.781), Vector2(0.284, 0.700), Vector2(0.082, 0.617)]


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


static func home(stage: Vector2, figure_height: float, cohort: int, behind: bool, single: bool) -> Rect2:
	var unit := minf(figure_height * (0.94 if single else 0.91), stage.x * (0.24 if single else 0.207))
	unit *= [1.0, 0.91, 0.84][cohort] * (0.86 if behind else 1.0)
	var pos: Vector2 = REAR[cohort] if behind else FRONT[cohort]
	var size := Vector2(unit * WIDTH_RATIO, unit)
	var x := maxf(size.x * 0.5 + 2.0, stage.x * pos.x)
	var feet := stage.y * pos.y
	return Rect2(Vector2(x - size.x * 0.5, maxf(2.0, feet - size.y)), size)
