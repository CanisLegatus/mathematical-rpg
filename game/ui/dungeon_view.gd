class_name DungeonView
extends Control

signal tile_tapped(cell: Vector2i)

const CELL := 32
const MIN_VIEWPORT := Vector2(280, 416)
const HERO: Texture2D = preload("res://assets/hero.png")
const FOE: Texture2D = preload("res://assets/skeleton.png")
const ELITE: Texture2D = preload("res://assets/elite.png")
const ATLAS_COLUMNS := 8
const LIGHT_COLORS: Array[Color] = [
	Color("#f2ad53"), Color("#efbc63"), Color("#e8bf60"), Color("#398fe8")
]

var _last_map: DungeonMap
var _tiles := TileMapLayer.new()
var _actors := Node2D.new()
var _marker := Polygon2D.new()
var _goal := Line2D.new()
var _stairs := Sprite2D.new()
var _hero := Sprite2D.new()
var _enemy_sprites: Array[Sprite2D] = []
var _decorations := Node2D.new()
var _camera := ExplorationCamera.new()
var _viewport := SubViewport.new()
var _atlas: Texture2D
var _biome := -1
var _drag_fingers: Dictionary = {}
var _mouse_dragging := false
var _input_enabled := false


func _ready() -> void:
	custom_minimum_size = MIN_VIEWPORT
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	var surface := TextureRect.new()
	surface.mouse_filter = MOUSE_FILTER_IGNORE
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.stretch_mode = TextureRect.STRETCH_SCALE
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(surface)
	surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_viewport.size = Vector2i(MIN_VIEWPORT)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	surface.texture = _viewport.get_texture()
	resized.connect(_resize_surface)
	_resize_surface()
	_tiles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_viewport.add_child(_tiles)
	_viewport.add_child(_camera)
	_camera.world_tapped.connect(_world_tapped)
	_tiles.add_child(_decorations)
	_tiles.add_child(_actors)
	_actors.add_child(_stairs)
	_marker.polygon = PackedVector2Array([Vector2(-13, -13), Vector2(13, -13), Vector2(13, 13), Vector2(-13, 13)])
	_marker.color = Color(0.28, 0.62, 0.63, 0.24)
	_actors.add_child(_marker)
	_goal.width = 2.0
	_goal.default_color = Color("#eed28bb0")
	_goal.points = PackedVector2Array([Vector2(-12, -12), Vector2(12, -12), Vector2(12, 12), Vector2(-12, 12)])
	_goal.closed = true
	_goal.hide()
	_actors.add_child(_goal)
	_hero.texture = HERO
	_hero.modulate = Color(1.25, 1.25, 1.25)
	_actors.add_child(_hero)
	set_process_input(false)


func _resize_surface() -> void:
	_viewport.size = Vector2i(Vector2(2, 2).max(size.round()))


func set_input_enabled(enabled: bool) -> void:
	if _input_enabled == enabled:
		return
	_input_enabled = enabled
	if not enabled:
		_drag_fingers.clear()
		_mouse_dragging = false
		_camera.cancel_pointer()
	set_process_input(enabled)


func mark_destination(cell: Vector2i) -> void:
	_goal.visible = cell != ExplorationMap.INVALID
	if _goal.visible:
		_goal.position = _tiles.map_to_local(cell)


func draw_state(world: WorldState, biome: int = 0) -> void:
	var rebuilt := _last_map != world.map or _biome != biome
	if _biome != biome:
		_set_tileset(biome)
	if rebuilt:
		_rebuild(world)
	for i in range(world.enemies.size()):
		var enemy: EnemyState = world.enemies[i]
		var sprite: Sprite2D = _enemy_sprites[i]
		sprite.visible = enemy.hp > 0
		sprite.position = _tiles.map_to_local(enemy.cell)
	_hero.position = _tiles.map_to_local(world.player.cell)
	_marker.position = _hero.position
	if rebuilt:
		_camera.reset_to(_hero.position, Rect2(Vector2.ZERO, Vector2(world.map.size * CELL)))
	else:
		_camera.track_player(_hero.position)


