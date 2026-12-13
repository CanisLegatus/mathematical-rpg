class_name AtlasSurface
extends Control
## Read-only cartography. Symbols, biome fills and linework render known data only.

signal territory_selected(at: Vector3i)

const WIDTH := 5
const BRASS := Color("#dcb56b")
const PALE := Color("#f6e5bb")
const QUIET := Color("#aa9d82")
const FOG := Color("#181c13")
const INK := Color("#11150e")
const BIOME_TINTS: Array[Color] = [
	Color("#c7b995"), Color("#75bfbd"), Color("#b7c786"), Color("#8faea0"),
	Color("#7caabd"), Color("#c7b372"), Color("#e0bd88"), Color("#b794b3"),
]
const FONT: Font = DungeonStyle.SERIF
const DISTRICT_INKS := {
	"military": Color("#958165"), "homes": Color("#9f754d"), "market": Color("#a18c58"),
	"library": Color("#9b9863"), "catacombs": Color("#688577"), "crypt": Color("#82718f"),
	"convoy": Color("#968367"), "cistern": Color("#5b8b92"), "pasture": Color("#777d51"),
	"waste": Color("#856753"), "ruins": Color("#89877e"),
}
const CELL_CAPTIONS := {
	"village": "Село", "market": "Торг", "approach": "Рубеж", "undercroft": "Ходы",
	"archive": "Архив", "convoy": "Обоз", "waterworks": "Вода",
}

var _world: WorldState
var _local := false
var _layer := 0
var _selected := Vector3i(-1, -1, -1)
var _sectors: Array[Dictionary] = []
var _explored: Dictionary = {}
var _in_sight: Dictionary = {}
var _remembered_doors: Dictionary = {}
var _local_bounds := Rect2()
var _focus := Vector2.ZERO
var _zoom := 1.0
var _fingers: Dictionary = {}
var _dragging := false
var _gesture := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(queue_redraw)


func synchronize(world: WorldState, z: int, chosen: Vector3i, local: bool, reset_local: bool) -> void:
	_world = world
	_layer = z
	_selected = chosen
	_local = local
	mouse_default_cursor_shape = CURSOR_DRAG if local else CURSOR_POINTING_HAND
	_sectors.clear()
	_explored.clear()
	_in_sight.clear()
	_remembered_doors.clear()
	if world != null:
		if local:
			_explored = world.explored_cells().duplicate()
			_in_sight = world.visible_cells().duplicate()
			_remembered_doors = world.remembered_doors().duplicate()
			_local_bounds = Rect2(Vector2(world.player.cell), Vector2.ONE)
			for cell: Vector2i in _explored:
				if world.map.is_surface(cell):
					_local_bounds = _local_bounds.merge(Rect2(Vector2(cell), Vector2.ONE))
			if reset_local:
				_focus = _local_bounds.get_center()
				_zoom = 1.0
		else:
			for y in range(WIDTH):
				for x in range(WIDTH):
					_sectors.append(world.atlas_sector(Vector3i(x, y, z)))
	_fingers.clear()
	_dragging = false
	_gesture = false
	queue_redraw()


func recenter() -> void:
	if _world != null and _local:
		_focus = Vector2(_world.player.cell) + Vector2(0.5, 0.5)
		# Return to a legible scale rather than leaving the hero as a speck.
		_zoom = maxf(1.0, _zoom)
		queue_redraw()


func _draw() -> void:
	if _world == null:
		return
	if _local:
		_draw_local()
	else:
		_draw_territories()


func _grid() -> Rect2:
	var square := maxf(40.0, minf(size.x - 26.0, size.y - 28.0))
	return Rect2(Vector2((size.x - square) * 0.5 + 6.0, (size.y - square) * 0.5 + 4.0), Vector2.ONE * square)


func _cell_rect(cell: Vector2i, grid: Rect2) -> Rect2:
	var unit := grid.size.x / float(WIDTH)
	return Rect2(grid.position + Vector2(cell) * unit, Vector2.ONE * unit)


