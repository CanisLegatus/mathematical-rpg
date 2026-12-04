class_name RoomCatalog
extends RefCounted

enum Biome { STARTER, SALT, ARCHIVE, COPPER, SPACEX, BEAVER, LUMBER, OUTCAST }

const KEYS: PackedStringArray = ["starter", "salt", "archive", "copper", "spacex", "beaver", "lumber", "outcast"]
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


## The catalog's dimensions are preferences, not footprints. Each semantic
## role has bounds and can sample only shape families compatible with its use.
static func geometry_profile(row: Array) -> Dictionary:
	var base := Vector2i(int(row[WIDTH]), int(row[HEIGHT]))
	var shape := String(row[SHAPE]).to_lower()
	var motif := String(row[MOTIF])
	var along_x := base.x >= base.y
	var transit := motif == "transit"
	var difference := absi(base.x - base.y)
	var span := Vector2i(2, 2)
	if shape == "narrow" or motif in ["axis", "rails", "conduit", "parking", "transit"]:
		span = Vector2i(3, 1) if along_x or transit else Vector2i(1, 3)
	if shape == "ring":
		span = Vector2i(2, 2)
	var minimum := (base - span).max(Vector2i(9, 9) if shape == "ring" else Vector2i(7, 7))
	var maximum := (base + span).max(minimum + Vector2i.ONE)
	var aspect := float(base.x) / float(base.y)
	var shapes: Array[String] = [shape]
	if not transit and motif not in ["rails", "conduit"]:
		match shape:
			"rect": shapes.assign(["rect", "rect", "chamfer", "alcove"])
			"alcove": shapes.assign(["alcove", "alcove", "rect"])
			"chamfer": shapes.assign(["chamfer", "chamfer", "rect"])
			"l": shapes.assign(["l", "l", "alcove"])
	return {
		"shape": shape, "shapes": shapes, "motif": motif, "preferred": base,
		"minimum": minimum, "maximum": maximum,
		"aspect_min": maxf(1.45, aspect * 0.83) if transit else aspect * (0.90 if difference >= 3 else 0.77),
		"aspect_max": aspect * (1.24 if difference >= 3 else 1.30),
		"clearance": 3 if motif in ["landing", "transit", "parking"] else 2,
	}
