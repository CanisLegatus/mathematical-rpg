class_name DungeonView
extends Control

signal tile_tapped(cell: Vector2i)
signal camera_manipulated
signal door_strike_finished
signal body_impact_landed(event: Dictionary)

const CELL := 32
const MIN_VIEWPORT := Vector2(280, 416)
const HERO: Texture2D = preload("res://assets/hero.png")
const WOODCUT_HERO := "res://assets/woodcut/hero/field_"
const WOODCUT_SKELETON := "res://assets/woodcut/skeleton/field"
const WOODCUT_MENTOR := "res://assets/woodcut/professor/mentor_field.png"
const FOE: Texture2D = preload("res://assets/skeleton.png")
const ELITE: Texture2D = preload("res://assets/elite.png")
const DISTRICT_MATERIALS := {
	"military": ["starter", Color("#ffffff")],
	"market": ["lumber", Color("#d3ba97")],
	"homes": ["beaver", Color("#d3bdac")],
	"waste": ["outcast", Color("#ad9582")],
	"ruins": ["starter", Color("#a7a48a")],
	"catacombs": ["salt", Color("#94aaa6")],
	"crypt": ["salt", Color("#b2a1b4")],
	"library": ["archive", Color("#d7c6a2")],
	"convoy": ["lumber", Color("#baa99a")],
	"cistern": ["copper", Color("#9eadae")],
	"road": ["starter", Color("#b8af98")],
	"pasture": ["outcast", Color("#93a087")],
}
const DISTRICT_SOURCE := 30

const ART_CELL := 128
const ART_SCALE := float(CELL) / ART_CELL
const RASTER := 2.0
const MEDKIT_ART: Texture2D = preload("res://assets/rooms/field-medkit.png")
const PORTRAIT_ZOOM := 1.28
const LANDSCAPE_ZOOM := 1.60
const RAM_RECOIL_SECONDS := 0.27
const RAM_RECOIL_PIXELS := 11.0
const RAM_IMPACT_SHADER: Shader = preload("res://game/ui/ram_impact.gdshader")
const STEP_SECONDS := 0.127
const LIGHT_COLORS: Array[Color] = [
	Color("#f2ad53"), Color("#efbc63"), Color("#e8bf60"), Color("#398fe8"), Color("#41bbeb"), Color("#e6aa56"), Color("#ffce88"), Color("#a3d8bd")
]

const SPACE_TONES: Array[Color] = [
	Color("#44c6ff"), Color("#ff754e"), Color("#ffcc60"), Color("#8696ff"),
	Color("#ff634e"), Color("#faab49"), Color("#ff575e"), Color("#52dcff"),
	Color("#ffbb53"), Color("#54d6ee"), Color("#ff9d67"), Color("#bc68ff"),
	Color("#927aff"), Color("#f65b6c"), Color("#52f0cc"), Color("#c1dcff")
]

var _last_map: DungeonMap
var _fog := FieldFog.new()
var _reveal_at_impact: WorldState
var _tiles := TileMapLayer.new()
var _motifs := TileMapLayer.new()
var _home_floor := MentorHomeFloor.new()
var _shop_markings := OutpostShopMarkings.new()
var _home_text := Label.new()
var _room_markings := RoomMarkings.new()
var _has_wall_caps := false
var _accent: Texture2D
var _edges := FieldEdges.new()
var _actors := Node2D.new()
var _combat_routes := FieldEncounterRoutes.new()
var _npc_battle_fx := NpcBattleFx.new()
var _npc_approach_fx := NpcApproachFx.new()
var _body_impact_fx := FieldBodyImpact.new()
var _field_casting_impact := false
var _npc_stride_targets: Dictionary[Sprite2D, Vector2i] = {}
var _last_npc_battle: NpcBattle
var _last_npc_exchange: Array = []
var _npc_camera_bias := Vector2.ZERO
var _field_approach: Tween
var _gates := Node2D.new()
var _door_layer := Node2D.new()
var _kick_time := 0.0
var _kick_dir := Vector2.ZERO
var _field_surface := TextureRect.new()
var _ram_lens := ShaderMaterial.new()
var _door_sprites: Dictionary[Vector2i, DungeonDoorView] = {}
var _marker := Polygon2D.new()
var _goal := Line2D.new()
var _stairs := Sprite2D.new()
var _hero := Sprite2D.new()
var _hero_rest_scale := Vector2.ONE
var _hero_frames: Array[Texture2D] = []
var _shield_frames: Array[Texture2D] = []
var _walking_phase := 0.0
var _last_hero_visual := Vector2.ZERO
var _enemy_sprites: Array[Sprite2D] = []
var _sprite_by_foe: Dictionary[EnemyState, Sprite2D] = {}
var _drawn_field_paths: Dictionary[EnemyState, Array] = {}
var _drawn_mentor_path: Array[Vector2i] = []
var _decorations := Node2D.new()
var _objects := Node2D.new()
var _medkit_layer := Node2D.new()
var _medkit_sprites: Dictionary[Vector2i, Sprite2D] = {}
var _ambient_objects := Node2D.new()
var _residents := Node2D.new()
var _mentor_approaching := false
var _field_friendly_sprites: Dictionary[EnemyState, Sprite2D] = {}
var _mist := OutcastMist.new()
var _camera := ExplorationCamera.new()
var _inventory_camera := false
var _inventory_start_zoom := Vector2.ONE
var _inventory_start_offset := Vector2.ZERO
var _inventory_lens: Tween
var _viewport := SubViewport.new()
var _atlas: Texture2D
var _features: Texture2D
var _field_art: Texture2D
var _base_texture_cell := ART_CELL
var _targets: Dictionary[Sprite2D, Vector2] = {}
var _motions: Dictionary[Sprite2D, Tween] = {}
var _hero_route_rendering := false
var _fixture_art: Array[Texture2D] = []
var _biome := -1
var _drag_fingers: Dictionary = {}
var _mouse_dragging := false
var pointer_exclusions: Array[Control] = []
var _input_enabled := false


func _ready() -> void:
	custom_minimum_size = MIN_VIEWPORT
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	_field_surface.mouse_filter = MOUSE_FILTER_IGNORE
	_field_surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_field_surface.stretch_mode = TextureRect.STRETCH_SCALE
	_field_surface.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_field_surface)
	_field_surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_viewport.size = Vector2i(MIN_VIEWPORT * RASTER)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_field_surface.texture = _viewport.get_texture()
	_ram_lens.shader = RAM_IMPACT_SHADER
	resized.connect(_resize_surface)
	for layer in [_tiles, _motifs]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_decorations.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_objects.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_actors.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport.add_child(_tiles)
	_viewport.add_child(_home_floor)
	_viewport.add_child(_shop_markings)
	_viewport.add_child(_motifs)
	_viewport.add_child(_room_markings)
	_viewport.add_child(_edges)
	_viewport.add_child(_decorations)
	_viewport.add_child(_objects)
	_viewport.add_child(_medkit_layer)
	_viewport.add_child(_ambient_objects)
	_viewport.add_child(_residents)
	_home_text.hide()
	_home_text.add_theme_font_size_override("font_size", 9)
	_home_text.add_theme_color_override("font_color", Color("#f9e3b2"))
	_home_text.add_theme_color_override("font_outline_color", Color("#20150f"))
	_home_text.add_theme_constant_override("outline_size", 4)
	_viewport.add_child(_home_text)
	_viewport.add_child(_mist)
	_viewport.add_child(_door_layer)
	_viewport.add_child(_combat_routes)
	_viewport.add_child(_npc_approach_fx)
	_viewport.add_child(_actors)
	_viewport.add_child(_npc_battle_fx)
	_viewport.add_child(_body_impact_fx)
	_viewport.add_child(_fog)
	_viewport.add_child(_camera)
	_camera.set_raster_scale(RASTER)
	_resize_surface()
	_camera.world_tapped.connect(_world_tapped)
	_camera.manipulated.connect(func() -> void: camera_manipulated.emit())
	_actors.add_child(_stairs)
	_actors.add_child(_gates)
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
	var chosen_hero := _load_art(WOODCUT_HERO + "idle.png")
	if chosen_hero != null:
		_hero_frames = _walk_frames(chosen_hero, WOODCUT_HERO + "walk_1.png", WOODCUT_HERO + "walk_2.png")
		var passing := _load_art(WOODCUT_HERO + "walk_passing.png")
		_hero_frames.append(passing if passing != null else chosen_hero)
		_hero.texture = chosen_hero
		_hero.scale = Vector2.ONE * float(CELL) / chosen_hero.get_width()
	var chosen_shield := _load_art(WOODCUT_SKELETON + ".webp")
	if chosen_shield != null:
		_shield_frames = _walk_frames(chosen_shield, WOODCUT_SKELETON + "_walk_1.webp", WOODCUT_SKELETON + "_walk_2.webp")
		var passing := _load_art(WOODCUT_SKELETON + "_pass.webp")
		_shield_frames.append(passing if passing != null else chosen_shield)
	_hero_rest_scale = _hero.scale
	_hero.modulate = Color.WHITE
	_actors.add_child(_hero)
	set_process_input(false)