func _draw_territories() -> void:
	if _sectors.size() != WIDTH * WIDTH:
		return
	var grid := _grid()
	var unit := grid.size.x / float(WIDTH)
	var center := grid.get_center()
	var radius := minf(grid.size.x * 0.60, size.x * 0.48)
	for scale_value: float in [1.0, 0.94]:
		draw_arc(center, radius * scale_value, 0, TAU, 96, Color(BRASS, 0.22), 1.0, true)
	for mark in range(24):
		var facing := Vector2.from_angle(float(mark) * TAU / 24.0)
		var inset := 7.0 if mark % 6 == 0 else 3.0
		draw_line(center + facing * (radius - inset), center + facing * radius, Color(BRASS, 0.43), 1.0, true)
	draw_rect(grid.grow(3), Color(BRASS, 0.70), false, 1)
	var north := Vector2(26.0, maxf(24, grid.position.y - 34.0))
	if grid.position.y > 55.0:
		_draw_compass(north)
	for y in range(WIDTH):
		for x in range(WIDTH):
			var cell := Vector2i(x, y)
			var rect := _cell_rect(cell, grid)
			var sector := _sectors[y * WIDTH + x]
			var status := int(sector.get("status", 0))
			var biome := int(sector.get("biome", -1))
			if status == 0:
				draw_rect(rect.grow(-1), Color(FOG, 0.88))
				_center_text(rect.get_center() + Vector2(0, 1), "?", clampi(int(unit * 0.30), 13, 23), QUIET)
			else:
				var base := Color("#302c1c")
				var tint := base.lerp(_tint(biome), 0.44 if status == 2 else 0.28)
				draw_rect(rect.grow(-1), tint)
				# Relief without a photograph: a thin pressed edge only on
				# known sectors, with a bright icon that reads over the fill.
				draw_line(rect.position + Vector2(2, 2), rect.position + Vector2(unit - 2, 2),
					tint.lightened(0.13), 1.2)
	# Draw the grid once after the fills; adjacent opaque cells must not
	# paint over half of a shared segment (especially at landscape scale).
	for index in range(WIDTH + 1):
		var offset := float(index) * unit
		draw_line(grid.position + Vector2(offset, 0), Vector2(grid.position.x + offset, grid.end.y), Color(BRASS, 0.46), 1.85, true)
		draw_line(grid.position + Vector2(0, offset), Vector2(grid.end.x, grid.position.y + offset), Color(BRASS, 0.46), 1.85, true)
	# Paint known routes above terrain and below the sector badges.
	for y in range(WIDTH):
		for x in range(WIDTH):
			var at := Vector3i(x, y, _layer)
			var sector := _sectors[y * WIDTH + x]
			if int(sector.get("status", 0)) == 0:
				continue
			var from := _cell_rect(Vector2i(x, y), grid).get_center()
			for linked: Vector3i in sector.get("links", []):
				if linked.z != _layer or linked.x < 0 or linked.y < 0 or linked.x >= WIDTH or linked.y >= WIDTH:
					continue
				var other := linked.y * WIDTH + linked.x
				if other <= y * WIDTH + x or int(_sectors[other].get("status", 0)) == 0:
					continue
				var destination := _cell_rect(Vector2i(linked.x, linked.y), grid).get_center()
				draw_line(from, destination, Color("#282025"), 6, true)
				draw_line(from, destination, BRASS, 2.4, true)
			var rect := _cell_rect(Vector2i(x, y), grid)
			_draw_sector_badge(rect, at, sector)
	if _selected.z == _layer and _selected.x >= 0 and _selected.x < WIDTH and _selected.y >= 0 and _selected.y < WIDTH:
		var frame := _cell_rect(Vector2i(_selected.x, _selected.y), grid).grow(-2.0)
		draw_rect(frame, Color("#1a1814"), false, 4)
		draw_rect(frame, Color("#f2c877"), false, 2)
	for i in range(WIDTH):
		var offset := unit * (float(i) + 0.5)
		_center_text(Vector2(grid.position.x + offset, grid.position.y - 10), str(i), 12, PALE)
		_center_text(Vector2(grid.position.x - 10, grid.position.y + offset), str(i), 12, PALE)


