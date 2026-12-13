class_name SectorLayouts
extends RefCounted
## Each die controls one bounded input of the same grow-and-braid pipeline.
## There is no whole-sector layout selector.

const KEY := &"sector_dice"


static func roll(seed: int, floor_number: int, introductory: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x6adb367f
	var depth := RoomDungeon.phase_for_floor(floor_number)
	var furnished := clampi(floori(lerpf(-1.55, 6.10 + depth * 0.35, rng.randf())), 0, 7)
	var vacant := floori(lerpf(0.35, 4.0, rng.randf()))
	var junctions := maxi(0, floori(lerpf(-2.10, 13.0, pow(rng.randf(), 1.48))))
	var spacing := rng.randf()
	var hall_volume := rng.randf()
	var aspect := rng.randf_range(-1.0, 1.0)
	var branching := rng.randf()
	var bend := rng.randf()
	var braid := rng.randf()
	var blind := rng.randf()
	var width := rng.randf()
	var shortcut := rng.randf()
	if introductory:
		furnished = maxi(furnished, 2)
		vacant = maxi(vacant, 1)
	if furnished + vacant == 0:
		# A roomless sector still needs a nontrivial arrival network and
		# enough separate approaches for its physical world connections.
		junctions = maxi(4, junctions)
	return {
		"furnished": furnished, "vacant": vacant, "junctions": junctions,
		"spacing": spacing, "hall_volume": hall_volume, "aspect": aspect,
		"branching": branching, "bend": bend, "braid": braid,
		"blind": blind, "width": width, "shortcut": shortcut,
		"introductory": introductory,
	}


static func generate(biome: int, floor_number: int, seed: int, introductory: bool = false, district_type := "") -> DungeonMap:
	return RoomDungeon.generate(biome, floor_number, seed, false, roll(seed, floor_number, introductory), district_type)
