class_name AmbientAnimations
extends RefCounted
## Render-only effects. The fixed reference art, registration point and map
## collision are never animated. Only component light, particles and rotors move.

enum Fx { FLAME, FAN, VENT, BUBBLES, STEAM, EMBERS, WATER, PUMP, LED, GLINT, ELECTRIC, SCAN }

const AMBER := Color("#ffb55c")
const ORANGE := Color("#ff793b")
const ICE := Color("#53ddff")
const TEAL := Color("#61f5e1")
const RED := Color("#ff6756")
const VIOLET := Color("#cb92ff")
static var _torch_bases: Dictionary[int, Texture2D] = {}
static var _rotors: Dictionary[String, Texture2D] = {}


## The input texture is frame zero of the existing atlas, not an AnimatedSprite.
static func fixture(texture: Texture2D, biome: int, is_light: bool,
		cell_size: float, glow: Texture2D = null) -> Node2D:
	var root := Node2D.new()
	root.name = "AmbientFixture"
	# These local offsets come from the pivot of each approved sprite.
	var fx: Array = []
	if is_light:
		match biome:
			RoomCatalog.Biome.STARTER: fx = [[Fx.FLAME, 0.07, -0.015, 0.152, AMBER]]
			RoomCatalog.Biome.SALT: fx = [[Fx.FLAME, 0.0, 0.12, 0.069, AMBER]]
			RoomCatalog.Biome.ARCHIVE: fx = [[Fx.FLAME, 0.0, 0.04, 0.070, AMBER]]
			RoomCatalog.Biome.COPPER: fx = [[Fx.FLAME, 0.0, -0.015, 0.087, ICE]]
			RoomCatalog.Biome.SPACEX: fx = [[Fx.LED, 0.0, -0.015, 0.216, ICE]]
			RoomCatalog.Biome.BEAVER: fx = [[Fx.FLAME, 0.0, -0.06, 0.078, AMBER]]
			RoomCatalog.Biome.LUMBER: fx = [[Fx.FLAME, 0.0, -0.055, 0.067, AMBER]]
			RoomCatalog.Biome.OUTCAST: fx = [[Fx.GLINT, 0.0, -0.045, 0.121, Color("#abd8bd")]]
	else:
		match biome:
			RoomCatalog.Biome.STARTER: fx = [[Fx.WATER, 0.0, 0.31, 0.117, TEAL]]
			RoomCatalog.Biome.ARCHIVE: fx = [[Fx.GLINT, 0.24, -0.15, 0.105, AMBER]]
			RoomCatalog.Biome.SALT: fx = [[Fx.GLINT, 0.0, -0.15, 0.139, ICE]]
			RoomCatalog.Biome.COPPER: fx = [[Fx.FAN, 0.0, 0.0, 0.188, TEAL]]
			RoomCatalog.Biome.SPACEX: fx = [[Fx.VENT, 0.0, 0.0, 0.164, ICE]]
			RoomCatalog.Biome.BEAVER: fx = [[Fx.STEAM, 0.18, -0.30, 0.11, TEAL]]
			RoomCatalog.Biome.LUMBER: fx = [[Fx.STEAM, 0.0, -0.03, 0.090, AMBER]]
			RoomCatalog.Biome.OUTCAST: fx = [[Fx.STEAM, -0.04, -0.03, 0.14, Color("#bbc4d3")]]
	var light: Sprite2D = null
	if is_light and glow != null:
		light = Sprite2D.new()
		light.texture = glow
		light.modulate.a = 0.83
		root.add_child(light)
	var fixed := Sprite2D.new()
	fixed.texture = _torch_base(texture) if biome == RoomCatalog.Biome.STARTER and is_light else texture
	if fixed.texture != null:
		fixed.scale = Vector2.ONE * (cell_size / maxf(texture.get_width(), 1))
	root.add_child(fixed)
	var rotor: Texture2D = null
	if not is_light and biome == RoomCatalog.Biome.COPPER:
		rotor = _rotor_art(texture, 0.075, 0.237)
	var effect := Effect.new(Vector2.ONE * cell_size, fx, light, rotor)
	root.add_child(effect)
	return root


