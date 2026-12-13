class_name ExpeditionTopology
extends RefCounted
## Grows a sparse walkable graph first; room coordinates and corridors follow it.
## The lattice provides planar routing lanes, not a fully occupied room grid.


static func plan(geometry: Array[Dictionary], biome_key: String, phase: int,
		rng: RandomNumberGenerator, dice: Dictionary = {}) -> Dictionary:
	var mixed := not dice.is_empty()
	var count := geometry.size()
	var slots: Array[Vector2i] = [Vector2i.ZERO]
	var occupied: Dictionary[Vector2i, int] = {Vector2i.ZERO: 0}
	var links: Array[Vector2i] = []
	var linked: Dictionary[Vector2i, bool] = {}
	var degree: Array[int] = []
	degree.resize(count)
	degree.fill(0)
	var style := "" if mixed else _pick_style(biome_key, rng)
	var reserved_leaves := mini(2, maxi(0, count - 2))
	var branch_start := maxi(2, count - rng.randi_range(3, 5))
	var loop_rate := _loop_bias(biome_key) + phase * 0.06
	var branch_bias: float = dice.get("branching", 0.5)
	var bend_bias: float = dice.get("bend", 0.5)
	var aspect: float = dice.get("aspect", 0.0)
	var spread: float = dice.get("spacing", 0.5)
	if mixed:
		reserved_leaves = mini(1 + floori(float(dice["blind"]) * 3.0), maxi(0, count - 3))
		loop_rate = clampf(loop_rate * 0.26 + float(dice["braid"]) * 0.79, 0.05, 0.92)
	# A deliberately closed detour may span 4, 6 or 8 chambers in either
	# orientation, then the growth algorithm adds offshoots on any side.
	if (not dice.has("civic_rooms") and count >= 6 and count - reserved_leaves >= 4
			and (style == "detour" or rng.randf() < loop_rate * (0.50 if mixed else 0.45))):
		var dim_a := rng.randi_range(1, 2)
		var dim_b := rng.randi_range(1, 2)
		while 2 * (dim_a + dim_b) > count - reserved_leaves:
			if dim_a > 1:
				dim_a -= 1
			else:
				dim_b -= 1
		var forward: Vector2i = DungeonMap.DIRECTIONS[rng.randi_range(0, 3)]
		var side := Vector2i(-forward.y, forward.x) * (1 if rng.randi_range(0, 1) == 1 else -1)
		var legs: Array[Vector2i] = [forward, side, -forward, -side]
		var leg_lengths: Array[int] = [dim_a, dim_b, dim_a, dim_b]
		var cursor := Vector2i.ZERO
		for leg in range(legs.size()):
			for step in range(leg_lengths[leg]):
				var parent := slots.size() - 1
				cursor += legs[leg]
				if cursor == Vector2i.ZERO:
					_add_link(links, linked, degree, parent, 0)
				else:
					occupied[cursor] = slots.size()
					slots.append(cursor)
					_add_link(links, linked, degree, parent, slots.size() - 1)
	var heading := Vector2i.ZERO
	while slots.size() < count:
		var child := slots.size()
		var branching := child >= branch_start or style == "junctions"
		if mixed:
			branching = rng.randf() < branch_bias
		var best_score := -999999
		var best_parent := -1
		var best_slot := Vector2i.ZERO
		for parent in range(mini(child, count - reserved_leaves)):
			if degree[parent] >= 4:
				continue
			for direction in DungeonMap.DIRECTIONS:
				var p := slots[parent] + direction
				if occupied.has(p):
					continue
				var score := rng.randi_range(0, 28)
				var radius := maxi(absi(p.x), absi(p.y))
				score -= maxi(0, radius - 3) * 17
				if mixed:
					var loose_radius := lerpf(1.3, 3.9, spread)
					score -= roundi(maxf(0.0, float(radius) - loose_radius) * 20.0)
					score += roundi(aspect * float(absi(p.x) - absi(p.y)) * 2.8)
					var is_newest := parent == child - 1
					if branching:
						var fork := 1.0 if degree[parent] == 2 else 0.53 if degree[parent] == 3 else 0.0
						score += roundi(32.0 * fork * branch_bias)
					elif is_newest:
						score += roundi(19.0 + 29.0 * (1.0 - branch_bias))
						score += roundi((0.42 - bend_bias) * (18.0 if direction == heading else -14.0))
				elif branching:
					score += 25 if degree[parent] == 2 else 7 if degree[parent] == 3 else 0
					if parent == 0 and style == "junctions":
						score += 5
					# Haul traffic favors four-way junctions. Outcast side
					# branches prefer recent rooms and turn off the main course.
					if biome_key == "lumber" and degree[parent] == 3:
						score += 26
					elif biome_key == "outcast" and parent >= branch_start - 2:
						score += 7 if direction != heading else 0
				elif parent == child - 1:
					score += 36 if style == "meander" else 24
					score -= 13 if direction == heading else 0
					if biome_key == "outcast":
						score += 8
						score -= 12 if direction == heading else 0
				if score > best_score:
					best_score = score
					best_parent = parent
					best_slot = p
		if best_parent < 0:
			# The non-terminal subgraph always has an outer frontier, but reserve
			# a deterministic fallback if future style constraints remove it.
			for parent in range(child):
				for direction in DungeonMap.DIRECTIONS:
					var trial := slots[parent] + direction
					if not occupied.has(trial):
						best_parent = parent
						best_slot = trial
						break
				if best_parent >= 0:
					break
		heading = best_slot - slots[best_parent]
		occupied[best_slot] = child
		slots.append(best_slot)
		_add_link(links, linked, degree, best_parent, child)

	# Unexpected neighboring rooms need not connect. Occasional links here
	# are real alternate routes, not an automatic connection to every cell.
	var spare: Array[Vector2i] = []
	for a in range(count - reserved_leaves):
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			var b: int = occupied.get(slots[a] + direction, -1)
			if b < 0 or b >= count - reserved_leaves:
				continue
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if not linked.has(edge):
				spare.append(edge)
	var extra := 0
	while not spare.is_empty():
		var pair: Vector2i = spare.pop_at(rng.randi_range(0, spare.size() - 1))
		var limit := 2 + phase if not mixed else roundi(float(count) * (0.14 + 0.38 * loop_rate))
		if extra >= limit:
			break
		if rng.randf() <= loop_rate:
			_add_link(links, linked, degree, pair.x, pair.y)
			extra += 1
	var terminals: Array[int] = []
	for i in range(count):
		if degree[i] == 1:
			terminals.append(i)
	return _place(geometry, slots, links, terminals, style, biome_key, rng, dice)