func _resize_surface() -> void:
	_viewport.size = Vector2i(Vector2(2, 2).max((size * RASTER).round()))
	if _camera.is_inside_tree() and size.x > 0.0 and size.y > 0.0:
		_camera.set_default_zoom(PORTRAIT_ZOOM if size.y >= size.x else LANDSCAPE_ZOOM)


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


func draw_state(world: WorldState, biome: int = 0, striker_origin := ExplorationMap.INVALID) -> void:
	var rebuilt := _last_map != world.map or _biome != biome
	if _biome != biome:
		_set_tileset(biome)
	if rebuilt:
		_rebuild(world)
	if rebuilt or striker_origin == ExplorationMap.INVALID:
		_reveal_at_impact = null
		_refresh_visibility(world, rebuilt)
	else:
		_reveal_at_impact = world
	for cell: Vector2i in _door_sprites:
		var door := world.map.door_at(cell)
		if door == null:
			continue
		if _fog.sees(cell):
			var hero_strike := cell == world.player.cell and striker_origin != ExplorationMap.INVALID
			var strike := Vector2(cell - striker_origin) if hero_strike else Vector2(door.foe_break_direction)
			_door_sprites[cell].sync(door, true, strike, hero_strike)
		door.foe_break_direction = Vector2i.ZERO
	var target := _tile_position(world.player.cell)
	if rebuilt:
		_hero_route_rendering = false
	if not _hero_route_rendering:
		_move_sprite(_hero, target, rebuilt)
	if rebuilt:
		_marker.position = target
		_camera.reset_to(target, Rect2(Vector2.ZERO, Vector2(world.map.size * CELL)))


func _refresh_visibility(world: WorldState, rebuilt := false) -> void:
	_fog.synchronize(world, CELL)
	_sync_enemy_sprites(world)
	_refresh_medkits(world.map, rebuilt)
	for i in range(world.enemies.size()):
		var enemy: EnemyState = world.enemies[i]
		var sprite: Sprite2D = _enemy_sprites[i]
		if not enemy.outpost_role.is_empty():
			sprite.modulate = Color.WHITE if enemy.neutral else Color("#ffc9bf")
		var spotted := enemy.hp > 0 and _body_visible(enemy, enemy.cell)
		var fresh_path := not is_same(_drawn_field_paths.get(enemy), enemy.field_step_path)
		if fresh_path:
			_drawn_field_paths[enemy] = enemy.field_step_path
		var target := _enemy_tile_position(enemy, enemy.cell)
		if _npc_stride_targets.has(sprite):
			if enemy.hp > 0 and _npc_stride_targets[sprite] == enemy.cell:
				continue # Reinforcement stride controls its own per-cell visibility.
			_stop_npc_stride(sprite, false)
		var step_animation := not rebuilt and fresh_path and enemy.hp > 0 and enemy.field_step_path.size() > 1
		if step_animation and enemy.field_step_path.back() == enemy.cell:
			_move_enemy_on_path(sprite, enemy.field_step_origin, enemy.field_step_path, enemy)
		elif rebuilt or fresh_path or enemy.hp <= 0 or _targets.get(sprite, target) != target or not _motions.has(sprite):
			if spotted:
				_move_sprite(sprite, target, rebuilt or not sprite.visible)
			elif _motions.has(sprite):
				_move_sprite(sprite, target, true)
			sprite.visible = spotted
	_sync_mentor_step(world.map, rebuilt)
	_update_mentor_activity(world.map)
	for resident in _residents.get_children():
		if not _npc_stride_targets.has(resident) and resident.name != &"ProfessorZhulben":
			resident.visible = _fog.sees(resident.get_meta(&"cell"))
	for effect in _ambient_objects.get_children():
		var seen := false
		var area: Rect2i = effect.get_meta(&"footprint")
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				seen = seen or _fog.sees(Vector2i(x, y))
		effect.visible = seen
	_refresh_npc_battle(world, rebuilt)
	_draw_charge_warnings(world)


func _sync_mentor_step(map: DungeonMap, rebuilt: bool) -> void:
	var mentor := _residents.get_node_or_null("ProfessorZhulben") as Sprite2D
	if mentor == null:
		return
	mentor.modulate = Color("#ffc9bf") if map.mentor_hostile else Color.WHITE
	if map.mentor_battle_hp == 0:
		_stop_npc_stride(mentor, false)
		_move_sprite(mentor, mentor.position, true)
		mentor.hide()
		return
	if _mentor_approaching or _npc_stride_targets.has(mentor):
		return
	var current := map.mentor_cell
	var fresh := not is_same(_drawn_mentor_path, map.mentor_step_path)
	var moved: bool = mentor.get_meta(&"cell") != current
	mentor.set_meta(&"cell", current)
	_drawn_mentor_path = map.mentor_step_path
	var in_clash := map.npc_battle != null and map.npc_battle.locks_mentor(current)
	if fresh and moved and not rebuilt and not in_clash and not map.mentor_step_path.is_empty():
		_move_enemy_on_path(mentor, map.mentor_step_origin, map.mentor_step_path)
	elif moved or rebuilt or not _motions.has(mentor):
		_move_sprite(mentor, _tile_position(current), rebuilt or in_clash or not mentor.visible)
		mentor.visible = _fog.sees(current)


func _update_mentor_activity(map: DungeonMap) -> void:
	var mentor := _residents.get_node_or_null("ProfessorZhulben") as Sprite2D
	var ready := mentor != null and mentor.visible and not _mentor_approaching \
		and map.mentor_battle_hp != 0 and not _motions.has(mentor) \
		and (map.npc_battle == null or not map.npc_battle.locks_mentor(map.mentor_cell)) \
		and FieldObject.HOME_ACTIVITIES.has(map.mentor_home_activity)
	_home_text.visible = ready
	if ready:
		_home_text.text = FieldObject.HOME_ACTIVITIES[map.mentor_home_activity]
		_home_text.reset_size()
		_home_text.position = mentor.position - Vector2(_home_text.size.x * 0.5, 28)


