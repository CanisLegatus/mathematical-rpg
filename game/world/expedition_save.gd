class_name ExpeditionSave
extends RefCounted
## Versioned Variant data. No script objects/resources are read from disk.
## The active local map and all visited snapshots retain exact terrain on resume.

const MAGIC := 0x4d525047
# FORMAT 1 accepts optional additive fields; v0.5.0 snapshots omit doors.
const FORMAT := 1
const MAX_BYTES := 256 * 1024 * 1024
const PLAYER_FIELDS: PackedStringArray = [
	"level", "hp", "max_hp", "strength", "defense", "agility", "intellect", "experience", "experience_target",
]
const ENEMY_FIELDS: PackedStringArray = [
	"level", "hp", "max_hp", "damage", "experience", "behavior",
]


static func write(path: String, data: Dictionary) -> Error:
	var temporary := path + ".tmp"
	var stream := FileAccess.open(temporary, FileAccess.WRITE)
	if stream == null:
		return FileAccess.get_open_error()
	stream.store_32(MAGIC)
	stream.store_32(FORMAT)
	stream.store_var(data, false)
	stream.flush()
	var error := stream.get_error()
	stream.close()
	if error != OK:
		return error
	# Do not delete the former checkpoint first. A failed rename leaves it alone.
	return DirAccess.rename_absolute(temporary, path)


static func read(path: String) -> Dictionary:
	var stream := FileAccess.open(path, FileAccess.READ)
	if stream == null or stream.get_length() < 12 or stream.get_length() > MAX_BYTES:
		return {}
	if stream.get_32() != MAGIC or stream.get_32() != FORMAT:
		return {}
	var data: Variant = stream.get_var(false)
	return data if data is Dictionary else {}


static func clear(path: String) -> Error:
	var error := OK
	if FileAccess.file_exists(path + ".tmp"):
		error = DirAccess.remove_absolute(path + ".tmp")
	if FileAccess.file_exists(path):
		var main_error := DirAccess.remove_absolute(path)
		if main_error != OK:
			error = main_error
	return error


static func encode_player(player: PlayerState) -> Dictionary:
	var data := {"cell": player.cell, "stamina_spent": player.stamina_spent, "wound_hp": player.wound_hp,
		"inventory": player.inventory.encode(), "knowledge": player.knowledge.encode()}
	for field in PLAYER_FIELDS:
		data[field] = player.get(field)
	return data


static func decode_player(player: PlayerState, data: Variant, map: DungeonMap) -> bool:
	if not data is Dictionary or not data.get("cell") is Vector2i or not map.is_floor(data["cell"]):
		return false
	for field in PLAYER_FIELDS:
		if not data.get(field) is int:
			return false
	if data["level"] < 1 or data["max_hp"] < 1 or data["hp"] < 1 or data["hp"] > data["max_hp"] or data["experience_target"] < 1:
		return false
	for field in PLAYER_FIELDS:
		player.set(field, data[field])
	player.cell = data["cell"]
	var stored: Variant = data.get("stamina_spent", 0)
	player.stamina_spent = clampi(stored if stored is int else 0, 0, player.field_stamina_max())
	var wounds: Variant = data.get("wound_hp", 0)
	player.wound_hp = clampi(wounds if wounds is int else 0, 0, player.max_hp - 1)
	player.hp = mini(player.hp, player.recoverable_hp())
	player.inventory.decode(data.get("inventory"))
	if data.has("knowledge"):
		player.knowledge.decode(data["knowledge"], player.intellect)
	else:
		player.knowledge.set_energy(Knowledge.MATH, player.knowledge.capacity(Knowledge.MATH, player.intellect), player.intellect)
	return true


