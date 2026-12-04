class_name RoomGeometry
extends RefCounted
## Seeded fields sampled independently of type selection. There are no room maps.


static func sample(profile: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var minimum: Vector2i = profile["minimum"]
	var maximum: Vector2i = profile["maximum"]
	var dimensions: Array[Vector2i] = []
	for y in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			var aspect := float(x) / float(y)
			if aspect >= float(profile["aspect_min"]) and aspect <= float(profile["aspect_max"]):
				dimensions.append(Vector2i(x, y))
	var size: Vector2i = profile["preferred"] if dimensions.is_empty() else dimensions[rng.randi_range(0, dimensions.size() - 1)]
	var shapes: Array = profile["shapes"]
	var shape: String = shapes[rng.randi_range(0, shapes.size() - 1)]
	var clearance: int = profile["clearance"]
	var swap: bool = size.y > size.x and profile["motif"] != "transit"
	var frame := Vector2i(size.y, size.x) if swap else size
	var notch_y := rng.randi_range(2, maxi(2, floori(frame.y * 0.52)))
	var lane_min := maxi(2, notch_y) if shape == "l" else 2
	var lane_max := maxi(lane_min, frame.y - clearance - 2)
	var lane_y := rng.randi_range(lane_min, lane_max)
	var passage_x := rng.randi_range(1, maxi(1, frame.x - clearance - 1))
	var cuts := Vector2i(rng.randi_range(2, maxi(2, floori(frame.x * 0.52))), notch_y)
	var hole_end := Vector2i(frame.x - 4, frame.y - 4)
	var hole_size := Vector2i(rng.randi_range(1, maxi(1, frame.x - 8)), rng.randi_range(1, maxi(1, frame.y - 8)))
	var hole_start := Vector2i(rng.randi_range(4, maxi(4, hole_end.x - hole_size.x)), rng.randi_range(4, maxi(4, hole_end.y - hole_size.y)))
	return {
		"size": size, "frame": frame, "shape": shape, "swap": swap, "clearance": clearance,
		"flip_x": rng.randi_range(0, 1) == 1, "flip_y": rng.randi_range(0, 1) == 1,
		"lane_y": lane_y, "passage_x": passage_x, "cuts": cuts,
		"chamfers": Vector4i(rng.randi_range(0, 2), rng.randi_range(1, 3), rng.randi_range(0, 2), rng.randi_range(1, 3)),
		"bay_x": rng.randi_range(0, maxi(0, frame.x - 4)), "bay_width": rng.randi_range(3, 5),
		"bay_depth": rng.randi_range(2, 3), "hole": Rect2i(hole_start, hole_size),
	}


static func classify(plan: Dictionary, offset: Vector2i) -> int:
	# Return 0=no floor, 1=furnishable floor, 2=protected walkable floor.
	var size: Vector2i = plan["frame"]
	var p := Vector2i(offset.y, offset.x) if plan["swap"] else offset
	if plan["flip_x"]:
		p.x = size.x - 1 - p.x
	if plan["flip_y"]:
		p.y = size.y - 1 - p.y
	var shape: String = plan["shape"]
	var lane: int = plan["lane_y"]
	var clearance: int = plan["clearance"]
	var cuts: Vector2i = plan["cuts"]
	if shape == "ring":
		var hole: Rect2i = plan["hole"]
		if hole.has_point(p):
			return 0
		return 2 if hole.grow(clearance).has_point(p) else 1
	if p.y >= lane and p.y < lane + clearance:
		return 2
	var axis_y := p.y - lane
	match shape:
		"alcove":
			return int(p.x >= clampi(cuts.x, 2, 4) or (axis_y >= -2 and axis_y < clearance + 1))
		"cross":
			var arm: int = plan["passage_x"]
			var shoulder := maxi(1, floori(size.y * 0.12))
			return int((p.x >= arm and p.x < mini(size.x, arm + clearance + 1)) or (axis_y >= -shoulder and axis_y < clearance + shoulder))
		"l":
			return int(p.x >= cuts.x or p.y >= cuts.y)
		"narrow":
			var bay: int = plan["bay_x"]
			var width: int = plan["bay_width"]
			var depth: int = plan["bay_depth"]
			var in_bay := (p.x >= bay and p.x < bay + width) or (p.x >= size.x - bay - width and p.x < size.x - bay)
			return int((in_bay and axis_y >= -depth and axis_y < clearance + depth) or (axis_y >= -1 and axis_y < clearance + 1))
		"chamfer":
			var dx := size.x - 1 - p.x
			var dy := size.y - 1 - p.y
			var corners: Vector4i = plan["chamfers"]
			return int(p.x + p.y >= corners.x and dx + p.y >= corners.y and p.x + dy >= corners.z and dx + dy >= corners.w)
		_:
			return 1