func _refresh_npc_battle(world: WorldState, rebuilt: bool) -> void:
	var battle := world.map.npc_battle
	if battle == null:
		if _last_npc_battle != null:
			_npc_battle_fx.clear()
		_last_npc_battle = null
		_last_npc_exchange = []
		return

	var markers: Array[Vector2] = []
	if battle.is_active():
		# One crossed-swords badge marks the nearby visible clash. An unseen
		# combatant can never change the placement of that badge.
		for friendly: BattleAlly in battle.allies:
			if friendly.hp <= 0 or not _fog.sees(friendly.cell):
				continue
			var nearest: EnemyState = null
			var distance := 4
			for enemy: EnemyState in battle.opponents:
				var adjacent := (friendly.cell - enemy.cell).length_squared()
				if enemy.hp > 0 and _fog.sees(enemy.cell) and adjacent <= 2 and adjacent < distance:
					nearest = enemy
					distance = adjacent
			if nearest != null:
				markers.append(_tile_position(friendly.cell).lerp(_tile_position(nearest.cell), 0.5))
	_npc_battle_fx.set_markers(markers)
	var new_clash := battle != _last_npc_battle
	if not new_clash and is_same(battle.last_exchange, _last_npc_exchange):
		return
	_last_npc_battle = battle
	_last_npc_exchange = battle.last_exchange
	# Loading a saved sector can restore the icon, never a cached last hit.
	if rebuilt:
		return
	if new_clash and not _mentor_approaching:
		var arrival_time := _start_npc_approaches(battle)
		if arrival_time > 0.0 and not battle.last_exchange.is_empty():
			# The model already committed the positions, but the first
			# visible blow must not snap a newly recruited runner to the end.
			var exchange := battle.last_exchange
			get_tree().create_timer(arrival_time + 0.015).timeout.connect(func() -> void:
				if battle == _last_npc_battle and is_same(exchange, _last_npc_exchange) and is_visible_in_tree():
					_play_npc_exchange(battle))
			return
	_play_npc_exchange(battle)


func _play_npc_exchange(battle: NpcBattle) -> void:
	var effects: Array[Dictionary] = []
	for entry: Dictionary in battle.last_exchange:
		var source_cell: Vector2i = entry.get("source_cell", entry["from"])
		var target_cell: Vector2i = entry.get("target_cell", entry["to"])
		if not _fog.sees(source_cell) or not _fog.sees(target_cell):
			continue
		var source_sprite := _npc_battle_sprite(entry["source"])
		var target_sprite := _npc_battle_sprite(entry["target"])
		if source_sprite == null or target_sprite == null or source_sprite == target_sprite:
			continue
		# Never slide a fighter underneath a visible hit pose.
		_stop_npc_stride(source_sprite, true)
		_stop_npc_stride(target_sprite, true)
		effects.append({
			"source_cell": source_cell, "target_cell": target_cell,
			"source_sprite": source_sprite, "target_sprite": target_sprite,
			"from": _tile_position(source_cell), "to": _tile_position(target_cell),
			"kind": entry.get("kind", "hit"),
			"out": bool(entry.get("out", not (entry["target"].hp > 0))),
			"magic": bool(entry.get("magic", false)),
			"step": battle.elapsed_turns,
		})
	_npc_battle_fx.play_exchange(effects, _fog.sees)


func _npc_route_cell_visible(cell: Vector2i, point: Vector2) -> bool:
	return is_visible_in_tree() and _fog.sees(cell) and _viewport.get_visible_rect().has_point(_tiles.get_canvas_transform() * point)


func _start_npc_approaches(battle: NpcBattle) -> float:
	var last_arrival := 0.0
	for arrival: Dictionary in battle.approaches:
		var route: Array[Vector2i] = arrival["route"]
		var actor: Variant = arrival["actor"]
		var sprite := _npc_battle_sprite(actor)
		if route.is_empty() or sprite == null or actor.hp <= 0 or actor.cell != route[-1]:
			continue
		var cells: Array[Vector2i] = [arrival["origin"]]
		cells.append_array(route)
		var positions := PackedVector2Array()
		var relevant := false
		for cell: Vector2i in cells:
			var point := _tile_position(cell)
			positions.append(point)
			relevant = relevant or _npc_route_cell_visible(cell, point)
		if not relevant:
			continue
		var duration := clampf(0.075 * route.size(), 0.13, 0.52)
		_npc_approach_fx.trace(positions, cells, int(arrival["side"]), duration, _npc_route_cell_visible)
		_run_npc_stride(sprite, cells, positions, duration)
		last_arrival = maxf(last_arrival, duration)
	return last_arrival


func _run_npc_stride(sprite: Sprite2D, cells: Array[Vector2i], positions: PackedVector2Array, duration: float) -> void:
	_move_sprite(sprite, positions[0], true)
	var destination := cells[-1]
	_npc_stride_targets[sprite] = destination
	_targets[sprite] = positions[-1]
	sprite.visible = _fog.sees(cells[0])
	var motion := create_tween().set_trans(Tween.TRANS_LINEAR)
	_motions[sprite] = motion
	motion.tween_method(func(p: float) -> void:
		var i := mini(floori(p), positions.size() - 2)
		var weight := p - float(i)
		sprite.position = positions[i].lerp(positions[i + 1], weight)
		sprite.visible = _fog.sees(cells[i if weight < 0.5 else i + 1])
	, 0.0, float(cells.size() - 1), duration)
	motion.finished.connect(func() -> void:
		_npc_stride_targets.erase(sprite)
		_motions.erase(sprite)
	)


func _stop_npc_stride(sprite: Sprite2D, snap: bool) -> void:
	if not _npc_stride_targets.has(sprite):
		return
	var destination: Vector2i = _npc_stride_targets[sprite]
	_npc_stride_targets.erase(sprite)
	var motion: Tween = _motions.get(sprite)
	if motion != null:
		motion.kill()
		_motions.erase(sprite)
	if snap:
		_move_sprite(sprite, _tile_position(destination), true)
		sprite.visible = _fog.sees(destination)


func _clear_npc_approaches() -> void:
	for sprite: Sprite2D in _npc_stride_targets.keys():
		_stop_npc_stride(sprite, true)
	_npc_approach_fx.clear()


func _npc_battle_sprite(actor: Variant) -> Sprite2D:
	if actor is EnemyState:
		return _sprite_by_foe.get(actor)
	if actor is BattleAlly:
		if _last_npc_battle != null and _last_npc_battle.field_allies.has(actor):
			return _sprite_by_foe.get(_last_npc_battle.field_allies[actor])
		if actor.title == "Профессор Жульбэн":
			return _residents.get_node_or_null("ProfessorZhulben") as Sprite2D
	return null


func _clear_npc_battle_camera() -> void:
	if _npc_camera_bias != Vector2.ZERO:
		_camera.offset -= _npc_camera_bias
		_npc_camera_bias = Vector2.ZERO


func _refresh_medkits(map: DungeonMap, rebuilt: bool) -> void:
	for cell: Vector2i in _medkit_sprites.keys():
		if rebuilt or not map.medkits.has(cell):
			var old := _medkit_sprites[cell]
			_medkit_sprites.erase(cell)
			_medkit_layer.remove_child(old)
			old.queue_free()
	for cell: Vector2i in map.medkits:
		if not _medkit_sprites.has(cell):
			var kit := Sprite2D.new()
			kit.texture = MEDKIT_ART
			kit.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			kit.scale = Vector2.ONE * (float(CELL) * 0.91 / float(MEDKIT_ART.get_width()))
			kit.position = _tile_position(cell)
			_medkit_layer.add_child(kit)
			_medkit_sprites[cell] = kit
		_medkit_sprites[cell].visible = _fog.sees(cell)


