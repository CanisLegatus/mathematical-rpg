extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var image := Image.create_empty(256, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color("#da8d44"))
	var fixture_art := AtlasTexture.new()
	fixture_art.atlas = ImageTexture.create_from_image(image)
	fixture_art.region = Rect2(128, 0, 128, 128)
	var glow := GradientTexture2D.new()
	var torch := AmbientAnimations.fixture(fixture_art, RoomCatalog.Biome.STARTER, true, 32.0, glow)
	torch.position = Vector2(32, 32)
	root.add_child(torch)
	var light: Sprite2D = torch.get_child(0)
	var base: Sprite2D = torch.get_child(1)
	var flame := torch.get_child(2)
	flame.set_process(false)
	var fixed := base.texture
	var pixels := fixed.get_image()
	_expect(pixels.get_size() == Vector2i(128, 128), "standalone bracket retained atlas sizing")
	_expect(pixels.get_pixel(64, 20).a == 0.0, "baked flame excluded above lip")
	_expect(pixels.get_pixel(64, 94).is_equal_approx(Color("#da8d44")), "bracket remains exactly the same")
	var source_after := fixture_art.get_image()
	_expect(source_after.get_pixel(64, 20).is_equal_approx(Color("#da8d44")), "source atlas was not altered")
	flame._process(0.04)
	var last := light.modulate.a
	flame._process(0.04)
	_expect(absf(light.modulate.a - last) > 0.001 and absf(light.modulate.a - last) < 0.081, "smooth glow changes without a step")
	_expect(base.texture == fixed and base.position == Vector2.ZERO, "the body is fixed while flame moves")
	torch.position = Vector2(-10000, -10000)
	last = light.modulate.a
	flame._process(0.04)
	_expect(light.modulate.a == last, "offscreen flame leaves redraw and light alone")

	for biome in [RoomCatalog.Biome.COPPER, RoomCatalog.Biome.SPACEX]:
		var vent := AmbientAnimations.fixture(fixture_art, biome, false, 32.0)
		root.add_child(vent)
		var rotor := vent.get_child(1)
		_expect(rotor.parts.size() == 1, "vent has one centered rotor")
		_expect(Vector2(rotor.parts[0][1], rotor.parts[0][2]) == Vector2.ZERO, "rotor and fixture share a fixed pivot")
		_expect(vent.get_child(0).texture == fixture_art, "housing uses unchanged original art")
		if biome == RoomCatalog.Biome.COPPER:
			_expect(rotor.rotor != null, "Copper turns the authored rotor, not a flat replacement")
			var cut: Image = rotor.rotor.get_image()
			_expect(cut.get_pixel(64, 64).a == 0.0 and cut.get_pixel(6, 6).a == 0.0,
				"Mask leaves the painted hub and housing stationary")
			_expect(cut.get_pixel(84, 64).a > 0.95, "Painted blade copies the original pixels")

		vent.queue_free()

	var checks: Array[Vector2i] = [Vector2i(0, 7), Vector2i(1, 5), Vector2i(2, 10), Vector2i(3, 0), Vector2i(4, 11)]
	for b in checks:
		var overlay := AmbientAnimations.object_effect(b.x, b.y, Vector2(128, 64))
		_expect(overlay != null, "functional room prop has an animation: %s" % b)
		if overlay != null:
			root.add_child(overlay)
			_expect(overlay.footprint == Vector2(128, 64), "effect respects actual scene footprint")
			overlay.queue_free()
	_expect(AmbientAnimations.object_effect(RoomCatalog.Biome.STARTER, 2, Vector2(64, 64)) == null,
		"inert barrel has no effect node")
	await process_frame
	await process_frame
	print("Ambient cycle verification: %d failures." % failures)
	quit(failures)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("Ambient: " + label)