func _draw_sector_badge(rect: Rect2, at: Vector3i, sector: Dictionary) -> void:
	var center := rect.get_center()
	var unit := rect.size.x
	var biome := int(sector.get("biome", -1))
	var radius := unit * 0.285
	var plaque := _octagon(center, radius)
	draw_colored_polygon(plaque, Color("#252416"))
	_outline(plaque, Color("#e1bd79"), 1.25)
	var short_type := str(CELL_CAPTIONS.get(sector.get("district_kind", ""), ""))
	if short_type.is_empty():
		_biome_mark(center, radius * 0.58, biome, PALE)
	else:
		_center_text(center, short_type, clampi(int(unit * 0.16), 8, 14), PALE)
	var main := at == _world.coordinates
	if main:
		_diamond(rect.position + Vector2(unit * 0.80, unit * 0.21), maxf(3.0, unit * 0.088), Color("#ffde94"))
	elif int(sector.get("status", 0)) == 2:
		_diamond(rect.position + Vector2(unit * 0.80, unit * 0.21), maxf(2.5, unit * 0.054), Color("#ede0b6"))
	else:
		draw_arc(rect.position + Vector2(unit * 0.80, unit * 0.21), maxf(2.5, unit * 0.058), 0.0, TAU, 15, PALE, 1.2, true)
	var up := false
	var down := false
	for linked: Vector3i in sector.get("links", []):
		up = up or linked.z < at.z
		down = down or linked.z > at.z
	if up or down:
		var marker := "↑↓" if up and down else "↑" if up else "↓"
		var pos := center + Vector2(0, unit * 0.38)
		var span := unit * (0.44 if up and down else 0.36)
		draw_rect(Rect2(pos - Vector2(span * 0.5, 7), Vector2(span, 14)), Color("#211d19"))
		_center_text(pos, marker, clampi(int(unit * 0.23), 11, 16), PALE)


