class_name OutpostCombatArt
extends RefCounted
## Foot-registered cels baked from the approved battle painting.
## Timings are visual only: initiative and damage remain battle events.

const CELL := Vector2(232, 232)
const FOOT := Vector2(116, 195)
const COLUMNS := 6
# Each row: duration, contact (negative when no signal), exposure cels.
const CLIPS := {
	&"sword": [0.72, 0.35, [0, 3, 4, 5, 6, 7, 8, 28, 0]],
	&"book": [0.72, 0.35, [0, 3, 4, 5, 6, 7, 8, 28, 0]],
	&"shield_bash": [0.66, 0.29, [0, 9, 10, 5, 27, 10, 8, 28, 0]],
	&"ram": [0.83, 0.45, [10, 10, 23, 24, 23, 27, 7, 8, 0]],
	&"sweep": [0.72, 0.35, [0, 3, 4, 5, 29, 7, 8, 28, 0]],
	&"guard": [0.49, -1.0, [0, 9, 10, 10, 9, 28, 0]],
	&"blockade": [0.42, -1.0, [0, 9, 10, 10, 10]],
	&"ward": [0.55, 0.22, [0, 18, 19, 20, 19, 18, 28, 0]],
	&"cast": [0.50, 0.23, [0, 18, 19, 20, 20, 18, 28, 0]],
	&"weak_cast": [0.50, 0.23, [28, 18, 19, 20, 18, 28, 0]],
	&"heal": [0.41, -1.0, [0, 18, 19, 19, 18, 28, 0]],
	&"charge": [0.51, -1.0, [0, 3, 4, 4, 3, 28, 0]],
	&"reflect": [0.36, -1.0, [0, 18, 19, 20, 8, 0]],
	&"absorb": [0.42, -1.0, [0, 9, 10, 10, 9, 28, 0]],
	&"rest": [0.51, -1.0, [0, 21, 22, 21, 28, 0]],
	&"hurt": [0.36, -1.0, [13, 14, 14, 13, 28, 0]],
	&"heavy_hurt": [0.73, -1.0, [13, 15, 16, 16, 17, 21, 28, 0]],
	&"dodge": [0.39, -1.0, [0, 11, 12, 12, 11, 28, 0]],
	&"down": [0.45, -1.0, [13, 15, 16, 25, 26, 26]],
}


static func texture(art_id: String, pose := "battle") -> Texture2D:
	if art_id.is_empty():
		return null
	var path := "res://assets/woodcut/neutrals/%s/%s.%s" % [art_id, pose, "webp" if pose == "combat" else "png"]
	return load(path) if ResourceLoader.exists(path) else null


static func motion_for(art: Texture2D) -> Texture2D:
	if art == null:
		return null
	return texture(art.resource_path.get_base_dir().get_file(), "combat")


static func frame_at(state: StringName, elapsed: float, clock: float, striding := false) -> int:
	if striding:
		return [23, 28, 24, 28][posmod(int(clock * 21.0), 4)]
	if state == &"brace":
		return 10
	if not CLIPS.has(state):
		return [0, 1, 0, 2][posmod(int(clock * 2.8), 4)]
	var clip: Array = CLIPS[state]
	var frames: Array = clip[2]
	var contact: float = clip[1]
	if contact > 0.0:
		# Put full extension on the exact update where impact is emitted.
		var index := floori(4.0 * elapsed / contact)
		if elapsed >= contact:
			index = 4 + floori((frames.size() - 4.0) * (elapsed - contact) / (float(clip[0]) - contact))
		return frames[clampi(index, 0, frames.size() - 1)]
	return frames[clampi(floori(frames.size() * elapsed / float(clip[0])), 0, frames.size() - 1)]


static func box_for_stature(painted_height: float, art: Texture2D) -> Vector2:
	const SHAPE := Vector2(0.68, 1.0)
	var dim := art.get_size()
	if not ResourceLoader.exists("res://assets/woodcut/neutrals/%s/combat.webp" % art.resource_path.get_base_dir().get_file()):
		return SHAPE * (painted_height / minf(0.96, SHAPE.x * 1.32 / dim.aspect()))
	# The standardized atlas uses a 164px painted idle; the separately
	# authored captain sheet has a 156px idle on the same foot rail.
	var ink := 156.0 if art.resource_path.get_base_dir().get_file() == "captain" else 164.0
	var pixels_per_box := minf(0.96, SHAPE.x * 1.32 / dim.aspect())
	var registered := roundf(dim.y * minf(164.0 / dim.y, 154.0 / dim.x))
	return SHAPE * (painted_height * registered / (pixels_per_box * ink))


static func paint_extent(rig: Control, art: Texture2D) -> Vector2:
	var dim := art.get_size()
	return dim * minf(rig.size.y * 0.96 / dim.y, rig.size.x * 1.32 / dim.x)


static func cel_unit(rig: Control, art: Texture2D) -> float:
	var dim := art.get_size()
	return paint_extent(rig, art).y / roundf(dim.y * minf(164.0 / dim.y, 154.0 / dim.x))


static func spell_socket(rig: Control, art: Texture2D) -> Vector2:
	# Magic merchant's prism is held in the forward, raised hand.
	return paint_extent(rig, art) * Vector2(-0.49, -0.75)


static func draw_actor(rig: Control, art: Texture2D, motion: Texture2D, feet: Vector2, cel: int) -> void:
	var extent := paint_extent(rig, art)
	if motion == null:
		rig.draw_texture_rect(art, Rect2(feet - Vector2(extent.x * 0.5, extent.y), extent), false)
		return
	var unit := cel_unit(rig, art)
	var shadow := PackedVector2Array()
	for i in 20:
		var theta := TAU * float(i) / 20
		shadow.append(feet + Vector2(cos(theta) * extent.x * 0.33, sin(theta) * extent.y * 0.040))
	rig.draw_colored_polygon(shadow, Color(0.04, 0.025, 0.019, 0.47))
	@warning_ignore("integer_division")
	var patch := Rect2(Vector2(cel % COLUMNS, cel / COLUMNS) * CELL, CELL)
	rig.draw_texture_rect_region(motion, Rect2(feet - FOOT * unit, CELL * unit), patch)