func animate_field_encounter(encounter: FieldEncounter, world: WorldState) -> Signal:
	_clear_npc_approaches()
	_clear_npc_battle_camera()
	_npc_battle_fx.clear()
	var focus := _tile_position(encounter.hero_cell).lerp(_tile_position(encounter.leader.cell), 0.37)
	_camera.begin_standoff(focus)
	var ribbons: Array[PackedVector2Array] = []
	if _field_approach != null and _field_approach.is_running():
		_field_approach.kill()
	_field_approach = create_tween().set_parallel(true)
	_field_approach.tween_interval(0.75)
	for i in range(encounter.roster.size()):
		var route: Array[Vector2i] = encounter.routes[i]
		var enemy := encounter.roster[i]
		var slot := world.enemies.find(enemy)
		if slot < 0 or route.is_empty():
			continue
		var sprite := _enemy_sprites[slot]
		# The standoff owns movement from this authoritative starting tile.
		_move_sprite(sprite, _tile_position(enemy.cell), true)
		var waypoint := PackedVector2Array([_tile_position(enemy.cell)])
		for cell: Vector2i in route:
			waypoint.append(_tile_position(cell))
		ribbons.append(waypoint)
		var time := float(route.size()) * 0.13
		var stagger := minf(0.61, 0.27 + float(i) * 0.045)
		_field_approach.tween_method(func(p: float) -> void:
			if not is_instance_valid(sprite):
				return
			var index := mini(floori(p), waypoint.size() - 2)
			sprite.position = waypoint[index].lerp(waypoint[index + 1], p - index)
			var cell_step := route[mini(index, route.size() - 1)]
			sprite.visible = _fog.sees(cell_step)
			if sprite.has_meta(&"woodcut_shield") and _shield_frames.size() >= 4:
				sprite.texture = _shield_frames[[1, 3, 2, 3][floori(p * 4.0) % 4]]
		, 0.0, float(route.size()), time).set_delay(stagger)
		_field_approach.tween_callback(func() -> void:
			if is_instance_valid(sprite):
				_targets[sprite] = waypoint[-1]
				if sprite.has_meta(&"woodcut_shield"):
					sprite.texture = _shield_frames[0]
		).set_delay(stagger + time)
	var friendly_ribbons := _animate_friendly_approach(encounter)
	_combat_routes.show_routes(ribbons, friendly_ribbons)
	return _field_approach.finished


func _animate_friendly_approach(encounter: FieldEncounter) -> Array[PackedVector2Array]:
	var ribbons: Array[PackedVector2Array] = []
	_field_friendly_sprites.clear()
	for i in range(encounter.friendlies.size()):
		var route: Array[Vector2i] = encounter.friendly_routes[i]
		if route.is_empty():
			continue
		var actor: EnemyState = encounter.field_friends.get(encounter.friendlies[i])
		var sprite: Sprite2D = _sprite_by_foe.get(actor) if actor != null \
			else _residents.get_node_or_null("ProfessorZhulben") as Sprite2D
		if sprite == null:
			continue
		if actor != null:
			_field_friendly_sprites[actor] = sprite
			_move_sprite(sprite, _tile_position(actor.cell), true)
		else:
			_mentor_approaching = true
			_home_text.hide()
		var cells: Array[Vector2i] = [encounter.friendly_origins[i]]
		cells.append_array(route)
		var coordinates := PackedVector2Array()
		for cell in cells:
			coordinates.append(_tile_position(cell))
		ribbons.append(coordinates)
		var duration := minf(1.0, route.size() * 0.13)
		_field_approach.tween_method(func(p: float) -> void:
			if not is_instance_valid(sprite):
				return
			var segment := mini(floori(p), cells.size() - 2)
			var t := p - segment
			sprite.position = coordinates[segment].lerp(coordinates[segment + 1], t)
			sprite.visible = _fog.sees(cells[segment if t < 0.5 else segment + 1])
		, 0.0, float(route.size()), duration).set_delay(0.18 + minf(i * 0.032, 0.20))
	return ribbons


func close_field_encounter(hero_location: Vector2i, animate_camera: bool) -> void:
	_mentor_approaching = false
	var mentor := _residents.get_node_or_null("ProfessorZhulben") as Sprite2D
	if mentor != null:
		var post: Vector2i = mentor.get_meta(&"cell")
		mentor.position = _tile_position(post)
		mentor.visible = _fog.sees(post)
	for actor in _field_friendly_sprites:
		var sprite := _field_friendly_sprites[actor]
		if is_instance_valid(sprite):
			_move_sprite(sprite, _tile_position(actor.cell), true)
			sprite.visible = actor.hp > 0 and _fog.sees(actor.cell)
	_field_friendly_sprites.clear()
	_combat_routes.clear()
	_camera.end_standoff(_tile_position(hero_location), animate_camera)


func animate_field_escape(path: Array[Vector2i]) -> Signal:
	var fling := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for cell: Vector2i in path:
		fling.tween_property(_hero, "position", _tile_position(cell), 0.135)
	return fling.finished


func frame_inventory_window(window_height: float) -> void:
	_clear_npc_battle_camera()
	if _inventory_lens != null and _inventory_lens.is_running():
		_inventory_lens.kill()
	if window_height <= 0.0:
		if _inventory_camera:
			_inventory_camera = false
			_camera.offset = _inventory_start_offset
			_camera.zoom = _camera.exploration_zoom(_inventory_start_zoom)
			_camera.force_update_scroll()
			_camera.set_process(true)
		return
	if size.y <= 0.0 or _kick_time > 0.0:
		return
	if not _inventory_camera:
		_inventory_start_zoom = _camera.zoom
		_inventory_start_offset = _camera.offset
	_inventory_camera = true
	_camera.set_process(false)
	var base_zoom := _camera.exploration_zoom(_inventory_start_zoom)
	var lens := base_zoom.x
	if window_height >= 125.0:
		lens = maxf(base_zoom.x, minf(ExplorationCamera.AUTO_MAX_ZOOM * RASTER, base_zoom.x * 1.24))
	var zoom_from := _camera.zoom
	var offset_from := _camera.offset
	var desired_y := (window_height * 0.68) * float(_viewport.size.y) / size.y
	var window_center := Vector2(float(_viewport.size.x) * 0.5, desired_y)
	_inventory_lens = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_inventory_lens.tween_method(func(t: float) -> void:
		_camera.zoom = zoom_from.lerp(Vector2.ONE * lens, t)
		_camera.force_update_scroll()
		var hero_pixel := _viewport.get_canvas_transform() * _hero.position
		var wanted := _camera.offset + (hero_pixel - window_center) / _camera.zoom
		_camera.offset = offset_from.lerp(wanted, t)
		_camera.force_update_scroll()
	, 0.0, 1.0, 0.16)


func focus_on(cell: Vector2i) -> void:
	var target := _tile_position(cell)
	_move_sprite(_hero, target, true)
	_marker.position = target
	_camera.reset_to(target, Rect2(Vector2.ZERO, Vector2(_last_map.size * CELL)))


func _walk_frames(idle: Texture2D, left_path: String, right_path: String) -> Array[Texture2D]:
	var left := _load_art(left_path)
	var right := _load_art(right_path)
	return [idle, left if left != null else idle, right if right != null else idle]