func _draw_local() -> void:
	if _explored.is_empty():
		_center_text(size * 0.5, "План появится после разведки", 14, QUIET)
		return
	var unit := _pixels_per_cell()
	var map := _world.map
	var tint := Color("#2a302f").lerp(_tint(map.biome), 0.25)
	var edges := PackedVector2Array()
	var thresholds := PackedVector2Array()
	var fog_edges := PackedVector2Array()
	for cell: Vector2i in _explored:
		if not map.is_surface(cell):
			continue
		var cell_rect := Rect2(_local_point(Vector2(cell)), Vector2.ONE * unit)
		if not cell_rect.grow(12).intersects(Rect2(Vector2.ZERO, size)):
			continue
		var fill := tint if map.room_index_at.has(cell) else Color("#303735")
		var district: String = map.district_at.get(cell, "")
		if DISTRICT_INKS.has(district):
			fill = fill.lerp(DISTRICT_INKS[district], 0.40)
		if map.object_at(cell) != null:
			fill = fill.darkened(0.18)
		draw_rect(cell_rect, fill.lightened(0.21) if _in_sight.has(cell) else fill)
		for dir in DungeonMap.DIRECTIONS:
			var adjacent := cell + dir
			var n := Vector2(dir)
			if _explored.has(adjacent) and map.is_surface(adjacent):
				# This is a traversable opening between a room and its corridor,
				# not an invented model of an open or closed door.
				if dir in [Vector2i.RIGHT, Vector2i.DOWN] and map.room_index_at.has(cell) != map.room_index_at.has(adjacent):
					var threshold := cell_rect.get_center() + n * unit * 0.5
					var span := n.orthogonal() * unit * 0.29
					thresholds.append(threshold - span)
					thresholds.append(threshold + span)
				continue
			var center := cell_rect.get_center() + n * unit * 0.5
			var tangent := n.orthogonal() * (unit * 0.5 + 0.6)
			if _explored.has(adjacent) or not map.contains(adjacent):
				edges.append(center - tangent)
				edges.append(center + tangent)
			else:
				# A chart ending at the fog is not proof of a solid wall.
				fog_edges.append(center - tangent * 0.62)
				fog_edges.append(center + tangent * 0.62)
	if not edges.is_empty():
		draw_multiline(edges, Color("#352420"), 5.0, true)
		draw_multiline(edges, Color("#dcb477"), 1.7, true)
	if not fog_edges.is_empty():
		draw_multiline(fog_edges, Color("#bd9d626f"), 1.35, true)
	if not thresholds.is_empty():
		draw_multiline(thresholds, Color("#32291f"), 3.2, true)
		draw_multiline(thresholds, Color("#e3c28a"), 1.0, true)
	for cell: Vector2i in _remembered_doors:
		if not _explored.has(cell):
			continue
		var point := _local_point(Vector2(cell) + Vector2(0.5, 0.5))
		if not Rect2(Vector2.ZERO, size).grow(-3).has_point(point):
			continue
		var door: DungeonDoor = map.doors[cell]
		var tangent := Vector2(door.axis).orthogonal() * clampf(unit * 0.45, 3.0, 9.0)
		var outward := Vector2(door.axis) * clampf(unit * 0.42, 3.0, 8.0)
		match _remembered_doors[cell]:
			DungeonDoor.State.LOCKED:
				draw_line(point - tangent, point + tangent, Color("#f0a584"), 2.4, true)
				_diamond(point, 3.0, BRASS)
			DungeonDoor.State.CLOSED:
				draw_line(point - tangent, point + tangent, Color("#f0a584"), 2.4, true)
			DungeonDoor.State.OPEN:
				draw_polyline(PackedVector2Array([point - tangent, point + tangent,
					point + tangent + outward]), BRASS, 1.4, true)
			DungeonDoor.State.BROKEN:
				draw_line(point - tangent, point - tangent * 0.48, QUIET, 1.7, true)
				draw_line(point + tangent * 0.40, point + tangent, QUIET, 1.7, true)
	var hero := _local_point(Vector2(_world.player.cell) + Vector2(0.5, 0.5))
	var hero_radius := clampf(unit * 0.46, 4.8, 10.0)
	var compass := Vector2(size.x - 27, 30)
	var occupied: Array[Rect2] = [
		Rect2(hero - Vector2.ONE * (hero_radius + 2.0), Vector2.ONE * (hero_radius * 2.0 + 4.0)),
		Rect2(compass - Vector2(15, 25), Vector2(30, 40)),
	]
	var gates: Array[Dictionary] = []
	var radius := clampf(unit * 0.40, 4.0, 9.0)
	for cell: Vector2i in map.portals:
		if not _explored.has(cell):
			continue
		var point := _local_point(Vector2(cell) + Vector2(0.5, 0.5))
		if not Rect2(Vector2.ZERO, size).grow(-8).has_point(point):
			continue
		var at: Vector3i = map.portals[cell]
		var direction := direction_label(_world.coordinates, at)
		var door_state: int = _remembered_doors.get(cell, DungeonDoor.State.OPEN)
		if door_state in [DungeonDoor.State.CLOSED, DungeonDoor.State.LOCKED]:
			direction += " · заперто" if door_state == DungeonDoor.State.LOCKED else " · закрыто"
		gates.append({"at": point, "caption": direction})
		occupied.append(Rect2(point - Vector2.ONE * (radius + 2.0), Vector2.ONE * (radius * 2.0 + 4.0)))
	for gate in gates:
		_draw_portal(gate["at"], gate["caption"], radius, occupied)
	_diamond(hero, hero_radius, Color("#f9d991"))
	_draw_compass(compass)


