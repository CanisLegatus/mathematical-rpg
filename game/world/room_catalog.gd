class_name RoomCatalog
extends RefCounted

enum Biome { STARTER, SALT, ARCHIVE, COPPER, SPACEX }

const KEYS: PackedStringArray = ["starter", "salt", "archive", "copper", "spacex"]
const NAME := 0
const SHAPE := 1
const WIDTH := 2
const HEIGHT := 3
const MOTIF := 4
const WEIGHTS := 5
const CAPS := 6
const COVERAGE := 7
static var _cache: Dictionary[int, Array] = {}


static func get_rooms(biome: int) -> Array:
	if _cache.has(biome):
		return _cache[biome]
	if biome < 0 or biome >= KEYS.size():
		return []
	var path := "res://game/world/room_catalogs/%s.gd" % KEYS[biome]
	var script := load(path) as GDScript
	if script == null:
		return []
	var rows: Array = script.get_script_constant_map().get("ROOMS", [])
	_cache[biome] = rows
	return rows


static func title(biome: int, index: int) -> String:
	var rows := get_rooms(biome)
	return rows[index][NAME] if index >= 0 and index < rows.size() else ""
