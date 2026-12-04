class_name FieldFog
extends Sprite2D
## A single tile-resolution mask in world space. Camera movement and zoom
## never recalculate vision, and memory is not a light source.

const UNKNOWN := Color(0.034, 0.043, 0.055, 1.0)
const MEMORY := Color(0.025, 0.037, 0.058, 0.73)
const SEEN := Color(0.0, 0.0, 0.0, 0.0)

var _map: DungeonMap
var _image: Image
var _mask: ImageTexture
var _revision := -1
var _live: Dictionary = {}


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func synchronize(world: WorldState, tile_size: int) -> void:
	visible = world.global_map != null
	if not visible:
		_map = null
		_live.clear()
		return
	var rebuilt := _map != world.map
	if not rebuilt and _revision == world.sight_revision:
		return
	if rebuilt:
		_map = world.map
		_image = Image.create_empty(_map.size.x, _map.size.y, false, Image.FORMAT_RGBA8)
		_image.fill(UNKNOWN)
		for cell: Vector2i in world.explored_cells():
			if _map.contains(cell):
				_image.set_pixelv(cell, MEMORY)
		_mask = ImageTexture.create_from_image(_image)
		texture = _mask
		scale = Vector2.ONE * tile_size
	else:
		for cell: Vector2i in _live:
			_image.set_pixelv(cell, MEMORY)
	_live = world.visible_cells().duplicate()
	for cell: Vector2i in _live:
		_image.set_pixelv(cell, SEEN)
	_mask.update(_image)
	_revision = world.sight_revision


func sees(cell: Vector2i) -> bool:
	return not visible or _live.has(cell)