static func direction_label(from: Vector3i, to: Vector3i) -> String:
	if to.z < from.z:
		return "↑ Верх"
	if to.z > from.z:
		return "↓ Низ"
	if to.x < from.x:
		return "← Запад"
	if to.x > from.x:
		return "→ Восток"
	if to.y < from.y:
		return "↑ Север"
	if to.y > from.y:
		return "↓ Юг"
	return "•"


func _draw_portal(pos: Vector2, caption: String, radius: float, occupied: Array[Rect2]) -> void:
	var vertical := caption == "↑ Верх" or caption == "↓ Низ"
	if vertical:
		draw_rect(Rect2(pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), INK)
		for r in range(3):
			var offset := float(r - 1) * radius * 0.54
			draw_line(pos + Vector2(-radius * 0.62, offset), pos + Vector2(radius * 0.62, offset), PALE, 1.45, true)
		draw_rect(Rect2(pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), BRASS, false, 1.1)
	else:
		_diamond(pos, radius, BRASS)
	var label_size := 11
	var width := FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x + 12.0
	var offsets: Array[Vector2] = [Vector2(0, -radius - 11.0), Vector2(0, radius + 11.0),
		Vector2(width * 0.5 + radius + 6.0, 0), Vector2(-width * 0.5 - radius - 6.0, 0),
		Vector2(0, -radius - 29.0), Vector2(0, radius + 29.0)]
	for offset in offsets:
		var text_center := pos + offset
		text_center.x = clampf(text_center.x, width * 0.5 + 3.0, size.x - width * 0.5 - 3.0)
		text_center.y = clampf(text_center.y, 10.0, size.y - 10.0)
		var label := Rect2(text_center - Vector2(width * 0.5, 8), Vector2(width, 16))
		var blocked := false
		for obstacle in occupied:
			if label.grow(0.75).intersects(obstacle):
				blocked = true
				break
		if blocked:
			continue
		occupied.append(label)
		var pin := (pos - text_center).clamp(-label.size * 0.5, label.size * 0.5) + text_center
		draw_line(pos + (pin - pos).normalized() * radius, pin, Color(BRASS, 0.77), 1.0, true)
		draw_rect(label, Color("#1c1917"))
		draw_rect(label, Color(BRASS, 0.66), false, 1)
		_center_text(text_center, caption, label_size, PALE)
		return


func _draw_compass(pos: Vector2) -> void:
	draw_circle(pos, 13, Color("#232321"), true, -1.0, true)
	draw_arc(pos, 13, 0.0, TAU, 36, Color(BRASS, 0.64), 1.0, true)
	draw_line(pos - Vector2(11, 0), pos + Vector2(11, 0), Color(BRASS, 0.39), 1)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -11), pos + Vector2(2.7, 1), pos + Vector2(-2.7, 1)]), BRASS)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(0, 10), pos + Vector2(2.7, 1), pos + Vector2(-2.7, 1)]), QUIET)
	_center_text(pos - Vector2(0, 19), "С", 10, PALE)


func _octagon(center: Vector2, radius: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i in range(8):
		var angle := (float(i) + 0.5) * TAU / 8.0
		polygon.append(center + Vector2.from_angle(angle) * radius)
	return polygon


func _outline(vertices: PackedVector2Array, color: Color, width: float) -> void:
	var closed := vertices.duplicate()
	closed.append(closed[0])
	draw_polyline(closed, color, width, true)


func _diamond(center: Vector2, radius: float, color: Color) -> void:
	var item := PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius])
	draw_colored_polygon(item, color)
	_outline(item, Color("#3d2c20"), 1.1)


