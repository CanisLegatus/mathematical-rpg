class_name DungeonView
extends Control

const CELL: int = 32
const VIEWPORT_SIZE := Vector2i(384, 416)
const TILE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/wall.png"), preload("res://assets/floor.png")
]
const HERO: Texture2D = preload("res://assets/hero.png")
const FOE: Texture2D = preload("res://assets/skeleton.png")
const ELITE: Texture2D = preload("res://assets/elite.png")
const STAIRS: Texture2D = preload("res://assets/stairs.png")

var _last_map: DungeonMap
var _tiles := TileMapLayer.new()
var _actors := Node2D.new()
var _marker := Polygon2D.new()
var _stairs := Sprite2D.new()
var _hero := Sprite2D.new()
var _enemy_sprites: Array[Sprite2D] = []


func _ready() -> void:
	custom_minimum_size = Vector2(VIEWPORT_SIZE)
	mouse_filter = MOUSE_FILTER_IGNORE
	var viewport_container := SubViewportContainer.new()
	viewport_container.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(viewport_container)
	var viewport := SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport_container.add_child(viewport)
	viewport.add_child(_tiles)
	_tiles.add_child(_actors)
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(CELL, CELL)
	for source_id in range(TILE_TEXTURES.size()):
		var source := TileSetAtlasSource.new()
		source.texture = TILE_TEXTURES[source_id]
		source.texture_region_size = Vector2i(CELL, CELL)
		source.create_tile(Vector2i.ZERO)
		tile_set.add_source(source, source_id)
	_tiles.tile_set = tile_set
	_stairs.texture = STAIRS
	_actors.add_child(_stairs)
	_marker.polygon = PackedVector2Array([Vector2(-15, -15), Vector2(15, -15), Vector2(15, 15), Vector2(-15, 15)])
	_marker.color = Color(0.28, 0.62, 0.63, 0.35)
	_actors.add_child(_marker)
	_hero.texture = HERO
	_hero.modulate = Color(1.28, 1.28, 1.28)
	_actors.add_child(_hero)


func draw_state(world: WorldState) -> void:
	if _last_map != world.map:
		_rebuild(world)
	for i in range(world.enemies.size()):
		var enemy: EnemyState = world.enemies[i]
		var sprite: Sprite2D = _enemy_sprites[i]
		sprite.visible = enemy.hp > 0
		sprite.position = _tiles.map_to_local(enemy.cell)
	_hero.position = _tiles.map_to_local(world.player.cell)
	_marker.position = _hero.position
	_tiles.position = Vector2(VIEWPORT_SIZE) * 0.5 - _hero.position
	var viewport: SubViewport = _tiles.get_viewport() as SubViewport
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _rebuild(world: WorldState) -> void:
	_last_map = world.map
	_tiles.clear()
	for y in range(world.map.size.y):
		for x in range(world.map.size.x):
			var cell := Vector2i(x, y)
			if world.map.is_floor(cell):
				_tiles.set_cell(cell, 1, Vector2i.ZERO)
			elif _borders_floor(world.map, cell):
				_tiles.set_cell(cell, 0, Vector2i.ZERO)
	_stairs.position = _tiles.map_to_local(world.map.exit)
	for sprite in _enemy_sprites:
		_actors.remove_child(sprite)
		sprite.queue_free()
	_enemy_sprites.clear()
	for enemy in world.enemies:
		var sprite := Sprite2D.new()
		sprite.texture = ELITE if enemy.elite else FOE
		sprite.modulate = Color(1.32, 1.32, 1.32)
		_actors.add_child(sprite)
		_enemy_sprites.append(sprite)


func _borders_floor(map: DungeonMap, cell: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if map.is_floor(cell + Vector2i(x, y)):
				return true
	return false