func _set_tileset(biome: int) -> void:
	_biome = biome
	_atlas = load("res://assets/biomes/%s.png" % ExplorationMap.KEYS[biome]) as Texture2D
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(CELL, CELL)
	if _atlas != null:
		var source := TileSetAtlasSource.new()
		source.texture = _atlas
		source.texture_region_size = Vector2i(CELL, CELL)
		for x in range(ATLAS_COLUMNS):
			source.create_tile(Vector2i(x, 0))
		tile_set.add_source(source, 0)
		_stairs.texture = _tile_texture(5)
	else:
		# Keeps old builds/source checkouts readable if an atlas is missing.
		for file in ["wall", "floor"]:
			var source := TileSetAtlasSource.new()
			source.texture = load("res://assets/%s.png" % file) as Texture2D
			source.texture_region_size = Vector2i(CELL, CELL)
			source.create_tile(Vector2i.ZERO)
			tile_set.add_source(source)
		_stairs.texture = preload("res://assets/stairs.png")
	_tiles.tile_set = tile_set


func _tile_texture(column: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = _atlas
	texture.region = Rect2(column * CELL, 0, CELL, CELL)
	texture.filter_clip = true
	return texture


func _rebuild(world: WorldState) -> void:
	_last_map = world.map
	_tiles.clear()
	for node in _decorations.get_children():
		_decorations.remove_child(node)
		node.queue_free()
	var props: Array[AtlasTexture] = []
	if _atlas != null:
		props.assign([_tile_texture(6), _tile_texture(7)])
	var glow := _make_glow(LIGHT_COLORS[_biome])
	for y in range(world.map.size.y):
		for x in range(world.map.size.x):
			var cell := Vector2i(x, y)
			var variation := posmod(hash(Vector3i(x, y, _biome)), 71)
			var floor := world.map.is_floor(cell)
			if not floor and not _borders_floor(world.map, cell):
				continue
			if _atlas == null:
				_tiles.set_cell(cell, 1 if floor else 0, Vector2i.ZERO)
				continue
			var column := (2 if variation < 37 else 3 if variation < 56 else 4) if floor else (0 if variation < 49 else 1)
			_tiles.set_cell(cell, 0, Vector2i(column, 0))
			if not floor and variation <= 8:
				if variation < 6:
					var light := Sprite2D.new()
					light.texture = glow
					light.position = _tiles.map_to_local(cell)
					_decorations.add_child(light)
				var prop := Sprite2D.new()
				prop.texture = props[0 if variation < 6 else 1]
				prop.position = _tiles.map_to_local(cell)
				_decorations.add_child(prop)
	_stairs.position = _tiles.map_to_local(world.map.exit)
	_goal.hide()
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


func _make_glow(hue: Color) -> GradientTexture2D:
	var glow := GradientTexture2D.new()
	glow.width = 108
	glow.height = 108
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	var stops := Gradient.new()
	stops.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
	stops.colors = PackedColorArray([
		Color(hue, 0.24), Color(hue, 0.10), Color(hue, 0.0),
	])
	glow.gradient = stops
	return glow


func _borders_floor(map: DungeonMap, cell: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if map.is_floor(cell + Vector2i(x, y)):
				return true
	return false


func _world_tapped(pixel: Vector2) -> void:
	# A release outside the viewport is never treated as another tile tap.
	if _input_enabled and _last_map != null:
		tile_tapped.emit(_tiles.local_to_map(_tiles.to_local(pixel)))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse or event is InputEventGesture):
		return
	var pointer := make_input_local(event)
	var pixel: Vector2 = pointer.position
	var inside := Rect2(Vector2.ZERO, size).has_point(pixel)
	if event is InputEventScreenTouch:
		if event.pressed:
			if not inside and _drag_fingers.is_empty():
				return
			_drag_fingers[event.index] = true
		elif not _drag_fingers.has(event.index):
			return
		else:
			_drag_fingers.erase(event.index)
			if not inside:
				# Preserve multi-finger ownership, but disallow an outside tap.
				pointer.canceled = true
	elif event is InputEventScreenDrag:
		if not _drag_fingers.has(event.index):
			return
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				if not inside:
					return
				_mouse_dragging = true
			elif not _mouse_dragging:
				return
			else:
				_mouse_dragging = false
				if not inside:
					pointer.canceled = true
		elif not inside:
			return
	elif event is InputEventMouseMotion:
		if not _mouse_dragging:
			return
	elif not inside:
		return
	if _camera.handle_pointer(pointer, pixel * Vector2(_viewport.size) / size):
		get_viewport().set_input_as_handled()