func _biome_mark(center: Vector2, r: float, biome: int, color: Color) -> void:
	var shape := PackedVector2Array()
	var lines := PackedVector2Array()
	match biome:
		RoomCatalog.Biome.STARTER: # Keep
			shape = PackedVector2Array([Vector2(-1, 0.88), Vector2(-1, -0.63), Vector2(-0.56, -0.63), Vector2(-0.56, -0.26),
				Vector2(-0.25, -0.26), Vector2(-0.25, -0.80), Vector2(0.25, -0.80), Vector2(0.25, -0.26),
				Vector2(0.56, -0.26), Vector2(0.56, -0.63), Vector2(1, -0.63), Vector2(1, 0.88)])
			lines = PackedVector2Array([Vector2(-0.24, 0.85), Vector2(-0.24, 0.27), Vector2(-0.24, 0.27),
				Vector2(0.24, 0.27), Vector2(0.24, 0.27), Vector2(0.24, 0.85)])
		RoomCatalog.Biome.SALT: # Crystal
			shape = PackedVector2Array([Vector2(0, -1.0), Vector2(0.78, -0.25), Vector2(0.47, 0.86),
				Vector2(-0.47, 0.86), Vector2(-0.78, -0.25)])
			lines = PackedVector2Array([Vector2(0, -1), Vector2(0.26, -0.18), Vector2(0.26, -0.18),
				Vector2(0, 0.86), Vector2(-0.78, -0.25), Vector2(0.78, -0.25)])
		RoomCatalog.Biome.ARCHIVE: # Leaf
			shape = PackedVector2Array([Vector2(-0.66, 0.62), Vector2(-0.77, -0.03), Vector2(-0.36, -0.58),
				Vector2(0.91, -0.88), Vector2(0.60, 0.27), Vector2(-0.04, 0.66)])
			lines = PackedVector2Array([Vector2(-0.88, 0.90), Vector2(0.55, -0.56), Vector2(-0.18, 0.19), Vector2(-0.25, -0.27)])
		RoomCatalog.Biome.COPPER: # Brass mechanism
			for i in range(12):
				var radius := 0.93 if i % 2 == 0 else 0.74
				shape.append(Vector2.from_angle(float(i) * TAU / 12.0) * radius)
			draw_arc(center, r * 0.38, 0.0, TAU, 20, color, 1.35, true)
		RoomCatalog.Biome.SPACEX: # Satellite with two panels
			draw_rect(Rect2(center + Vector2(-0.28, -0.40) * r, Vector2(0.56, 0.80) * r), color, false, 1.2)
			draw_rect(Rect2(center + Vector2(-1.04, -0.22) * r, Vector2(0.61, 0.44) * r), color, false, 1.2)
			draw_rect(Rect2(center + Vector2(0.43, -0.22) * r, Vector2(0.61, 0.44) * r), color, false, 1.2)
			lines = PackedVector2Array([Vector2(-0.43, 0), Vector2(0.43, 0), Vector2(0, -0.40), Vector2(0, -0.90)])
		RoomCatalog.Biome.BEAVER: # Dam
			shape = PackedVector2Array([Vector2(-1, 0.78), Vector2(-0.55, -0.77), Vector2(0.55, -0.77), Vector2(1, 0.78)])
			lines = PackedVector2Array([Vector2(-0.69, -0.24), Vector2(0.69, -0.24), Vector2(-0.83, 0.28), Vector2(0.83, 0.28)])
		RoomCatalog.Biome.LUMBER: # Barn
			shape = PackedVector2Array([Vector2(-0.94, 0.80), Vector2(-0.94, -0.16), Vector2(-0.60, -0.64),
				Vector2(0, -0.96), Vector2(0.60, -0.64), Vector2(0.94, -0.16), Vector2(0.94, 0.80)])
			lines = PackedVector2Array([Vector2(-0.35, 0.77), Vector2(-0.35, 0.04), Vector2(-0.35, 0.04), Vector2(0.35, 0.04),
				Vector2(0.35, 0.04), Vector2(0.35, 0.77), Vector2(-0.35, 0.04), Vector2(0.35, 0.77)])
		_: # Mist
			for row in range(3):
				var y := (float(row) - 1.0) * 0.58
				var mist := PackedVector2Array()
				for x in range(12):
					var along := lerpf(-0.95, 0.95, float(x) / 11.0)
					mist.append(center + Vector2(along, y + sin(along * PI + float(row)) * 0.13) * r)
				draw_polyline(mist, color, 1.45, true)
	if not shape.is_empty():
		for i in range(shape.size()):
			shape[i] = center + shape[i] * r
		_outline(shape, color, 1.4)
	if not lines.is_empty():
		for i in range(lines.size()):
			lines[i] = center + lines[i] * r
		draw_multiline(lines, color, 1.15, true)