func _process(delta: float) -> void:
	_clear_npc_battle_camera()
	if _kick_time > 0.0:
		_kick_time = maxf(0.0, _kick_time - delta)
		if _kick_time > 0.0:
			_apply_impact_frame(_kick_time / RAM_RECOIL_SECONDS)
		else:
			_clear_ram_impact()
	# Front-facing drawn poses, driven by real travel rather than tap events.
	# Diagonals and continuous routes use the same pace and never rotate the art.
	var travel := _hero.position.distance_to(_last_hero_visual)
	var moving := travel > 0.02 and travel <= float(CELL)
	_last_hero_visual = _hero.position
	if not _hero_frames.is_empty():
		_walking_phase = fposmod(_walking_phase + travel / 10.0, 4.0) if moving else 0.0
		_hero.texture = _hero_frames[[1, 3, 2, 3][int(_walking_phase)] if moving else 0]
	if not _shield_frames.is_empty():
		for actor: Sprite2D in _enemy_sprites:
			if actor.visible and actor.has_meta(&"woodcut_shield"):
				var destination: Vector2 = _targets.get(actor, actor.position)
				var remainder := actor.position.distance_to(destination)
				var frame := 0
				if _motions.has(actor) and remainder > 0.7:
					frame = [2, 3, 1, 3][floori(remainder / 8.0) % 4]
				actor.texture = _shield_frames[frame]
	for sprite in _enemy_sprites:
		if not sprite.visible or not sprite.has_meta(&"outpost_actor"):
			continue
		var actor := sprite.get_meta(&"outpost_actor") as EnemyState
		var goal: Vector2 = _targets.get(sprite, sprite.position)
		var stride := _motions.has(sprite) and sprite.position.distance_squared_to(goal) > 0.55
		var run := "run" if (int(_walking_phase * 1.5 + Time.get_ticks_msec() / 112.0) % 2 == 0) else "run2"
		var frame := run if stride else ("run" if actor.charge_ready() else "field")
		var art := OutpostFoeArt.texture(actor.profile.kind, frame)
		if art != null:
			sprite.texture = art
	_marker.position = _hero.position
	_camera.track_player(_hero.position)
	_mist.track(_hero.position)
	if _kick_time <= 0.0 and not _inventory_camera and not _mentor_approaching and is_visible_in_tree() and not _npc_battle_fx.shake.is_zero_approx():
		var contact := _npc_battle_fx.contact_point()
		var screen := _tiles.get_canvas_transform() * contact
		if _viewport.get_visible_rect().has_point(screen):
			_npc_camera_bias = _npc_battle_fx.shake * RASTER / _camera.zoom.x
			_camera.offset += _npc_camera_bias


func hero_visual_position() -> Vector2:
	return _hero.position


func hero_is_tweening() -> bool:
	return _motions.has(_hero)


func set_hero_route_rendering(active: bool) -> void:
	_hero_route_rendering = active
	if not active:
		_targets[_hero] = _hero.position


func render_hero_route(position: Vector2) -> void:
	_hero.position = position
	_marker.position = position


func _move_sprite(sprite: Sprite2D, target: Vector2, snap: bool) -> void:
	var previous_target: Vector2 = _targets.get(sprite, sprite.position)
	if not snap and _targets.has(sprite) and previous_target == target:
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
	var step := (target - previous_target).abs()
	var diagonal := is_equal_approx(step.x, CELL) and is_equal_approx(step.y, CELL)
	motion.tween_property(sprite, "position", target, STEP_SECONDS * sqrt(2.0) if diagonal else STEP_SECONDS)
	motion.finished.connect(func() -> void: _motions.erase(sprite))


func _move_enemy_on_path(sprite: Sprite2D, origin: Vector2i, path: Array[Vector2i], actor: EnemyState = null) -> void:
	var start := _tile_position(origin) if actor == null else _enemy_tile_position(actor, origin)
	var finish := _tile_position(path[-1]) if actor == null else _enemy_tile_position(actor, path[-1])
	_move_sprite(sprite, start, true)
	sprite.visible = _fog.sees(origin) if actor == null else _body_visible(actor, origin)
	var points: Array[Vector2i] = [origin]
	points.append_array(path)
	var visible := false
	for cell: Vector2i in points:
		visible = visible or (_fog.sees(cell) if actor == null else _body_visible(actor, cell))
	if not visible:
		_move_sprite(sprite, finish, true)
		return
	_targets[sprite] = finish
	var motion := create_tween().set_trans(Tween.TRANS_LINEAR)
	_motions[sprite] = motion
	var duration := STEP_SECONDS / (points.size() - 1)
	for i in range(1, points.size()):
		var source := points[i - 1]
		var destination := points[i]
		var from := _tile_position(source) if actor == null else _enemy_tile_position(actor, source)
		var to := _tile_position(destination) if actor == null else _enemy_tile_position(actor, destination)
		motion.tween_method(func(t: float) -> void:
			sprite.position = from.lerp(to, t)
			var sample := source if t < 0.5 else destination
			sprite.visible = _fog.sees(sample) if actor == null else _body_visible(actor, sample)
		, 0.0, 1.0, duration)
	motion.finished.connect(func() -> void: _motions.erase(sprite))


func _body_visible(actor: EnemyState, at: Vector2i) -> bool:
	for tile in actor.occupied_cells(at):
		if _fog.sees(tile):
			return true
	return false


func _enemy_tile_position(actor: EnemyState, anchor: Vector2i) -> Vector2:
	return _tile_position(anchor) + Vector2.ONE * (float(actor.field_footprint() - 1) * float(CELL) * 0.5)


func _draw_charge_warnings(world: WorldState) -> void:
	var points: Array[Vector2] = []
	if _field_casting_impact:
		_body_impact_fx.warn(points)
		return
	var covered := {}
	var warning_ready := false
	for enemy in world.enemies:
		if enemy.hp <= 0 or enemy.charge_speed_bonus <= 0 or not _body_visible(enemy, enemy.cell):
			continue
		warning_ready = warning_ready or enemy.charge_ready()
		var heading := enemy.charge_heading
		var at := enemy.cell
		# Preview the current corridor, including only a permitted diagonal
		# correction and only ground that is already visible to the player.
		for direction: Vector2i in DungeonMap.MOVE_DIRECTIONS:
			if not enemy.charge_can_correct(direction):
				continue
			at = enemy.cell
			for i in range(2 if direction != heading else 4):
				var to := at + direction
				if not EnemyFieldGeometry.can_step(world.map, at, to, enemy.field_footprint(), {}):
					break
				for cell in enemy.occupied_cells(to):
					if not covered.has(cell) and _fog.sees(cell):
						covered[cell] = true
						points.append(_tile_position(cell))
				at = to
	_body_impact_fx.warn(points, warning_ready)