## Overlay on a separate node: callers draw the original FieldObject sprite first.
## Footprint is the final rendered width/height in world pixels, not source pixels.
static func object_effect(biome: int, kind: int, render_size: Vector2,
		tint: Color = Color.WHITE, source_art: Texture2D = null) -> Node2D:
	var fx := recipe(biome, kind, tint)
	if fx.is_empty():
		return null
	var rotor: Texture2D = null
	if biome == RoomCatalog.Biome.COPPER and kind == 2:
		rotor = _rotor_art(source_art, 0.101, 0.247)
	var overlay := Effect.new(render_size, fx, null, rotor)
	overlay.name = "AmbientObject"
	return overlay


static func _torch_base(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key := texture.get_instance_id()
	if _torch_bases.has(key):
		return _torch_bases[key]
	var image := texture.get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(texture.get_size()):
		return texture
	# Frame-zero bracket and brass cup live below this line. Remove the baked
	# flame; the independently drawn flame starts at the same fixed cup lip.
	var ymax := roundi(image.get_height() * 0.494)
	image.fill_rect(Rect2i(0, 0, image.get_width(), ymax), Color.TRANSPARENT)
	var base := ImageTexture.create_from_image(image)
	_torch_bases[key] = base
	return base


static func _rotor_art(texture: Texture2D, inner: float, outer: float) -> Texture2D:
	if texture == null:
		return null
	var key := str(texture.get_instance_id())
	if texture is AtlasTexture and texture.atlas != null and not texture.atlas.resource_path.is_empty():
		key = "%s/%s" % [texture.atlas.resource_path, texture.region]
	if _rotors.has(key):
		return _rotors[key]
	var image := texture.get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(texture.get_size()):
		return null
	image.convert(Image.FORMAT_RGBA8)
	var center := Vector2(image.get_size()) * 0.5
	var span := minf(center.x, center.y) * 2.0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var r := (Vector2(x + 0.5, y + 0.5) - center).length() / span
			var alpha := smoothstep(inner, inner + 0.007, r) * (1.0 - smoothstep(outer - 0.007, outer, r))
			var pixel := image.get_pixel(x, y)
			pixel.a *= alpha
			image.set_pixel(x, y, pixel)
	var result := ImageTexture.create_from_image(image)
	_rotors[key] = result
	return result


## Recipe entries are [effect, normalized x/y relative to sprite center,
## normalized radius, tint]. A static block has no recipe and consumes no tick.
static func recipe(biome: int, kind: int, _tint: Color = Color.WHITE) -> Array:
	match biome:
		RoomCatalog.Biome.STARTER:
			match kind:
				0: return [[Fx.FLAME, 0.32, -0.18, 0.042, AMBER]]
				6: return [[Fx.EMBERS, 0.17, 0.23, 0.13, ORANGE]]
				7: return [[Fx.BUBBLES, -0.015, -0.10, 0.093, AMBER],
					[Fx.STEAM, -0.02, -0.10, 0.146, AMBER], [Fx.EMBERS, -0.03, 0.21, 0.135, ORANGE]]
				8: return [[Fx.WATER, 0.0, 0.115, 0.187, TEAL]]
				10: return [[Fx.FLAME, 0.27, -0.225, 0.052, AMBER]]
				12: return [[Fx.FLAME, -0.27, -0.252, 0.052, AMBER], [Fx.FLAME, 0.29, -0.25, 0.048, AMBER]]
		RoomCatalog.Biome.SALT:
			match kind:
				2, 4: return [[Fx.GLINT, -0.055, -0.18, 0.155, ICE]]
				5, 14: return [[Fx.WATER, 0.0, -0.105 if kind == 5 else 0.015, 0.192, TEAL]]
				7: return [[Fx.FLAME, 0.0, -0.29, 0.036, AMBER],
					[Fx.FLAME, -0.28, 0.01, 0.036, AMBER], [Fx.FLAME, 0.28, 0.01, 0.036, AMBER],
					[Fx.FLAME, 0.0, 0.306, 0.036, AMBER]]
				8: return [[Fx.FLAME, -0.29, 0.006, 0.046, AMBER], [Fx.FLAME, 0.29, 0.006, 0.046, AMBER]]
				11, 15: return [[Fx.GLINT, 0.06, 0.08, 0.139, ICE]]
		RoomCatalog.Biome.ARCHIVE:
			match kind:
				0: return [[Fx.FLAME, 0.0, -0.27, 0.045, AMBER], [Fx.FLAME, -0.36, 0.02, 0.034, AMBER],
					[Fx.FLAME, 0.34, 0.02, 0.034, AMBER], [Fx.FLAME, 0.0, 0.30, 0.041, AMBER]]
				2: return [[Fx.FLAME, -0.24, -0.225, 0.044, AMBER], [Fx.FLAME, 0.22, -0.23, 0.045, AMBER]]
				8: return [[Fx.STEAM, -0.02, -0.09, 0.23, AMBER], [Fx.GLINT, 0.20, 0.15, 0.092, AMBER]]
				10: return [[Fx.WATER, 0.005, -0.075, 0.203, TEAL]]
				12: return [[Fx.FLAME, -0.29, -0.15, 0.045, AMBER], [Fx.FLAME, 0.29, -0.15, 0.043, AMBER]]
				15: return [[Fx.GLINT, 0.03, -0.06, 0.14, AMBER]]
		RoomCatalog.Biome.COPPER:
			match kind:
				0: return [[Fx.PUMP, -0.213, -0.12, 0.119, ICE], [Fx.PUMP, 0.214, -0.12, 0.119, ICE]]
				1: return [[Fx.WATER, -0.24, 0.325, 0.093, ICE], [Fx.WATER, 0.235, 0.325, 0.093, ICE]]
				2: return [[Fx.FAN, 0.0, 0.0, 0.286, TEAL]]
				3: return [[Fx.SCAN, 0.0, -0.055, 0.13, ICE], [Fx.LED, 0.24, -0.027, 0.09, AMBER]]
				4: return [[Fx.FLAME, -0.38, -0.29, 0.039, ICE], [Fx.FLAME, 0.38, -0.29, 0.039, ICE]]
				5: return [[Fx.EMBERS, 0.04, -0.03, 0.081, AMBER]]
				6: return [[Fx.SCAN, -0.22, -0.24, 0.122, ICE], [Fx.GLINT, 0.12, 0.005, 0.085, ICE]]
				7: return [[Fx.BUBBLES, -0.24, 0.055, 0.107, ICE], [Fx.BUBBLES, 0.250, 0.055, 0.107, ICE]]
				8: return [[Fx.EMBERS, 0.0, 0.021, 0.174, ORANGE], [Fx.STEAM, 0.0, -0.31, 0.125, AMBER]]
				9: return [[Fx.LED, 0.0, -0.32, 0.19, ICE], [Fx.ELECTRIC, 0.0, 0.005, 0.115, ICE]]
				10: return [[Fx.WATER, -0.125, 0.031, 0.084, TEAL], [Fx.WATER, 0.125, 0.031, 0.084, TEAL]]
				11: return [[Fx.GLINT, 0.0, 0.005, 0.1, ICE], [Fx.ELECTRIC, 0.0, 0.0, 0.135, ICE]]
				13: return [[Fx.FLAME, -0.37, -0.32, 0.038, ICE], [Fx.FLAME, 0.38, -0.32, 0.038, ICE]]
				14: return [[Fx.FAN, -0.273, 0.145, 0.106, AMBER], [Fx.FAN, 0.0, 0.145, 0.106, AMBER],
					[Fx.FAN, 0.273, 0.145, 0.106, AMBER]]
				15: return [[Fx.ELECTRIC, 0.0, -0.026, 0.278, ICE], [Fx.LED, 0.0, 0.288, 0.096, ICE]]
		RoomCatalog.Biome.SPACEX:
			match kind:
				0: return [[Fx.LED, 0.0, -0.37, 0.075, RED]]
				1: return [[Fx.LED, 0.0, 0.08, 0.085, ICE], [Fx.LED, -0.28, -0.31, 0.042, AMBER],
					[Fx.LED, 0.29, -0.31, 0.042, AMBER]]
				3: return [[Fx.GLINT, -0.25, -0.06, 0.068, ICE], [Fx.GLINT, 0.25, -0.04, 0.068, ICE]]
				5: return [[Fx.LED, -0.25, -0.025, 0.079, TEAL], [Fx.LED, 0.25, -0.025, 0.079, TEAL]]
				6, 9: return [[Fx.LED, 0.365, -0.02, 0.034, TEAL]]
				7: return [[Fx.LED, -0.265, -0.28, 0.059, AMBER], [Fx.LED, 0.265, -0.28, 0.059, AMBER],
					[Fx.LED, 0.0, -0.38, 0.094, ICE]]
				8: return [[Fx.LED, 0.30, -0.32, 0.059, AMBER]]
				10: return [[Fx.EMBERS, 0.05, 0.04, 0.177, AMBER]]
				11: return [[Fx.LED, -0.27, -0.14, 0.132, VIOLET], [Fx.LED, -0.27, 0.16, 0.131, TEAL],
					[Fx.LED, 0.0, -0.08, 0.129, VIOLET], [Fx.LED, 0.0, 0.14, 0.129, TEAL],
					[Fx.LED, 0.27, -0.14, 0.129, VIOLET], [Fx.LED, 0.27, 0.17, 0.129, TEAL]]
				12: return [[Fx.LED, -0.25, 0.144, 0.11, AMBER], [Fx.LED, 0.25, 0.145, 0.11, VIOLET]]
				13: return [[Fx.LED, 0.2, 0.11, 0.109, RED]]
				14: return [[Fx.ELECTRIC, 0.0, 0.045, 0.165, VIOLET], [Fx.GLINT, -0.06, -0.02, 0.137, ICE]]
				15: return [[Fx.WATER, 0.0, 0.14, 0.235, VIOLET], [Fx.SCAN, 0.0, -0.24, 0.129, ICE]]
		RoomCatalog.Biome.BEAVER:
			match kind:
				0: return [[Fx.WATER, 0.0, 0.24, 0.17, TEAL]]
				3: return [[Fx.BUBBLES, 0.0, -0.14, 0.12, ORANGE], [Fx.STEAM, 0.0, -0.14, 0.17, AMBER]]
				7: return [[Fx.GLINT, -0.13, -0.18, 0.074, AMBER]]
				8, 9: return [[Fx.WATER, 0.015, 0.06, 0.17, TEAL]]
				11: return [[Fx.GLINT, 0.08, -0.07, 0.095, ICE]]
				15: return [[Fx.WATER, 0.0, 0.19, 0.25, TEAL], [Fx.STEAM, -0.12, 0.04, 0.1, TEAL]]
		RoomCatalog.Biome.LUMBER:
			match kind:
				0, 3: return [[Fx.STEAM, 0.06, 0.11, 0.13, AMBER]]
				4: return [[Fx.GLINT, -0.14, 0.04, 0.1, AMBER]]
				6: return [[Fx.STEAM, 0.08, -0.3, 0.155, AMBER], [Fx.EMBERS, -0.04, 0.26, 0.11, ORANGE]]
				7: return [[Fx.GLINT, 0.04, 0.22, 0.15, Color("#889799")]]
				12: return [[Fx.FLAME, 0.25, -0.14, 0.045, AMBER]]
				13: return [[Fx.WATER, 0.05, 0.18, 0.14, ICE]]
		RoomCatalog.Biome.OUTCAST:
			var pale := Color("#a7cbb7")
			var cold := Color("#b2a1cf")
			match kind:
				0: return [[Fx.STEAM, 0.0, 0.12, 0.24, pale]]
				1, 4, 10: return [[Fx.WATER, 0.0, 0.14, 0.17, cold]]
				2, 5: return [[Fx.STEAM, 0.0, -0.04, 0.25, pale]]
				6: return [[Fx.GLINT, 0.0, -0.09, 0.16, cold]]
				7: return [[Fx.GLINT, 0.08, -0.16, 0.13, pale]]
				9: return [[Fx.STEAM, -0.02, -0.06, 0.176, pale]]
				11: return [[Fx.GLINT, 0.02, 0.06, 0.145, cold]]
				15: return [[Fx.GLINT, 0.0, -0.08, 0.24, pale], [Fx.STEAM, 0.02, 0.01, 0.18, cold]]
	return []


class Effect extends Node2D:
	const FOL := Color("#15202b")
	const CORE := Color("#fff1b1")
	var footprint: Vector2
	var parts: Array
	var light: Sprite2D
	var rotor: Texture2D
	var t := 0.0
	var draw_clock := 0.0
	var seed := 0.0

	func _init(render_size: Vector2, components: Array, light_node: Sprite2D, rotor_art: Texture2D = null) -> void:
		footprint = render_size
		parts = components
		light = light_node
		rotor = rotor_art
		set_process(not parts.is_empty())

	func _ready() -> void:
		var location := global_position
		var cell := Vector2i(location / 4.0)
		seed = float(posmod(hash(cell), 211)) * (TAU / 211.0)

	func _process(delta: float) -> void:
		t += delta
		draw_clock += delta
		if not is_visible_in_tree() or not _in_render_bounds():
			return
		if draw_clock < 1.0 / 30.0:
			return
		draw_clock = fmod(draw_clock, 1.0 / 30.0)
		if light != null:
			# No random samples or steps: a smooth continuous idle burn.
			light.modulate.a = 0.81 + 0.085 * sin(t * 11.0 + seed) + 0.045 * sin(t * 6.7 - seed)
		queue_redraw()

	func _in_render_bounds() -> bool:
		var transform := get_canvas_transform()
		var camera_at := transform * global_position
		var halo := maxf(footprint.x, footprint.y) + (54.0 if light != null else 16.0)
		var padding := halo * transform.get_scale().abs().length()
		return get_viewport_rect().grow(padding).has_point(camera_at)

	func _draw() -> void:
		var span := minf(footprint.x, footprint.y)
		for index in range(parts.size()):
			var part: Array = parts[index]
			var at := Vector2(float(part[1]), float(part[2])) * footprint
			var radius := float(part[3]) * span
			var hue: Color = part[4]
			var phase := seed + index * 2.317
			match int(part[0]):
				Fx.FLAME: _flame(at, radius, hue, phase)
				Fx.FAN: _fan(at, radius, hue, phase, false)
				Fx.VENT: _fan(at, radius, hue, phase, true)
				Fx.BUBBLES: _bubbles(at, radius, hue, phase)
				Fx.STEAM: _steam(at, radius, hue, phase)
				Fx.EMBERS: _embers(at, radius, hue, phase)
				Fx.WATER: _water(at, radius, hue, phase)
				Fx.PUMP: _pump(at, radius, hue, phase)
				Fx.LED: _led(at, radius, hue, phase)
				Fx.GLINT: _glint(at, radius, hue, phase)
				Fx.ELECTRIC: _electric(at, radius, hue, phase)
				Fx.SCAN: _scan(at, radius, hue, phase)

	func _flame(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var turn := sin(t * 9.4 + phase) * 0.30 + sin(t * 13.1 - phase) * 0.11
		var height := 1.24 + 0.19 * sin(t * 10.1 + phase)
		var pts := PackedVector2Array([at + Vector2(-0.49, -0.02) * r,
			at + Vector2(-0.71, -0.37) * r, at + Vector2(-0.31 + turn, -0.83) * r,
			at + Vector2(turn, -height) * r, at + Vector2(0.55 + turn, -0.67) * r,
			at + Vector2(0.59, -0.22) * r, at + Vector2(0.27, 0.10) * r])
		var glow := Color(hue, 0.10)
		draw_circle(at + Vector2(0.0, -0.46) * r, r * 0.77, glow, true, -1.0, true)
		draw_colored_polygon(pts, Color(hue, 0.94))
		var core := hue.lerp(CORE if hue.r > 0.8 else Color("#dcfbff"), 0.73)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-0.21, -0.02) * r,
			at + Vector2(-0.32, -0.24) * r, at + Vector2(turn * 0.53, -height * 0.61) * r,
			at + Vector2(0.36, -0.21) * r, at + Vector2(0.13, 0.075) * r]), core)

	func _fan(at: Vector2, r: float, hue: Color, phase: float, grill: bool) -> void:
		if rotor != null and not grill:
			# Spin only the original painted annulus. The housing and hub are
			# drawn by the static texture underneath this mask.
			draw_set_transform(at, fmod(t * 3.2 + phase, TAU))
			draw_texture_rect(rotor, Rect2(-footprint * 0.5, footprint), false)
			draw_set_transform(Vector2.ZERO)
			return
		draw_circle(at, r, Color(FOL, 0.96), true, -1.0, true)
		draw_arc(at, r * 0.93, 0.0, TAU, 30, Color(hue, 0.23), maxf(0.45, r * 0.069), true)
		var angle := fmod(t * (6.6 if grill else 4.8) + phase, TAU)
		for blade in range(5 if grill else 4):
			var a := angle + TAU * float(blade) / (5.0 if grill else 4.0)
			var blade_pts := PackedVector2Array([Vector2(0.12, -0.09), Vector2(0.37, -0.38),
				Vector2(0.77, -0.29), Vector2(0.83, -0.03), Vector2(0.57, 0.20), Vector2(0.20, 0.18)])
			for p in range(blade_pts.size()):
				blade_pts[p] = at + blade_pts[p].rotated(a) * r
			draw_colored_polygon(blade_pts, hue.darkened(0.27 if grill else 0.17))
			draw_line(blade_pts[1], blade_pts[2], hue.lightened(0.15), maxf(r * 0.042, 0.3), true)
		draw_circle(at, r * 0.21, hue.darkened(0.48), true, -1.0, true)
		draw_circle(at, r * 0.091, Color("#dad9ba"), true, -1.0, true)
		if grill:
			for n in [-0.57, -0.19, 0.19, 0.57]:
				var side := sqrt(0.88 * 0.88 - n * n) * r
				draw_line(at + Vector2(-side, n * r), at + Vector2(side, n * r),
					Color("#405665"), r * 0.18, true)

	func _bubbles(at: Vector2, r: float, hue: Color, phase: float) -> void:
		for i in range(4):
			var p := fposmod(t * (0.67 + 0.07 * i) + i * 0.234 + phase, 1.0)
			var pos := at + Vector2(sin(i * 5.19 + phase + 1.15 * p) * 0.63, 0.43 - p * 0.93) * r
			var opacity := sin(PI * p) * 0.68
			var width := lerpf(0.07, 0.24, p) * r
			draw_circle(pos, width, Color(hue, opacity * 0.15), true, -1.0, true)
			draw_arc(pos, width, 0.0, TAU, 14, Color(hue.lightened(0.37), opacity), 0.58, true)

	func _steam(at: Vector2, r: float, hue: Color, phase: float) -> void:
		for i in range(4):
			var p := fposmod(t * (0.39 + 0.05 * i) + i * 0.271 + phase * 0.24, 1.0)
			var move := Vector2(sin(t * 2.1 + i * 3.19 + phase) * p * 0.48, -0.2 - p * 1.6) * r
			var fade := pow(sin(p * PI), 1.7)
			var tone := Color("#dbe6e6").lerp(hue, 0.12)
			var pos := at + move + Vector2((i - 1.5) * r * 0.16, 0.0)
			for j in range(3):
				var s := lerpf(0.18, 0.46, p) * (1.0 - 0.22 * j)
				draw_circle(pos, r * s, Color(tone, 0.078 * fade), true, -1.0, true)

	func _embers(at: Vector2, r: float, hue: Color, phase: float) -> void:
		draw_circle(at, r * (0.52 + 0.077 * sin(t * 9.0 + phase)), Color(hue, 0.14), true, -1.0, true)
		for i in range(5):
			var p := fposmod(t * (0.4 + 0.062 * i) + i * 0.207 + phase, 1.0)
			var move := Vector2(sin(phase + i * 2.679 + t * 1.5) * (0.53 + 0.2 * p), -p * 0.96) * r
			draw_circle(at + move, maxf(0.34, r * 0.059 * (1.23 - p)),
				Color(hue.lightened(0.44), sin(PI * p) * 0.92), true, -1.0, true)

	func _water(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var segments := 26
		for i in range(3):
			var p := fposmod(t * 0.46 + i / 3.0 + phase, 1.0)
			var pts := PackedVector2Array()
			for s in range(segments + 1):
				var angle := TAU * float(s) / segments
				var scale := r * (0.21 + 0.73 * p) * (1.0 + 0.04 * sin(angle * 3.0 + t * 4.0))
				pts.append(at + Vector2(cos(angle), sin(angle) * 0.62) * scale)
			draw_polyline(pts, Color(hue, sin(PI * p) * (1.0 - 0.44 * p) * 0.41), 0.65, true)

	func _pump(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var stroke := sin(t * 4.3 + phase) * 0.39 * r
		var pos := at + Vector2(0.0, stroke)
		draw_rect(Rect2(at - Vector2(r * 0.16, r * 0.67), Vector2(r * 0.32, r * 1.34)),
			Color("#153542a0"))
		draw_line(at - Vector2(0.0, 0.63 * r), pos, Color("#9fc1c6"), maxf(0.67, r * 0.16), true)
		draw_circle(pos, r * 0.43, Color("#172a34"), true, -1.0, true)
		draw_arc(pos, r * 0.37, 0.0, TAU, 18, Color(hue, 0.63), maxf(r * 0.09, 0.5), true)
		_bubbles(at + Vector2(r * 0.39, r * 0.19), r * 0.64, hue, phase + 1.1)

	func _led(at: Vector2, r: float, hue: Color, phase: float) -> void:
		for i in range(6):
			var quick := 4.0 + i % 3
			var fade := 0.32 + pow(0.5 + 0.5 * sin(t * quick + phase + i * 3.1), 2.0) * 0.68
			var pos := at + Vector2((i - 2.5) * r * 0.30, sin(float(i) * 7.3) * r * 0.105)
			draw_circle(pos, r * 0.24, Color(hue, 0.15 * fade), true, -1.0, true)
			draw_rect(Rect2(pos - Vector2(r * 0.105, r * 0.084), Vector2(r * 0.21, r * 0.168)),
				Color(hue.lightened(0.13), fade))

	func _glint(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var p := fposmod(t * 0.36 + phase, 1.0)
		var opacity := pow(sin(PI * p), 4.0) * 0.68
		var pos := at + Vector2(sin(phase + p) * 0.46, (p - 0.52) * 0.82) * r
		draw_circle(pos, r * 0.40, Color(hue, opacity * 0.20), true, -1.0, true)
		var tone := Color(hue.lightened(0.55), opacity)
		draw_line(pos - Vector2(0.52, 0.0) * r, pos + Vector2(0.52, 0.0) * r, tone, 0.57, true)
		draw_line(pos - Vector2(0.0, 0.70) * r, pos + Vector2(0.0, 0.70) * r, tone, 0.57, true)

	func _electric(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var p := fposmod(t * 0.76 + phase, 1.0)
		var opacity := pow(sin(PI * p), 2.25)
		var points := PackedVector2Array()
		for i in range(13):
			var x := i / 6.0 - 1.0
			var y := (sin(t * 13.0 + i * 1.48 + phase) * 0.32 +
				sin(t * 18.0 - i * 3.11) * 0.13) * sin(PI * i / 12.0)
			points.append(at + Vector2(x, y) * r)
		draw_polyline(points, Color(hue, opacity * 0.36), maxf(1.0, r * 0.23), true)
		draw_polyline(points, Color(hue.lightened(0.53), opacity * 0.82), 0.75, true)

	func _scan(at: Vector2, r: float, hue: Color, phase: float) -> void:
		var p := sin(t * 2.6 + phase)
		var pos := at + Vector2(0.0, p * r * 0.32)
		draw_line(pos - Vector2(r * 0.88, 0.0), pos + Vector2(r * 0.88, 0.0), Color(hue, 0.20), 1.40, true)
		draw_line(pos - Vector2(r * 0.87, 0.0), pos + Vector2(r * 0.87, 0.0),
			Color(hue.lightened(0.24), 0.67), 0.51, true)