func _center_text(spot: Vector2, caption: String, points: int, color: Color) -> void:
	var extent := FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var baseline := (FONT.get_ascent(points) - FONT.get_descent(points)) * 0.5
	draw_string(FONT, spot + Vector2(-extent.x * 0.5, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


static func _tint(biome: int) -> Color:
	return BIOME_TINTS[biome] if biome >= 0 and biome < BIOME_TINTS.size() else Color.WHITE


func _local_point(tile: Vector2) -> Vector2:
	return size * 0.5 + (tile - _focus) * _pixels_per_cell()


func _pixels_per_cell() -> float:
	var available := size - Vector2(52.0, 56.0)
	var fit := minf(available.x / maxf(4.0, _local_bounds.size.x), available.y / maxf(4.0, _local_bounds.size.y))
	return clampf(fit, 2.0, 50.0) * _zoom


func _limit_focus() -> void:
	_focus = _focus.clamp(_local_bounds.position - Vector2.ONE, _local_bounds.end + Vector2.ONE)


func _zoom_at(at: Vector2, ratio: float) -> void:
	var tile := _focus + (at - size * 0.5) / _pixels_per_cell()
	_zoom = clampf(_zoom * ratio, 0.70, 5.0)
	_focus = tile - (at - size * 0.5) / _pixels_per_cell()
	_limit_focus()
	queue_redraw()


func _select_at(pointer: Vector2) -> void:
	var grid := _grid()
	if not grid.has_point(pointer):
		return
	var cell := Vector2i(floori((pointer.x - grid.position.x) * float(WIDTH) / grid.size.x),
		floori((pointer.y - grid.position.y) * float(WIDTH) / grid.size.y))
	territory_selected.emit(Vector3i(cell.x, cell.y, _layer))


func _gui_input(event: InputEvent) -> void:
	if _world == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
			if _fingers.size() > 1:
				_gesture = true
		elif _fingers.has(event.index):
			if not _local and not _gesture and not event.canceled:
				_select_at(event.position)
			_fingers.erase(event.index)
			if _fingers.is_empty():
				_gesture = false
		accept_event()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var previous: Vector2 = _fingers[event.index]
		_fingers[event.index] = event.position
		_gesture = true
		if _local:
			if _fingers.size() == 1:
				_focus -= (event.position - previous) / _pixels_per_cell()
			elif _fingers.size() == 2:
				for other_id: int in _fingers:
					if other_id != event.index:
						var other: Vector2 = _fingers[other_id]
						_focus -= (event.position - previous) * 0.5 / _pixels_per_cell()
						_zoom_at((event.position + other) * 0.5,
							event.position.distance_to(other) / maxf(1.0, previous.distance_to(other)))
						break
			_limit_focus()
			queue_redraw()
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and _local
			if event.pressed and not _local:
				_select_at(event.position)
			accept_event()
		elif _local and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, 1.16 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.16)
			accept_event()
	elif event is InputEventMouseMotion and _dragging and _local:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_dragging = false
			return
		_focus -= event.relative / _pixels_per_cell()
		_limit_focus()
		queue_redraw()
		accept_event()
