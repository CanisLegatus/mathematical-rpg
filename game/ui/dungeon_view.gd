class_name DungeonView
extends Control

signal tile_tapped(cell: Vector2i)

const CELL := 32
const MIN_VIEWPORT := Vector2(280, 416)
const HERO: Texture2D = preload("res://assets/hero.png")
const FOE: Texture2D = preload("res://assets/skeleton.png")
const ELITE: Texture2D = preload("res://assets/elite.png")
const ART_CELL := 128
const ART_SCALE := float(CELL) / ART_CELL
const RASTER := 2.0
const STEP_SECONDS := 0.127
const LIGHT_COLORS: Array[Color] = [
	Color("#f2ad53"), Color("#efbc63"), Color("#e8bf60"), Color("#398fe8"), Color("#41bbeb")
]

const SPACE_TONES: Array[Color] = [
	Color("#44c6ff"), Color("#ff754e"), Color("#ffcc60"), Color("#8696ff"),
	Color("#ff634e"), Color("#faab49"), Color("#ff575e"), Color("#52dcff"),
	Color("#ffbb53"), Color("#54d6ee"), Color("#ff9d67"), Color("#bc68ff"),
	Color("#927aff"), Color("#f65b6c"), Color("#52f0cc"), Color("#c1dcff")
]

var _last_map: DungeonMap
var _tiles := TileMapLayer.new()
var _motifs := TileMapLayer.new()
var _deck_marks := Node2D.new()
var _accent: Texture2D
var _edges := FieldEdges.new()
var _actors := Node2D.new()
var _marker := Polygon2D.new()
var _goal := Line2D.new()
var _stairs := Sprite2D.new()
var _hero := Sprite2D.new()
var _enemy_sprites: Array[Sprite2D] = []
var _decorations := Node2D.new()
var _objects := Node2D.new()
var _camera := ExplorationCamera.new()
var _viewport := SubViewport.new()
var _atlas: Texture2D
var _features: Texture2D
var _field_art: Texture2D
var _base_texture_cell := ART_CELL
var _targets: Dictionary[Sprite2D, Vector2] = {}
var _motions: Dictionary[Sprite2D, Tween] = {}
var _frames: Array[SpriteFrames] = []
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
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(surface)
	surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_viewport.size = Vector2i(MIN_VIEWPORT * RASTER)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	surface.texture = _viewport.get_texture()
	resized.connect(_resize_surface)
	_resize_surface()
	for layer in [_tiles, _motifs]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_decorations.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_objects.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_actors.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport.add_child(_tiles)
	_viewport.add_child(_motifs)
	_deck_marks.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport.add_child(_deck_marks)
	_viewport.add_child(_edges)
	_viewport.add_child(_decorations)
	_viewport.add_child(_objects)
	_viewport.add_child(_actors)
	_viewport.add_child(_camera)
	_camera.set_raster_scale(RASTER)
	_camera.world_tapped.connect(_world_tapped)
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
	_field_art = _load_art("res://assets/rooms/field_actors.png")
	_hero.texture = _region(_field_art, 0, 0, ART_CELL) if _field_art != null else HERO
	if _field_art != null:
		_hero.scale = Vector2.ONE * ART_SCALE
	_hero.modulate = Color.WHITE
	_actors.add_child(_hero)
	set_process_input(false)


func _resize_surface() -> void:
	_viewport.size = Vector2i(Vector2(2, 2).max((size * RASTER).round()))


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
		_goal.position = _tile_position(cell)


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
		_move_sprite(sprite, _tile_position(enemy.cell), rebuilt)
	var target := _tile_position(world.player.cell)
	_move_sprite(_hero, target, rebuilt)
	if rebuilt:
		_marker.position = target
		_camera.reset_to(target, Rect2(Vector2.ZERO, Vector2(world.map.size * CELL)))
	else:
		_camera.track_player(target)


func focus_on(cell: Vector2i) -> void:
	var target := _tile_position(cell)
	_move_sprite(_hero, target, true)
	_marker.position = target
	_camera.reset_to(target, Rect2(Vector2.ZERO, Vector2(_last_map.size * CELL)))


func _process(_delta: float) -> void:
	_marker.position = _hero.position


func _move_sprite(sprite: Sprite2D, target: Vector2, snap: bool) -> void:
	if not snap and _targets.get(sprite, Vector2.INF) == target:
		return
	_targets[sprite] = target
	var previous: Tween = _motions.get(sprite)
	if previous != null:
		previous.kill()
		_motions.erase(sprite)
	if snap:
		sprite.position = target
		return
	var motion := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motions[sprite] = motion
	motion.tween_property(sprite, "position", target, STEP_SECONDS)
	motion.finished.connect(func() -> void: _motions.erase(sprite))


func _tile_position(cell: Vector2i) -> Vector2:
	return _tiles.to_global(_tiles.map_to_local(cell))