static func _add_link(links: Array[Vector2i], used: Dictionary[Vector2i, bool], degree: Array[int],
		a: int, b: int) -> void:
	var pair := Vector2i(mini(a, b), maxi(a, b))
	if used.has(pair):
		return
	links.append(pair)
	used[pair] = true
	degree[a] += 1
	degree[b] += 1


static func _loop_bias(biome_key: String) -> float:
	match biome_key:
		"starter": return 0.27
		"salt": return 0.22
		"archive": return 0.40
		"copper": return 0.53
		"spacex": return 0.44
		"beaver": return 0.48
		"lumber": return 0.43
		"outcast": return 0.36
		_: return 0.35


## Chance of a second walkable shoulder along a nonterminal corridor.
## The caller always leaves dead-end branches narrow.
static func wide_corridor_probability(biome_key: String) -> float:
	match biome_key:
		"lumber": return 0.78
		"outcast": return 0.16
		_: return 0.38


static func _pick_style(biome_key: String, rng: RandomNumberGenerator) -> String:
	if biome_key == "lumber":
		var roll := rng.randi_range(0, 99)
		return "junctions" if roll < 67 else "detour" if roll < 88 else "meander"
	if biome_key == "outcast":
		var roll := rng.randi_range(0, 99)
		return "meander" if roll < 63 else "detour" if roll < 92 else "junctions"
	# Preserve the original sampler and RNG sequence for the first six biomes.
	var styles: Array[String] = ["meander", "junctions", "detour"]
	return styles[rng.randi_range(0, styles.size() - 1)]


static func _place(geometry: Array[Dictionary], slots: Array[Vector2i], links: Array[Vector2i],
		terminals: Array[int], style: String, biome_key: String, rng: RandomNumberGenerator,
		dice: Dictionary) -> Dictionary:
	var lo := Vector2i.ZERO
	var hi := Vector2i.ZERO
	for slot in slots:
		lo = lo.min(slot)
		hi = hi.max(slot)
	var columns := PackedInt32Array()
	columns.resize(hi.x - lo.x + 1)
	var rows := PackedInt32Array()
	rows.resize(hi.y - lo.y + 1)
	for i in range(slots.size()):
		var grid := slots[i] - lo
		var s: Vector2i = geometry[i]["size"]
		columns[grid.x] = maxi(columns[grid.x], s.x + 4)
		rows[grid.y] = maxi(rows[grid.y], s.y + 4)
	var x_origins := _origins(columns, style, biome_key, rng, dice, 1)
	var y_origins := _origins(rows, style, biome_key, rng, dice, -1)
	var bounds: Array[Rect2i] = []
	var bands: Array[Rect2i] = []
	for i in range(slots.size()):
		var grid := slots[i] - lo
		var s: Vector2i = geometry[i]["size"]
		var origin := Vector2i(x_origins[grid.x], y_origins[grid.y])
		var band := Vector2i(columns[grid.x], rows[grid.y])
		bands.append(Rect2i(origin, band))
		var slack := band - s
		# Off-center rooms have real tile offsets within the irregular bands.
		origin += Vector2i(rng.randi_range(1, slack.x - 1), rng.randi_range(1, slack.y - 1))
		bounds.append(Rect2i(origin, s))
	var map_size := Vector2i(x_origins[-1] + columns[-1] + 4, y_origins[-1] + rows[-1] + 4)
	var result := {
		"bounds": bounds, "size": map_size, "slots": slots, "links": links,
		"terminals": terminals,
	}
	if dice.is_empty():
		result["style"] = style
	else:
		result["bands"] = bands
	return result


static func _origins(sizes: PackedInt32Array, style: String, biome_key: String,
		rng: RandomNumberGenerator, dice: Dictionary, axis_sign: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var cursor := 4
	for width in sizes:
		result.append(cursor)
		var gap: int
		if dice.is_empty():
			gap = rng.randi_range(8 if biome_key == "lumber" else 7, 16 if biome_key == "outcast" else 13)
			if style == "meander" and rng.randf() < (0.42 if biome_key == "outcast" else 0.28):
				gap += rng.randi_range(2, 5)
		else:
			var spread: float = dice["spacing"]
			var bias := float(dice["aspect"]) * float(axis_sign) * 2.7
			var local_jitter := rng.randf_range(-2.2, 3.3) * spread
			gap = clampi(roundi(lerpf(0.4, 17.0, pow(spread, 1.45)) + bias + local_jitter), 0, 23)
		cursor += width + gap
	return result
