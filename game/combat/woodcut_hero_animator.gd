class_name WoodcutHeroAnimator
extends TextureRect
## Registered, individually painted key poses for the ash-cloak Wanderer.
## Timing is visual only: the arena remains the authority for contact and damage.

const SHEET := preload("res://assets/woodcut/hero/battle_poses.webp")
const FRAME_SIZE := Vector2(340, 400)
# Idle cel boots land on y=394; the visible figure starts at y=26.
const SOLE_Y := 394.0
const STANDING_INK_HEIGHT := 368.0
const COLUMNS := 4
const IMPACT_SHEET := "res://assets/woodcut/hero/impact.webp"
# Each pair is a start phase and atlas index. The last step in a held pose stays
# visible until the encounter changes state; current movement/impact still comes
# from the arena and is not embedded in this rig.
const MOTION := {
	&"idle": [[0.0, 0], [0.42, 15], [0.75, 0]],
	&"strike": [[0.0, 1], [0.36, 2], [0.66, 3]],
	&"block": [[0.0, 0], [0.32, 4]],
	&"dodge": [[0.0, 5], [0.53, 4], [0.78, 15]],
	&"cast": [[0.0, 9], [0.34, 10]],
	&"release": [[0.0, 11], [0.34, 14], [0.77, 15]],
	&"reflect": [[0.0, 12], [0.67, 10]],
	&"absorb": [[0.0, 13], [0.73, 14]],
	&"hit": [[0.0, 6], [0.58, 14]],
	&"heavy_hit": [[0.0, 6], [0.24, 7], [0.67, 14], [0.88, 15]],
	&"rest": [[0.0, 14], [0.72, 15]],
	&"down": [[0.0, 6], [0.35, 7]],
}
const LENGTH := {
	&"idle": 3.4, &"strike": 0.46, &"block": 0.22, &"dodge": 0.30,
	&"cast": 0.30, &"release": 0.44, &"reflect": 0.32, &"absorb": 0.39,
	&"hit": 0.36, &"heavy_hit": 0.57, &"rest": 0.42, &"down": 0.40,
}

var pose: StringName = &"idle"
var frame_index := -1
var _time := 0.0
var _length := 3.4
var _hold := false
var _frames: Array[AtlasTexture] = []
var _impact_frames: Array[AtlasTexture] = []
var _impact_pose := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_build_frames()
	_apply_pose_frame()


func play_pose(state: StringName, duration: float = -1.0) -> void:
	var requested: StringName = state if MOTION.has(state) else &"idle"
	if requested == pose and (requested == &"idle" or (duration == 0.0 and _hold)):
		_build_frames()
		_apply_pose_frame()
		return
	pose = requested
	_time = 0.0
	_length = duration if duration > 0.0 else float(LENGTH[pose])
	_hold = duration == 0.0 or pose == &"down"
	_build_frames()
	_apply_pose_frame()


func paint_impact_cel(cel: int) -> void:
	var pose_index := HumanImpact.authored_pose(cel)
	if pose_index == _impact_pose:
		return
	if pose_index >= 0 and _impact_frames.is_empty() and ResourceLoader.exists(IMPACT_SHEET):
		var sheet := load(IMPACT_SHEET) as Texture2D
		for i in 3:
			var frame := AtlasTexture.new()
			frame.atlas = sheet
			frame.filter_clip = true
			frame.region = Rect2(Vector2(i * FRAME_SIZE.x, 0), FRAME_SIZE)
			_impact_frames.append(frame)
	_impact_pose = pose_index if not _impact_frames.is_empty() else -1
	frame_index = -1
	_apply_pose_frame()


static func box_for_stature(painted_height: float) -> Vector2:
	return FRAME_SIZE * (painted_height / STANDING_INK_HEIGHT)


func soles_y() -> float:
	return size.y * (SOLE_Y / FRAME_SIZE.y)


func palm_origin() -> Vector2:
	# Magic origin is separate from the body contact point that is used for aiming
	# enemy attacks. The sockets correspond to the registered atlas poses.
	var uv := Vector2(0.75, 0.34)
	match frame_index:
		9: uv = Vector2(0.59, 0.34)
		10: uv = Vector2(0.80, 0.22)
		11: uv = Vector2(0.88, 0.205)
		12: uv = Vector2(0.80, 0.18)
		13: uv = Vector2(0.58, 0.31)
	return position + size * uv


func _process(delta: float) -> void:
	if not is_visible_in_tree() or (_hold and _time >= _length):
		return
	_time += delta
	if _time >= _length:
		if pose == &"idle":
			_time = fposmod(_time, _length)
		elif _hold:
			_time = _length
		else:
			play_pose(&"idle")
			return
	_apply_pose_frame()


func _build_frames() -> void:
	if not _frames.is_empty():
		return
	for index in range(16):
		var frame := AtlasTexture.new()
		frame.atlas = SHEET
		frame.filter_clip = true
		frame.region = Rect2(
			Vector2(index % COLUMNS, floori(float(index) / float(COLUMNS))) * FRAME_SIZE,
			FRAME_SIZE
		)
		_frames.append(frame)


func _apply_pose_frame() -> void:
	if _impact_pose >= 0:
		texture = _impact_frames[_impact_pose]
		return
	var fraction := clampf(_time / _length, 0.0, 1.0)
	var steps: Array = MOTION[pose]
	var index: int = steps[0][1]
	for step: Array in steps:
		if fraction < float(step[0]):
			break
		index = int(step[1])
	if index != frame_index:
		frame_index = index
		texture = _frames[index]
