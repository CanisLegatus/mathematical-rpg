class_name OutpostFoeArt
extends RefCounted

static var _cache: Dictionary[String, Texture2D] = {}


static func key(kind: int) -> String:
	match kind:
		EnemyProfile.Kind.RAT: return "rat"
		EnemyProfile.Kind.JESTER: return "jester"
		EnemyProfile.Kind.PRIEST: return "priest"
		EnemyProfile.Kind.DROWNED: return "drowned"
	return ""


static func texture(kind: int, pose: String) -> Texture2D:
	var folder := key(kind)
	if folder.is_empty():
		return null
	var path := "res://assets/woodcut/outpost/%s/%s.png" % [folder, pose]
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var art := load(path) as Texture2D
	if art != null:
		_cache[path] = art
	return art