static func encode_local(map: DungeonMap, enemies: Array[EnemyState]) -> Dictionary:
	var props: Array[Dictionary] = []
	for object in map.objects:
		props.append({
			"kind": object.kind, "index": object.room_index,
			"footprint": object.footprint, "inspected": object.inspected,
		})
	var barriers: Array[Dictionary] = []
	for door: DungeonDoor in map.doors.values():
		barriers.append({"cell": door.cell, "axis": door.axis, "state": int(door.state),
			"swing": door.swing_direction})
	var foes: Array[Dictionary] = []
	for enemy in enemies:
		var data := {"cell": enemy.cell, "elite": enemy.elite, "field_step_remainder": enemy.field_step_remainder,
			"field_battle_stamina": enemy.field_battle_stamina, "traits": enemy.encode_traits()}
		if not enemy.outpost_role.is_empty():
			data["outpost"] = {"role": enemy.outpost_role, "variant": enemy.crowd_variant,
				"bounds": enemy.home_bounds, "squad": enemy.outpost_squad, "neutral": enemy.neutral}
		if enemy.profile.kind != EnemyProfile.Kind.SHIELD:
			data["kind"] = int(enemy.profile.kind)
		if enemy.profile.kind == EnemyProfile.Kind.DROWNED and enemy.charge_heading != Vector2i.ZERO:
			data["charge"] = [enemy.charge_heading, enemy.charge_speed_bonus]
		if enemy.patrol_id > 0 or enemy.patrol_heading != Vector2i.ZERO or enemy.patrol_memory > 0:
			data["patrol"] = [enemy.patrol_id, enemy.patrol_leader, enemy.patrol_heading,
				enemy.patrol_target, enemy.patrol_memory]
		if enemy.patrol_memory > 0:
			data["trail"] = [enemy.field_focus, enemy.trail_heading, enemy.trail_searching]
		for field in ENEMY_FIELDS:
			data[field] = enemy.get(field)
		foes.append(data)
	return {
		"size": map.size, "tiles": map.tiles, "start": map.start,
		"outpost_populated": map.outpost_populated,
		"district_type": map.district_type, "district_at": map.district_at,
		"district_anchors": map.district_anchors,
		"biome": map.biome, "rooms": map.rooms, "spawns": map.enemy_spawns, "mentor_cell": map.mentor_cell,
		"mentor_battle_hp": map.mentor_battle_hp, "mentor_battle_stamina": map.mentor_battle_stamina,
		"mentor_hostile": map.mentor_hostile,
		"mentor_home": [map.mentor_home_entry, map.mentor_home_foyer, map.mentor_home_floor,
			map.mentor_home_stage, map.mentor_home_wait, map.mentor_home_activity, map.mentor_home_connector],
		"mentor_traits": map.mentor_traits, "mentor_step_remainder": map.mentor_step_remainder,
		"npc_battle": map.npc_battle.encode(enemies) if map.npc_battle != null else {},
		"npc_battle_cooldown": map.npc_battle_cooldown,
		"room_types": map.room_types, "room_bounds": map.room_bounds,
		"room_at": map.room_at, "room_index_at": map.room_index_at,
		"motifs": map.room_floor_motifs, "features": map.features,
		"objects": props, "enemies": foes, "portals": map.portals, "doors": barriers,
		"topology": RoomDungeon.topology(map),
		"patrol_turns": map.patrol_turns, "patrols_initialized": map.patrols_initialized,
		"medkits": map.medkits.keys(), "medkits_generated": map.medkits_generated,
	}


