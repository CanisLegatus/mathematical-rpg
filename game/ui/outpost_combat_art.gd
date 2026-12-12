class_name OutpostCombatArt
extends RefCounted

static func texture(art_id: String, pose := "battle") -> Texture2D:
	if art_id.is_empty():
		return null
	var path := "res://assets/woodcut/neutrals/%s/%s.png" % [art_id, pose]
	return load(path) if ResourceLoader.exists(path) else null


static func draw_actor(rig: Control, art: Texture2D, feet: Vector2, angle: float, down: bool) -> void:
	var dim := art.get_size()
	var extent := dim * minf(rig.size.y * 0.96 / dim.y, rig.size.x * 1.32 / dim.x)
	rig.draw_set_transform(feet, angle if not down else 1.32)
	rig.draw_texture_rect(art, Rect2(Vector2(-extent.x * 0.5, -extent.y), extent), false,
		Color(1,1,1,0.42 if down else 1.0))
	rig.draw_set_transform(Vector2.ZERO)