func play_body_impact(event: Dictionary) -> void:
	var victim: StringName = event["victim"]
	var sprite := _hero if victim == &"player" else (_residents.get_node_or_null("ProfessorZhulben") as Sprite2D)
	if sprite == null:
		return
	var origin: Vector2i = event["origin"]
	var destination: Vector2i = event["finish"]
	var motion_path: Array[Vector2i] = event["path"]
	var direction := Vector2(event["direction"]).normalized()
	var wall := bool(event.get("wall", false))
	var visible := victim == &"player" or _fog.sees(origin) or _fog.sees(destination)
	if not visible:
		return
	_field_casting_impact = true
	var hide_warning: Array[Vector2] = []
	_body_impact_fx.warn(hide_warning)
	_move_sprite(sprite, _tile_position(origin), true)
	sprite.show()
	await get_tree().create_timer(0.08).timeout
	if not is_instance_valid(sprite):
		_field_casting_impact = false
		return
	var runway := PackedVector2Array([_tile_position(origin)])
	for cell in motion_path:
		runway.append(_tile_position(cell))
	if runway.size() == 1:
		runway.append(_tile_position(origin) + direction * float(CELL) * 0.25)
	elif wall:
		runway.append(runway[-1] + direction * float(CELL) * 0.17)
	var flight := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	flight.tween_method(func(t: float) -> void:
		var i := mini(floori(t), runway.size() - 2)
		sprite.position = runway[i].lerp(runway[i + 1], t - float(i)) + Vector2.UP * sin(PI * t / float(runway.size() - 1)) * 5.0
		sprite.rotation = direction.x * smoothstep(0.0, 1.0, t) * 0.16
		if victim == &"player":
			_camera.follow_knockback(sprite.position, 0.57)
	, 0.0, float(runway.size() - 1), clampf(0.12 + float(motion_path.size()) * 0.04, 0.15, 0.40))
	await flight.finished
	if not is_instance_valid(sprite):
		_field_casting_impact = false
		return
	if victim == &"player":
		_camera.follow_knockback(sprite.position, 1.0)
	_body_impact_fx.spray(sprite.position + direction * (5.0 if wall else 0.0), direction, int(event["damage"]), wall)
	body_impact_landed.emit(event)
	_impact_recoil(direction)
	await get_tree().create_timer(0.055).timeout
	if not is_instance_valid(sprite):
		_field_casting_impact = false
		return
	var settle := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	settle.tween_property(sprite, "position", _tile_position(destination), 0.16)
	settle.parallel().tween_property(sprite, "rotation", 0.0, 0.16)
	await settle.finished
	_targets[sprite] = _tile_position(destination)
	if victim == &"mentor":
		sprite.set_meta(&"cell", destination)
	_field_casting_impact = false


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
	var caps := _load_art("res://assets/rooms/%s-walljoins.png" % key)
	_has_wall_caps = base_frames and caps != null
	if _has_wall_caps:
		var walls := TileSetAtlasSource.new()
		walls.texture = caps
		walls.texture_region_size = base.tile_size
		walls.use_texture_padding = true
		for mask in range(16):
			walls.create_tile(_wall_cap_tile(mask))
		base.add_source(walls, 1)
	if biome in [RoomCatalog.Biome.BEAVER, RoomCatalog.Biome.LUMBER, RoomCatalog.Biome.OUTCAST] and _accent != null:
		var floors := TileSetAtlasSource.new()
		floors.texture = _accent
		floors.texture_region_size = base.tile_size
		floors.use_texture_padding = true
		for i in range(16):
			floors.create_tile(Vector2i(i % 4, i / 4))
		base.add_source(floors, 2)
	if biome == RoomCatalog.Biome.STARTER and base_frames:
		var list := DISTRICT_MATERIALS.keys()
		for i in list.size():
			var material: Array = DISTRICT_MATERIALS[list[i]]
			var texture := _load_art("res://assets/rooms/%s-base.png" % material[0])
			if texture == null or texture.get_width() < 5 * ART_CELL:
				continue
			var source := TileSetAtlasSource.new()
			source.texture = texture
			source.texture_region_size = base.tile_size
			for x in range(2, 5):
				var tile := Vector2i(x, 0)
				source.create_tile(tile)
				source.get_tile_data(tile, 0).modulate = material[1]
			base.add_source(source, DISTRICT_SOURCE + i)
	_tiles.tile_set = base

	_motifs.scale = Vector2.ONE * ART_SCALE
	_motifs.tile_set = null
	if _accent != null and biome != RoomCatalog.Biome.SPACEX:
		var overlay := TileSet.new()
		overlay.tile_size = Vector2i.ONE * ART_CELL
		var overlays := TileSetAtlasSource.new()
		overlays.texture = _accent
		overlays.texture_region_size = overlay.tile_size
		overlays.use_texture_padding = true
		for i in range(16):
			var at := Vector2i(i % 4, i / 4)
			overlays.create_tile(at)
			overlays.get_tile_data(at, 0).modulate.a = 0.25 if biome == RoomCatalog.Biome.LUMBER else 0.54
		overlay.add_source(overlays, 0)
		_motifs.tile_set = overlay

	_stairs.texture = _region(_atlas, 5, 0, _base_texture_cell)
	_stairs.scale = _tiles.scale
	_fixture_art.clear()
	_fixture_art.append(_region(_atlas, 6, 0, _base_texture_cell))
	_fixture_art.append(_region(_atlas, 7, 0, _base_texture_cell))