func _load_art(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _set_tileset(biome: int) -> void:
	_biome = biome
	var key: String = ExplorationMap.KEYS[biome]
	_atlas = _load_art("res://assets/rooms/%s-base.png" % key)
	var base_frames := _atlas != null
	_base_texture_cell = ART_CELL if base_frames else CELL
	if not base_frames:
		_atlas = load("res://assets/biomes/%s.png" % key) as Texture2D
	_features = _load_art("res://assets/rooms/%s-features.png" % key)
	_accent = _load_art("res://assets/rooms/%s.png" % key)

	_tiles.scale = Vector2.ONE * (float(CELL) / _base_texture_cell)
	var base := TileSet.new()
	base.tile_size = Vector2i.ONE * _base_texture_cell
	var base_source := TileSetAtlasSource.new()
	base_source.texture = _atlas
	base_source.texture_region_size = base.tile_size
	base_source.use_texture_padding = true
	for x in range(5):
		base_source.create_tile(Vector2i(x, 0))
	if biome == RoomCatalog.Biome.SPACEX and base_frames:
		for y in range(1, 3):
			for x in range(6):
				base_source.create_tile(Vector2i(x, y))
	base.add_source(base_source, 0)
	_tiles.tile_set = base

	_motifs.scale = Vector2.ONE * ART_SCALE
	_motifs.tile_set = null
	if _accent != null:
		var overlay := TileSet.new()
		overlay.tile_size = Vector2i.ONE * ART_CELL
		var overlays := TileSetAtlasSource.new()
		overlays.texture = _accent
		overlays.texture_region_size = overlay.tile_size
		overlays.use_texture_padding = true
		for i in range(16):
			var at := Vector2i(i % 4, i / 4)
			overlays.create_tile(at)
			overlays.get_tile_data(at, 0).modulate.a = 0.61 if biome == RoomCatalog.Biome.SPACEX else 0.84
		overlay.add_source(overlays, 0)
		_motifs.tile_set = overlay

	_stairs.texture = _region(_atlas, 5, 0, _base_texture_cell)
	_stairs.scale = _tiles.scale
	_frames.clear()
	for col in [6, 7]:
		var bank := SpriteFrames.new()
		bank.set_animation_speed(&"default", 9.0 if col == 6 else 5.0)
		for y in range(4 if base_frames else 1):
			bank.add_frame(&"default", _region(_atlas, col, y, _base_texture_cell))
		_frames.append(bank)


func _region(atlas: Texture2D, col: int, row: int, square: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = Rect2(col * square, row * square, square, square)
	texture.filter_clip = true
	return texture


func _rebuild(world: WorldState) -> void:
	_last_map = world.map
	_tiles.clear()
	_motifs.clear()
	for layer in [_deck_marks, _decorations, _objects]:
		for node in layer.get_children():
			layer.remove_child(node)
			node.queue_free()
	for motion in _motions.values():
		motion.kill()
	_targets.clear()
	_motions.clear()
	var map := world.map
	_edges.setup(map, CELL, Color("#12101b"))
	var glow := _make_glow(LIGHT_COLORS[_biome])
	var large_marks: Dictionary[int, bool] = {}
	if map.biome == RoomCatalog.Biome.SPACEX and _accent != null:
		for object in map.objects:
			var width: int = {0: 8, 12: 4, 15: 6}.get(object.kind, 0)
			if width > 0 and _place_deck_mark(map, object, width):
				large_marks[object.room_index] = true
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			var variation := posmod(hash(Vector3i(x, y, _biome)), 71)
			var floor := map.is_surface(cell)
			if not floor and not _borders_floor(map, cell):
				continue
			var column := (2 if variation < 53 else 3 if variation < 66 else 4) if floor else _wall_style(map, cell)
			var treatment := 0 if floor or column == 1 else _straight_wall_orientation(map, cell)
			var coords := Vector2i(column, 0)
			if floor and map.biome == RoomCatalog.Biome.SPACEX and _base_texture_cell == ART_CELL:
				coords = _space_floor_tile(map, cell, variation, coords)
			_tiles.set_cell(cell, 0, coords, treatment)
			if floor and map.room_floor_motifs.has(cell) and _motifs.tile_set != null \
					and not large_marks.has(map.room_index_at.get(cell, -1)):
				var profile := map.room_floor_motifs[cell]
				_motifs.set_cell(cell, 0, Vector2i(profile % 4, profile / 4))
			if not floor and variation <= 6:
				_place_furnishing(cell, variation, glow)

	var glow_bank: Dictionary[int, GradientTexture2D] = {}
	for object in map.objects:
		if map.biome == RoomCatalog.Biome.SPACEX and not glow_bank.has(object.kind):
			glow_bank[object.kind] = _make_glow(SPACE_TONES[object.kind])
		_place_object(object, glow_bank.get(object.kind, glow))
	_stairs.position = _tile_position(map.exit)
	_goal.hide()
	for sprite in _enemy_sprites:
		_actors.remove_child(sprite)
		sprite.queue_free()
	_enemy_sprites.clear()
	for enemy in world.enemies:
		var sprite := Sprite2D.new()
		if _field_art != null:
			sprite.texture = _region(_field_art, 2 if enemy.elite else 1, 0, ART_CELL)
			sprite.scale = Vector2.ONE * ART_SCALE
		else:
			sprite.texture = ELITE if enemy.elite else FOE
		_actors.add_child(sprite)
		_enemy_sprites.append(sprite)


func _place_deck_mark(map: DungeonMap, target: FieldObject, width: int) -> bool:
	# A landing target or alignment stencil fits across several adjoining floor
	# tiles. Shrink if the room outline cuts into its proposed footprint.
	var center := target.footprint.position + Vector2i.ONE
	for span in range(width, 3, -2):
		var origin := center - Vector2i.ONE * (span >> 1)
		var fits := true
		for y in range(origin.y, origin.y + span):
			for x in range(origin.x, origin.x + span):
				if map.room_index_at.get(Vector2i(x, y), -1) != target.room_index:
					fits = false
					break
			if not fits:
				break
		if not fits:
			continue
		var mark := Sprite2D.new()
		@warning_ignore("integer_division")
		mark.texture = _region(_accent, target.kind % 4, target.kind / 4, ART_CELL)
		mark.position = Vector2(center) * CELL
		mark.scale = Vector2.ONE * (ART_SCALE * span)
		mark.modulate.a = 0.46
		_deck_marks.add_child(mark)
		return true
	return false


func _space_floor_tile(map: DungeonMap, cell: Vector2i, variation: int, fallback: Vector2i) -> Vector2i:
	var kind := int(map.room_at.get(cell, -1))
	var material := -1
	match kind:
		0, 1, 2: material = 0 # Landing apron and carbon-ceramic hardware
		4, 5, 6, 7, 8, 13: material = 1 # Assembly, charging, robotics and media
		9, 10: material = 2 # Below-ground transit
		14, 15: material = 3 # Laboratories
	if material < 0:
		return fallback
	var variant := 0 if variation < 41 else 1 if variation < 64 else 2
	return Vector2i((material % 2) * 3 + variant, 1 + (material >> 1))


func _wall_style(map: DungeonMap, cell: Vector2i) -> int:
	# Continue a straight border until it turns or ends; accents go at
	# corners and door transitions rather than interrupting the line randomly.
	var n := map.is_surface(cell + Vector2i.UP)
	var s := map.is_surface(cell + Vector2i.DOWN)
	var w := map.is_surface(cell + Vector2i.LEFT)
	var e := map.is_surface(cell + Vector2i.RIGHT)
	return 1 if (n or s) and (w or e) else 0


func _straight_wall_orientation(map: DungeonMap, cell: Vector2i) -> int:
	# Continue the slab coursing around a vertical span instead of stamping
	# the same horizontally scored wall on every side of the room.
	if (map.is_surface(cell + Vector2i.LEFT) or map.is_surface(cell + Vector2i.RIGHT)) 			and not map.is_surface(cell + Vector2i.UP) and not map.is_surface(cell + Vector2i.DOWN):
		return TileSetAtlasSource.TRANSFORM_TRANSPOSE | TileSetAtlasSource.TRANSFORM_FLIP_H
	return 0


func _place_furnishing(cell: Vector2i, variant: int, glow: GradientTexture2D) -> void:
	var decoration := AnimatedSprite2D.new()
	var is_light := variant < 5
	var at := _tile_position(cell)
	if is_light:
		var light := Sprite2D.new()
		light.texture = glow
		light.position = at
		_decorations.add_child(light)
		decoration.frame_changed.connect(_pulse_light.bind(decoration, light))
	decoration.sprite_frames = _frames[0 if is_light else 1]
	decoration.position = at
	decoration.scale = _tiles.scale
	_decorations.add_child(decoration)
	decoration.play()
	decoration.set_frame_and_progress(variant % decoration.sprite_frames.get_frame_count(&"default"), float((cell.x + cell.y) % 7) / 7.0)


func object_texture(object: FieldObject) -> Texture2D:
	if _features == null:
		return null
	@warning_ignore("integer_division")
	return _region(_features, object.kind % 4, object.kind / 4, ART_CELL * 2)


func _place_object(object: FieldObject, glow: GradientTexture2D) -> void:
	var art := object_texture(object)
	if art == null:
		return
	var footprint := object.footprint.size
	var center := _tile_position(object.footprint.position) + (Vector2(footprint) - Vector2.ONE) * (CELL * 0.5)
	var light := Sprite2D.new()
	light.texture = glow
	light.position = center
	light.scale = Vector2.ONE * 1.35
	_objects.add_child(light)
	var prop := Sprite2D.new()
	prop.texture = art
	prop.position = center
	prop.scale = Vector2(footprint) * (ART_SCALE * 0.5)
	_objects.add_child(prop)


func _pulse_light(prop: AnimatedSprite2D, glow: Sprite2D) -> void:
	const LEVELS: Array[float] = [0.79, 1.0, 0.89, 0.96]
	glow.modulate.a = LEVELS[prop.frame % LEVELS.size()]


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
			if map.is_surface(cell + Vector2i(x, y)):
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