static func decode_local(data: Variant, regular: EnemyProfile, elite: EnemyProfile, balance: GameBalance) -> Dictionary:
	if not data is Dictionary or not data.get("size") is Vector2i or not data.get("tiles") is PackedByteArray:
		return {}
	var size: Vector2i = data["size"]
	if size.x < 1 or size.y < 1 or size.x > 1024 or size.y > 1024 or data["tiles"].size() != size.x * size.y:
		return {}
	if not data.get("biome") is int or data["biome"] < 0 or data["biome"] >= RoomCatalog.KEYS.size():
		return {}
	for spec in [["rooms", TYPE_VECTOR2I], ["spawns", TYPE_VECTOR2I], ["room_types", TYPE_INT],
		["room_bounds", TYPE_RECT2I], ["features", TYPE_DICTIONARY], ["objects", TYPE_DICTIONARY], ["enemies", TYPE_DICTIONARY]]:
		if not _array_of(data.get(spec[0]), spec[1]):
			return {}
	for field in ["room_at", "room_index_at", "motifs"]:
		if not _dictionary_of(data.get(field), TYPE_VECTOR2I, TYPE_INT):
			return {}
	if not _dictionary_of(data.get("portals"), TYPE_VECTOR2I, TYPE_VECTOR3I):
		return {}
	var map := DungeonMap.new(size)
	map.tiles = data["tiles"]
	var patrol_age: Variant = data.get("patrol_turns", 0)
	map.patrol_turns = clampi(patrol_age, 0, 1000000000) if patrol_age is int else 0
	map.patrols_initialized = data.get("patrols_initialized", false) == true
	map.outpost_populated = data.get("outpost_populated", false) == true
	var district_type: Variant = data.get("district_type", "")
	if district_type != "":
		var labels: Variant = data.get("district_at")
		var anchors: Variant = data.get("district_anchors")
		if not district_type is String or not OutpostDistricts.TYPES.has(district_type) 				or not _dictionary_of(labels, TYPE_VECTOR2I, TYPE_STRING) or not anchors is Dictionary:
			return {}
		for tile: Vector2i in labels:
			if not map.is_surface(tile) or not OutpostDistricts.NAMES.has(labels[tile]):
				return {}
		for id in anchors:
			if not OutpostDistricts.NAMES.has(id) or not _array_of(anchors[id], TYPE_VECTOR2I):
				return {}
			for tile: Vector2i in anchors[id]:
				if labels.get(tile) != id:
					return {}
		map.district_type = district_type
		map.district_at.assign(labels)
		map.district_anchors = anchors
	map.biome = data["biome"]
	map.exit = Vector2i(-1, -1)
	map.rooms.assign(data["rooms"])
	map.enemy_spawns.assign(data["spawns"])
	map.room_types.assign(data["room_types"])
	map.room_bounds.assign(data["room_bounds"])
	map.room_at.assign(data["room_at"])
	map.room_index_at.assign(data["room_index_at"])
	map.room_floor_motifs.assign(data["motifs"])
	map.features.assign(data["features"])
	map.portals.assign(data["portals"])
	if not data.get("start") is Vector2i or not map.is_surface(data["start"]):
		return {}
	map.start = data["start"]
	var topology: Variant = data.get("topology")
	if topology is Dictionary and not topology.is_empty():
		map.set_meta(RoomDungeon.TOPOLOGY_META, topology)
	for prop: Dictionary in data["objects"]:
		if not prop.get("footprint") is Rect2i or not prop.get("kind") is int or not prop.get("index") is int:
			return {}
		var rect: Rect2i = prop["footprint"]
		var kind: int = prop["kind"]
		var index: int = prop["index"]
		var furnishing := map.biome == RoomCatalog.Biome.STARTER and FieldObject.is_home_kind(kind)
		if rect.size != (Vector2i.ONE if furnishing else Vector2i(2, 2)) \
				or not map.contains(rect.position) or not map.contains(rect.end - Vector2i.ONE):
			return {}
		if (furnishing and index != -1) or (not furnishing and (kind < 0 \
				or kind >= RoomCatalog.get_rooms(map.biome).size() or index < 0 or index >= map.rooms.size())):
			return {}
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if not map.is_floor(Vector2i(x, y)):
					return {}
		var obj := FieldObject.new(map.biome, index, kind, rect)
		obj.inspected = bool(prop.get("inspected", false))
		map.add_object(obj)
	# A gate may still have a closed door. Validate the original floor
	# before restoring the barriers; never rebuild doors in legacy saves.
	for cell: Vector2i in map.portals:
		if not map.is_floor(cell):
			return {}
	var barriers: Variant = data.get("doors", [])
	if not _array_of(barriers, TYPE_DICTIONARY) or barriers.size() > map.tiles.size():
		return {}
	for saved: Dictionary in barriers:
		if not saved.get("cell") is Vector2i or not saved.get("axis") is Vector2i or not saved.get("state") is int:
			return {}
		var state: int = saved["state"]
		if state < DungeonDoor.State.OPEN or state > DungeonDoor.State.LOCKED:
			return {}
		var door := DungeonDoor.new(saved["cell"], saved["axis"], state as DungeonDoor.State)
		var swing: Variant = saved.get("swing", door.swing_direction)
		if not swing is Vector2i or (swing != door.axis and swing != -door.axis):
			return {}
		door.swing_direction = swing
		if not map.add_door(door):
			return {}
	map.mentor_hostile = data.get("mentor_hostile", false) == true
	var mentor: Variant = data.get("mentor_cell", Vector2i(-1, -1))
	if mentor is Vector2i and map.is_floor(mentor) and not map.portals.has(mentor) and map.door_at(mentor) == null:
		map.mentor_cell = mentor
		map.mentor_step_remainder = NpcTraits.integer(data, "mentor_step_remainder", 0, 0, EnemyState.FIELD_STEP_UNIT - 1)
		var traits: Variant = data.get("mentor_traits")
		if traits is Dictionary and not traits.is_empty():
			var actor := BattleAlly.new()
			actor.restore_traits(traits)
			map.mentor_traits = actor.encode_traits()
		var base_mentor := FieldEncounter.mentor_snapshot(map)
		var mentor_hp: Variant = data.get("mentor_battle_hp", -1)
		if mentor_hp is int:
			map.mentor_battle_hp = clampi(mentor_hp, -1, base_mentor.max_hp)
		var mentor_energy: Variant = data.get("mentor_battle_stamina", -1)
		if mentor_energy is int:
			map.mentor_battle_stamina = clampi(mentor_energy, -1, base_mentor.stamina_max)
	var home: Variant = data.get("mentor_home")
	if home is Array and home.size() == 7 and home[0] is Vector2i and home[1] is Vector2i \
			and _array_of(home[6], TYPE_VECTOR2I) and home[6].size() <= 150 \
			and _dictionary_of(home[2], TYPE_VECTOR2I, TYPE_INT) and home[2].size() <= 150 \
			and home[3] is int and home[4] is int and home[5] is int \
			and map.is_surface(home[0]) and map.is_surface(home[1]):
		var valid := true
		for tile: Vector2i in home[2]:
			if not map.is_surface(tile) or home[2][tile] < MentorHome.Room.HALL or home[2][tile] > MentorHome.Room.LOUNGE:
				valid = false
				break
		if valid and home[2].get(home[1], -1) == MentorHome.Room.HALL:
			map.mentor_home_entry = home[0]
			map.mentor_home_foyer = home[1]
			map.mentor_home_floor.assign(home[2])
			for link: Vector2i in home[6]:
				if map.is_surface(link):
					map.mentor_home_connector.append(link)
			map.mentor_home_stage = clampi(home[3], 0, MentorHome.ROUTINE.size() - 1)
			map.mentor_home_wait = clampi(home[4], 0, 20)
			map.mentor_home_activity = home[5] if FieldObject.HOME_ACTIVITIES.has(home[5]) else -1
	# Old saves retained a defeated mentor's coordinates. New saves retain
	# only the zero-health marker so activation cannot recreate him.
	var saved_mentor_hp: Variant = data.get("mentor_battle_hp")
	if saved_mentor_hp is int and saved_mentor_hp == 0:
		map.remove_defeated_mentor()
	var kits: Variant = data.get("medkits", [])
	if not _array_of(kits, TYPE_VECTOR2I) or kits.size() > map.tiles.size():
		return {}
	for cell: Vector2i in kits:
		if not map.is_floor(cell) or map.portals.has(cell) or map.doors.has(cell):
			return {}
		map.medkits[cell] = true
	map.medkits_generated = bool(data.get("medkits_generated", false))
	var enemies: Array[EnemyState] = []
	var living_tiles := {}
	if map.is_floor(map.mentor_cell):
		living_tiles[map.mentor_cell] = 1
	for foe: Dictionary in data["enemies"]:
		if not foe.get("cell") is Vector2i or not map.is_surface(foe["cell"]) or map.object_at(foe["cell"]) != null or not foe.get("elite") is bool:
			return {}
		for field in ENEMY_FIELDS:
			if not foe.get(field) is int:
				return {}
		if foe["max_hp"] < 1 or foe["hp"] < 0 or foe["hp"] > foe["max_hp"] or foe["behavior"] < 0 or foe["behavior"] > int(EnemyState.Behavior.DEAD):
			return {}
		# A corpse doesn't stop the player from closing a door over its cell.
		if foe["hp"] > 0 and not map.is_floor(foe["cell"]):
			return {}
		var kind: Variant = foe.get("kind", EnemyProfile.Kind.SHIELD)
		if not kind is int:
			return {}
		var profile := (elite if foe["elite"] else regular) if kind == EnemyProfile.Kind.SHIELD else OutpostRoster.typed_profile(kind)
		var enemy: EnemyState
		if foe.has("outpost"):
			enemy = OutpostPopulation.restore(map, foe["cell"], foe["outpost"], balance)
			if enemy == null:
				return {}
			map.outpost_populated = true
		elif profile == null:
			return {}
		else:
			enemy = EnemyState.new(profile, foe["cell"], 1, foe["elite"], balance)
		if enemy.field_footprint() > 1:
			for tile in enemy.occupied_cells():
				if not map.is_surface(tile) or map.object_at(tile) != null or map.portals.has(tile) \
						or (foe["hp"] > 0 and (not map.is_floor(tile) or living_tiles.has(tile))):
					return {}
			var charge: Variant = foe.get("charge")
			if charge is Array and charge.size() == 2 and charge[0] is Vector2i and charge[1] is int \
					and DungeonMap.MOVE_DIRECTIONS.has(charge[0]):
				enemy.charge_heading = charge[0]
				enemy.charge_speed_bonus = clampi(charge[1], 0, EnemyState.CHARGE_MAX)
		if foe["hp"] > 0:
			for tile in enemy.occupied_cells():
				# Legacy single-cell records preserve historical overlap behaviour.
				if living_tiles.get(tile, 0) == 2:
					return {}
				living_tiles[tile] = enemy.field_footprint()
		for field in ENEMY_FIELDS:
			enemy.set(field, foe[field])
		enemy.restore_traits(foe.get("traits"))
		var remainder: Variant = foe.get("field_step_remainder", 0)
		enemy.field_step_remainder = clampi(remainder, 0, EnemyState.FIELD_STEP_UNIT - 1) if remainder is int else 0
		var stamina: Variant = foe.get("field_battle_stamina", -1)
		enemy.field_battle_stamina = clampi(stamina, -1, enemy.field_stamina_max()) if stamina is int else -1
		var patrol: Variant = foe.get("patrol")
		if patrol is Array and patrol.size() == 5 and patrol[0] is int and patrol[1] is bool \
				and patrol[2] is Vector2i and patrol[3] is Vector2i and patrol[4] is int:
			enemy.patrol_id = maxi(0, patrol[0])
			enemy.patrol_leader = patrol[1] and enemy.patrol_id > 0
			enemy.patrol_heading = patrol[2] if DungeonMap.MOVE_DIRECTIONS.has(patrol[2]) else Vector2i.ZERO
			if map.is_floor(patrol[3]) or map.door_at(patrol[3]) != null:
				enemy.patrol_target = patrol[3]
				enemy.patrol_memory = clampi(patrol[4], 0, SkeletonPatrols.MEMORY_TURNS)
			# The original five-slot patrol record implied a player trail.
			if enemy.patrol_memory > 0:
				enemy.field_focus = SkeletonPatrols.HERO_ID
				var trail: Variant = foe.get("trail")
				if trail is Array and trail.size() == 3 and trail[0] is int and trail[1] is Vector2i and trail[2] is bool:
					if trail[0] == SkeletonPatrols.RESIDENT_ID:
						enemy.field_focus = trail[0]
					if DungeonMap.MOVE_DIRECTIONS.has(trail[1]):
						enemy.trail_heading = trail[1]
					enemy.trail_searching = trail[2]
		enemies.append(enemy)
	map.npc_battle = NpcBattle.decode(data.get("npc_battle"), enemies, map)
	var cooldown: Variant = data.get("npc_battle_cooldown", 0)
	map.npc_battle_cooldown = clampi(cooldown, 0, NpcBattle.MAX_TURNS) if cooldown is int else 0
	return {"map": map, "enemies": enemies}


static func _array_of(value: Variant, element_type: int) -> bool:
	if not value is Array:
		return false
	for entry in value:
		if typeof(entry) != element_type:
			return false
	return true


static func _dictionary_of(value: Variant, key_type: int, value_type: int) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if typeof(key) != key_type or typeof(value[key]) != value_type:
			return false
	return true
