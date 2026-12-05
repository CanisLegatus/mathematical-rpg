class_name FieldFog
extends Sprite2D
## Exact gameplay sight and an independently feathered, animated visual mask.
## Camera pan or zoom never recalculate vision, and memory is not a light source.

const UNKNOWN := Color(0.034, 0.043, 0.055, 1.0)
const MEMORY := Color(0.039, 0.047, 0.062, 0.58)
const SEEN := Color(0.0, 0.0, 0.0, 0.0)
const TRANSITION_SECONDS := 0.16
const SOFT_MASK := preload("res://game/ui/shaders/exploration_fog.gdshader")

var _map: DungeonMap
var _image: Image # Immediate target state, separate from the visual transition.
var _transition: Image # Start opacity / target opacity / permanent unknown flag.
var _mask: ImageTexture
var _revision := -1
var _live: Dictionary = {}
# Cells whose two mask samples still differ. The timer may be finished,
# but the old sample remains in the texture until the next revision.
var _unbaked: Dictionary = {}
var _elapsed := TRANSITION_SECONDS
var _blend := 1.0
var _shader_parameters := ShaderMaterial.new()


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shader_parameters.shader = SOFT_MASK
	material = _shader_parameters


func _ready() -> void:
	set_process(false)


func synchronize(world: WorldState, tile_size: int) -> void:
	visible = world.global_map != null or world.resting_sight
	if not visible:
		_map = null
		_live.clear()
		_unbaked.clear()
		set_process(false)
		return

	var rebuilt := _map != world.map
	if not rebuilt and _revision == world.sight_revision:
		return

	var now_visible := world.visible_cells().duplicate()
	if rebuilt:
		_map = world.map
		_image = Image.create_empty(_map.size.x, _map.size.y, false, Image.FORMAT_RGBA8)
		_transition = Image.create_empty(_map.size.x, _map.size.y, false, Image.FORMAT_RGBA8)
		_image.fill(UNKNOWN)
		_transition.fill(Color.WHITE)
		for cell: Vector2i in world.explored_cells():
			if _map.contains(cell):
				_image.set_pixelv(cell, MEMORY)
				_transition.set_pixelv(cell, Color(MEMORY.a, MEMORY.a, 0.0, 1.0))
		for cell: Vector2i in now_visible:
			_image.set_pixelv(cell, SEEN)
			_transition.set_pixelv(cell, Color(0.0, 0.0, 0.0, 1.0))
		_mask = ImageTexture.create_from_image(_transition)
		texture = _mask
		_shader_parameters.set_shader_parameter("fog_mask", _mask)
		scale = Vector2.ONE * tile_size
		_unbaked.clear()
		_elapsed = TRANSITION_SECONDS
		_set_blend(1.0)
		set_process(false)
	elif _live != now_visible:
		var changed := _unbaked.duplicate()
		for cell: Vector2i in _live:
			if not now_visible.has(cell):
				_image.set_pixelv(cell, MEMORY)
				changed[cell] = true
		for cell: Vector2i in now_visible:
			if not _live.has(cell):
				_image.set_pixelv(cell, SEEN)
				changed[cell] = true

		# Rebase all differing samples, including already-settled cells.
		# Otherwise resetting the shared uniform resurrects their old shade.
		# Only a sight revision uploads the mask; a frame updates one float.
		_unbaked.clear()
		for cell: Vector2i in changed:
			var prior := _transition.get_pixelv(cell)
			var start := lerpf(prior.r, prior.g, _blend)
			var goal := _image.get_pixelv(cell).a
			_transition.set_pixelv(cell, Color(start, goal, 0.0, 1.0))
			if roundi(start * 255.0) != roundi(goal * 255.0):
				_unbaked[cell] = true
		_mask.update(_transition)
		_elapsed = 0.0
		_set_blend(0.0 if not _unbaked.is_empty() else 1.0)
		set_process(not _unbaked.is_empty())
	_live = now_visible
	_revision = world.sight_revision


func _process(delta: float) -> void:
	_elapsed = minf(_elapsed + delta, TRANSITION_SECONDS)
	_set_blend(smoothstep(0.0, TRANSITION_SECONDS, _elapsed))
	if _elapsed >= TRANSITION_SECONDS:
		# Do not forget the previous red-channel values. The next revision
		# rebases these cells at blend=1 before restarting the shared clock.
		# No extra texture upload is needed at the end of the fade.
		set_process(false)


func _set_blend(value: float) -> void:
	_blend = value
	_shader_parameters.set_shader_parameter("fade_fraction", value)


func sees(cell: Vector2i) -> bool:
	return not visible or _live.has(cell)
