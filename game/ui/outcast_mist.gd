class_name OutcastMist
extends Polygon2D
## Single visual layer below the actors. No input, collision, or fog-of-war rules.

const FOG_SHADER: Shader = preload("res://game/ui/shaders/outcast_mist.gdshader")
var _fog_material := ShaderMaterial.new()


func _ready() -> void:
	_fog_material.shader = FOG_SHADER
	material = _fog_material
	hide()


func setup(map: DungeonMap, cell_size: float) -> void:
	visible = map.biome == RoomCatalog.Biome.OUTCAST
	if not visible:
		polygon = PackedVector2Array()
		return
	var edge := Vector2(map.size) * cell_size
	polygon = PackedVector2Array([Vector2.ZERO, Vector2(edge.x, 0.0), edge, Vector2(0.0, edge.y)])
	_fog_material.set_shader_parameter(&"stairs_cell", (Vector2(map.exit) + Vector2(0.5, 0.5)) * cell_size)
	track((Vector2(map.start) + Vector2(0.5, 0.5)) * cell_size)


func track(player_world_position: Vector2) -> void:
	if visible:
		_fog_material.set_shader_parameter(&"focus_cell", player_world_position)
