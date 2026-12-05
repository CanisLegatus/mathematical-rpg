class_name OutpostRoster
extends RefCounted
## Stable, allowlisted resource identifiers. Save data must never choose a path.

const RAT: EnemyProfile = preload("res://data/outpost_rat.tres")
const JESTER: EnemyProfile = preload("res://data/outpost_jester.tres")
const PRIEST: EnemyProfile = preload("res://data/outpost_priest.tres")
const DROWNED: EnemyProfile = preload("res://data/outpost_drowned.tres")


static func typed_profile(kind: int) -> EnemyProfile:
	match kind:
		EnemyProfile.Kind.RAT: return RAT
		EnemyProfile.Kind.JESTER: return JESTER
		EnemyProfile.Kind.PRIEST: return PRIEST
		EnemyProfile.Kind.DROWNED: return DROWNED
		_: return null