func _region(atlas: Texture2D, col: int, row: int, square: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = Rect2(col * square, row * square, square, square)
	texture.filter_clip = true
	return texture


func _rebuild(world: WorldState) -> void:
	_field_friendly_sprites.clear()
	_body_impact_fx.reset()
	_clear_npc_approaches()
	_clear_npc_battle_camera()
	_npc_battle_fx.clear()
	_last_npc_battle = null
	_last_npc_exchange = []
	_last_map = world.map
	_tiles.clear()
	_motifs.clear()
	for layer in [_decorations, _objects, _ambient_objects, _residents]:
		for node in layer.get_children():
			layer.remove_child(node)
			node.queue_free()
	for motion in _motions.values():
		motion.kill()
	_targets.clear()
	_motions.clear()
	var map := world.map
	_edges.setup(map, CELL, Color("#12101b"))
	_home_floor.setup(map, CELL)
	_shop_markings.setup(world, CELL)
	var glow := _make_glow(LIGHT_COLORS[_biome])
	_room_markings.setup(map)
	_mist.setup(map, CELL)
	for y in range(map.size.y):
		for x in range(map.size.x):
			var cell := Vector2i(x, y)
			var variation := posmod(hash(Vector3i(x, y, _biome)), 71)
			var floor := map.is_surface(cell)
			if not floor and not _borders_floor(map, cell):
				continue
			if floor:
				var col := 2 if variation < 53 else 3 if variation < 66 else 4
				var coords := Vector2i(col, 0)
				if map.biome == RoomCatalog.Biome.SPACEX and _base_texture_cell == ART_CELL:
					coords = _space_floor_tile(map, cell, variation, coords)
				var terrain := _local_floor_index(map, cell, variation)
				var district: String = map.district_at.get(cell, "")
				var district_source := DISTRICT_SOURCE + DISTRICT_MATERIALS.keys().find(district) if not district.is_empty() else -1
				if district_source >= DISTRICT_SOURCE and _tiles.tile_set.has_source(district_source):
					_tiles.set_cell(cell, district_source, coords)
				elif terrain >= 0 and _tiles.tile_set.has_source(2):
					_tiles.set_cell(cell, 2, Vector2i(terrain % 4, terrain / 4))
				else:
					_tiles.set_cell(cell, 0, coords)
			else:
				var mask := _wall_face_mask(map, cell)
				if _has_wall_caps:
					_tiles.set_cell(cell, 1, _wall_cap_tile(mask))
				else:
					_tiles.set_cell(cell, 0, Vector2i.RIGHT)
			if floor and map.room_floor_motifs.has(cell) and _motifs.tile_set != null:
				var profile := RoomMarkings.material_index(map.biome, map.room_floor_motifs[cell])
				if profile >= 0:
					_motifs.set_cell(cell, 0, Vector2i(profile % 4, profile / 4))
			if not floor and variation <= 6:
				_place_furnishing(cell, variation, glow)

	var glow_bank: Dictionary[int, GradientTexture2D] = {}
	for object in map.objects:
		if map.biome == RoomCatalog.Biome.SPACEX and not glow_bank.has(object.kind):
			glow_bank[object.kind] = _make_glow(SPACE_TONES[object.kind])
		_place_object(object, glow_bank.get(object.kind, glow))
	if map.mentor_cell != ExplorationMap.INVALID:
		var mentor := Sprite2D.new()
		mentor.name = "ProfessorZhulben"
		mentor.texture = _load_art(WOODCUT_MENTOR)
		if mentor.texture == null:
			mentor.texture = _load_art("res://assets/professor/mentor_field.png")
		mentor.scale = Vector2.ONE * (float(CELL) / mentor.texture.get_width())
		mentor.position = _tile_position(map.mentor_cell)
		mentor.set_meta(&"cell", map.mentor_cell)
		_residents.add_child(mentor)
	if map.biome == RoomCatalog.Biome.BEAVER:
		_place_beaver_residents(map)
	_stairs.visible = world.global_map == null
	if _stairs.visible:
		_stairs.position = _tile_position(map.exit)
	for child in _gates.get_children():
		_gates.remove_child(child)
		child.queue_free()
	for child in _door_layer.get_children():
		_door_layer.remove_child(child)
		child.queue_free()
	_door_sprites.clear()
	_clear_ram_impact()
	_hero.rotation = 0.0
	_hero.scale = _hero_rest_scale
	for cell: Vector2i in map.doors:
		var marker := DungeonDoorView.new()
		marker.position = _tile_position(cell)
		_door_layer.add_child(marker)
		marker.kicked.connect(_impact_recoil)
		marker.winding_up.connect(_wind_up_strike.bind(cell))
		var door := map.doors[cell]
		if world.global_map != null and not world.visible_cells().has(cell):
			var memory: Dictionary = world.remembered_doors()
			if memory.has(cell):
				var recorded := DungeonDoor.new(cell, door.axis, memory[cell] as DungeonDoor.State)
				recorded.swing_direction = door.swing_direction
				door = recorded
		marker.setup(door, _biome, CELL)
		_door_sprites[cell] = marker
	for cell: Vector2i in map.portals:
		# New horizontal gateways already have a physical door. Keep old
		# gateway markers for legacy v0.5.0 snapshots and mark stairs normally.
		if map.doors.has(cell):
			continue
		var gate := DungeonGate.new()
		gate.direction = map.portals[cell] - world.coordinates
		gate.position = _tile_position(cell)
		_gates.add_child(gate)
	_goal.hide()
	_sync_enemy_sprites(world, true)


func _sync_enemy_sprites(world: WorldState, reset := false) -> void:
	var present := {}
	if not reset:
		for enemy: EnemyState in world.enemies:
			present[enemy] = true
	for enemy: EnemyState in _sprite_by_foe.keys():
		if present.has(enemy):
			continue
		var former: Sprite2D = _sprite_by_foe[enemy]
		_stop_npc_stride(former, false)
		var motion: Tween = _motions.get(former)
		if motion != null:
			motion.kill()
		_motions.erase(former)
		_targets.erase(former)
		_actors.remove_child(former)
		former.queue_free()
		_sprite_by_foe.erase(enemy)
		_drawn_field_paths.erase(enemy)
	_enemy_sprites.clear()
	for enemy: EnemyState in world.enemies:
		var sprite: Sprite2D = _sprite_by_foe.get(enemy)
		if sprite == null:
			sprite = _build_enemy_sprite(enemy, world)
			_sprite_by_foe[enemy] = sprite
		_enemy_sprites.append(sprite)


func _build_enemy_sprite(enemy: EnemyState, world: WorldState) -> Sprite2D:
	var sprite := Sprite2D.new()
	var neutral_art := str(enemy.profile.get_meta(&"art_id", ""))
	if not neutral_art.is_empty():
		var design := _load_art("res://assets/woodcut/neutrals/%s/field.png" % neutral_art)
		if design != null:
			sprite.texture = design
			sprite.scale = Vector2.ONE * float(CELL) / design.get_width()
			sprite.modulate = Color("#ffc9bf") if not enemy.neutral else Color.WHITE
			sprite.hide()
			_actors.add_child(sprite)
			return sprite
	var art := OutpostFoeArt.texture(enemy.profile.kind, "field")
	if art != null:
		sprite.texture = art
		sprite.scale = Vector2.ONE * float(CELL * enemy.field_footprint()) / art.get_width()
		sprite.set_meta(&"outpost_actor", enemy)
	elif not _shield_frames.is_empty() and world.map.biome == RoomCatalog.Biome.STARTER \
			and enemy.profile.kind == EnemyProfile.Kind.SHIELD:
		sprite.texture = _shield_frames[0]
		sprite.scale = Vector2.ONE * float(CELL) / sprite.texture.get_width()
		sprite.set_meta(&"woodcut_shield", true)
	elif _field_art != null:
		sprite.texture = _region(_field_art, 2 if enemy.elite else 1, 0, ART_CELL)
		sprite.scale = Vector2.ONE * ART_SCALE
	else:
		sprite.texture = ELITE if enemy.elite else FOE
	sprite.hide()
	_actors.add_child(sprite)
	return sprite

func can_animate_door_strike(map: DungeonMap, cell: Vector2i) -> bool:
	var marker: DungeonDoorView = _door_sprites.get(cell)
	return _last_map == map and is_instance_valid(marker) and marker._state in [DungeonDoor.State.CLOSED, DungeonDoor.State.LOCKED]


func _wind_up_strike(away: Vector2, cell: Vector2i) -> void:
	var previous: Tween = _motions.get(_hero)
	if previous != null:
		previous.kill()
	var step := away.normalized()
	var target := _tile_position(cell)
	_targets[_hero] = target
	var motion := create_tween().set_trans(Tween.TRANS_QUAD)
	_motions[_hero] = motion
	# Shift weight without a backward bounce. Accelerate into the door,
	# absorb the blow at the shoulder, then settle inside the opening.
	const BRACE := 0.072
	const DRIVE := DoorBurst.WINDUP - BRACE
	const FOLLOW_THROUGH := 0.102
	const PLANT := 0.035
	var remaining := maxf((_hero.position - target).dot(-step), 0.0)
	var contact := target - step * minf(float(CELL) * 0.22, remaining * 0.5)
	var brace := _hero.position + step * minf(1.9, remaining * 0.07)
	var planted := target.lerp(contact, 0.10)
	var pitch := step.x * 0.10

	motion.tween_property(_hero, "position", brace, BRACE).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(_hero, "rotation", pitch * 0.35, BRACE)
	motion.parallel().tween_property(_hero, "scale", _hero_rest_scale * Vector2(1.015, 0.965), BRACE)

	motion.tween_property(_hero, "position", contact, DRIVE).set_ease(Tween.EASE_IN)
	motion.parallel().tween_property(_hero, "rotation", pitch, DRIVE)
	motion.parallel().tween_property(_hero, "scale", _hero_rest_scale * Vector2(1.015, 0.93), DRIVE)
	motion.tween_interval(DoorBurst.CONTACT_HOLD)

	motion.tween_property(_hero, "position", planted, FOLLOW_THROUGH).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(_hero, "rotation", pitch * 0.22, FOLLOW_THROUGH)
	motion.parallel().tween_property(_hero, "scale", _hero_rest_scale * Vector2(1.01, 0.97), FOLLOW_THROUGH)
	motion.tween_property(_hero, "position", target, PLANT).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(_hero, "rotation", 0.0, PLANT)
	motion.parallel().tween_property(_hero, "scale", _hero_rest_scale, PLANT)

	# Give the leaf time to fracture before any combat overlay arrives.
	motion.tween_interval(DoorBurst.SHATTER_AT + 0.105 -
		(DoorBurst.WINDUP + DoorBurst.CONTACT_HOLD + FOLLOW_THROUGH + PLANT))
	motion.finished.connect(func() -> void:
		_motions.erase(_hero)
		door_strike_finished.emit())


func _impact_recoil(away: Vector2) -> void:
	_clear_npc_battle_camera()
	if _reveal_at_impact != null:
		_refresh_visibility(_reveal_at_impact)
		_reveal_at_impact = null
	_kick_dir = away.normalized()
	_kick_time = RAM_RECOIL_SECONDS
	_ram_lens.set_shader_parameter("axis", _kick_dir)
	_field_surface.material = _ram_lens
	_apply_impact_frame(1.0)


func _apply_impact_frame(energy: float) -> void:
	var age := (1.0 - energy) * RAM_RECOIL_SECONDS
	var swing := RAM_RECOIL_PIXELS * energy * energy * cos(age * TAU * 8.5)
	var lateral := 3.5 * energy * energy * sin(age * TAU * 11.0)
	var display_offset := _kick_dir * swing + _kick_dir.orthogonal() * lateral
	_camera.offset = display_offset * RASTER / _camera.zoom.x
	_ram_lens.set_shader_parameter("strength", energy * (0.8 + energy * 0.2))


func _clear_ram_impact() -> void:
	_kick_time = 0.0
	_camera.offset = Vector2.ZERO
	_field_surface.material = null


func _place_beaver_residents(map: DungeonMap) -> void:
	# Quiet scenery: never occupies a collision cell, takes a turn, or spawns an encounter.
	var art := _load_art("res://assets/rooms/beaver-worker.png")
	if art == null:
		return
	for object in map.objects:
		if object.kind not in [2, 7, 12]:
			continue
		var chosen := Vector2i(-1, -1)
		var best := INF
		var anchor := object.footprint.get_center()
		var local := object.footprint.grow(3)
		for y in range(local.position.y, local.end.y):
			for x in range(local.position.x, local.end.x):
				var cell := Vector2i(x, y)
				if cell == map.start or cell == map.exit or cell in map.enemy_spawns:
					continue
				if not map.is_floor(cell) or map.room_index_at.get(cell, -1) != object.room_index:
					continue
				var distance := (cell - anchor).length_squared()
				if distance < 5 or map.adjacent_object(cell) != null:
					continue
				var rank := float(distance) + 2.0 * float(cell.x < anchor.x)
				if rank < best:
					best = rank
					chosen = cell
		if chosen.x < 0:
			continue
		var sprite := Sprite2D.new()
		sprite.name = "BeaverResident"
		sprite.texture = art
		sprite.scale = Vector2.ONE * (ART_SCALE * 0.91)
		sprite.position = _tile_position(chosen)
		sprite.set_meta(&"cell", chosen)
		_residents.add_child(sprite)


func _local_floor_index(map: DungeonMap, cell: Vector2i, variation: int) -> int:
	match map.biome:
		RoomCatalog.Biome.BEAVER:
			return _beaver_floor_index(map, cell, variation)
		RoomCatalog.Biome.LUMBER:
			# Daylit yards, bleached barn planks and warm stone service floors.
			# Selection is by room finish only, never relative to a prop.
			var kind := int(map.room_at.get(cell, -1))
			if kind in [0, 2, 4, 15]:
				return 0 if variation < 58 else 5
			if kind in [9, 14]:
				var room := int(map.room_index_at.get(cell, -1))
				for side in DungeonMap.DIRECTIONS:
					if map.room_index_at.get(cell + side, -1) != room:
						return 14 # Meadow along the yard rim, plain track through the middle.
				return 8 if variation < 64 else 2
			if kind in [3, 5, 10]:
				return 1
			if kind in [11, 12]:
				return 9
			if kind in [1, 6, 7, 8, 13]:
				return 7 if variation < 61 else 12
		RoomCatalog.Biome.OUTCAST:
			var kind := int(map.room_at.get(cell, -1))
			if kind in [0, 2, 6, 8, 11]:
				return 1 if variation < 58 else 15
			if kind in [1, 4, 5, 9, 10, 15]:
				return 7 if variation < 56 else 12
			if kind in [3, 7, 12, 13, 14]:
				return 0 if variation < 59 else 4
	return -1


func _beaver_floor_index(map: DungeonMap, cell: Vector2i, variation: int) -> int:
	# A room's ground material is independent of its movable prop and footprint:
	# damp decks read differently from dirt stores and the dry plank workshops.
	var kind := map.room_at.get(cell, -1) as int
	match kind:
		0, 9, 11, 15:
			return 3 if variation < 60 else 12
		8:
			return 2 if variation < 56 else 14
		1, 2, 4, 6, 7, 12, 13:
			return 1 if variation < 59 else 9
		3, 5, 14:
			return 0 if variation < 57 else 13
		10:
			return 0 if variation < 54 else 8
	return -1


func _space_floor_tile(map: DungeonMap, cell: Vector2i, variation: int, fallback: Vector2i) -> Vector2i:
	var kind := int(map.room_at.get(cell, -1))
	var material := -1
	match kind:
		0, 1, 2: material = 0 # Landing apron and carbon-ceramic hardware
		4, 5, 6, 7, 8, 13: material = 1 # Assembly, charging, robotics and media
		10: material = 2 # Service trenches inside the excavation chamber
		14, 15: material = 3 # Laboratories
	if material < 0:
		return fallback
	var variant := 0 if variation < 41 else 1 if variation < 64 else 2
	return Vector2i((material % 2) * 3 + variant, 1 + (material >> 1))


static func _wall_face_mask(map: DungeonMap, cell: Vector2i) -> int:
	# A wall may border two, three or four floor cells. Diagonal-only
	# contact is a point, not a side. Object footprints are still floor.
	var mask := 0
	for i in range(DungeonMap.DIRECTIONS.size()):
		if map.is_surface(cell + DungeonMap.DIRECTIONS[i]):
			mask |= 1 << i
	return mask


static func _wall_cap_tile(mask: int) -> Vector2i:
	return Vector2i(mask & 3, mask >> 2)


func _place_furnishing(cell: Vector2i, variant: int, glow: GradientTexture2D) -> void:
	var is_light := variant < 5
	var art := _fixture_art[0 if is_light else 1]
	var fixture := AmbientAnimations.fixture(art, _biome, is_light, CELL, glow if is_light else null)
	fixture.position = _tile_position(cell)
	_decorations.add_child(fixture)


func object_texture(object: FieldObject) -> Texture2D:
	if object.kind == FieldObject.CAMPFIRE:
		return preload("res://assets/woodcut/home/campfire.svg")
	if object.is_household():
		return _load_art("res://assets/woodcut/home/%s.png" % FieldObject.HOME_ART[object.kind - FieldObject.HOME_BED])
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
	if not object.is_household() or object.kind in [FieldObject.HOME_STOVE, FieldObject.CAMPFIRE]:
		var light := Sprite2D.new()
		light.texture = glow
		light.position = center
		light.scale = Vector2.ONE * (0.73 if object.is_household() else 1.35)
		_objects.add_child(light)
	var prop := Sprite2D.new()
	prop.texture = art
	prop.position = center
	prop.scale = Vector2(footprint) * (ART_SCALE if object.is_household() else ART_SCALE * 0.5)
	_objects.add_child(prop)

	var effect: Node2D = null if object.is_household() else AmbientAnimations.object_effect(
		object.biome, object.kind, Vector2(footprint) * CELL, Color.WHITE, art)
	if effect != null:
		effect.position = center
		effect.set_meta(&"footprint", object.footprint)
		_ambient_objects.add_child(effect)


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


func _over_hud(position_in_viewport: Vector2) -> bool:
	for control in pointer_exclusions:
		if control.is_visible_in_tree() and Rect2(Vector2.ZERO, control.size).has_point(
				control.get_global_transform_with_canvas().affine_inverse() * position_in_viewport):
			return true
	return false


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
			if _over_hud(event.position) or (not inside and _drag_fingers.is_empty()):
				return
			_drag_fingers[event.index] = true
		elif not _drag_fingers.has(event.index):
			return
		else:
			_drag_fingers.erase(event.index)
			if not inside or _over_hud(event.position):
				# Preserve multi-finger ownership, but disallow an outside tap.
				pointer.canceled = true
	elif event is InputEventScreenDrag:
		if not _drag_fingers.has(event.index):
			return
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				if not inside or _over_hud(event.position):
					return
				_mouse_dragging = true
			elif not _mouse_dragging:
				return
			else:
				_mouse_dragging = false
				if not inside or _over_hud(event.position):
					pointer.canceled = true
		elif not inside or _over_hud(event.position):
			return
	elif event is InputEventMouseMotion:
		if not _mouse_dragging:
			return
	elif not inside or _over_hud(event.position):
		return
	if _camera.handle_pointer(pointer, pixel * Vector2(_viewport.size) / size):
		get_viewport().set_input_as_handled()
