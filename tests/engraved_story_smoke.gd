extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _layout(view: Control) -> void:
	root.add_child(view)
	view.theme = DungeonStyle.make_theme()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)

func _capture(name: String) -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png("/tmp/krpg-story-" + name + ".png") == OK, "Screenshot should save")

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(420, 840)
	var dialogue := ProfessorDialogue.new()
	_layout(dialogue)
	dialogue.present()
	await _capture("professor")
	_check(dialogue._choices.get_child(-1).get_global_rect().end.y < 840, "Full professor conversation at 420×840")
	dialogue.dismiss()
	var outpost := OutpostDialogue.new()
	_layout(outpost)
	outpost.present("merchant_magic")
	await _capture("merchant")
	_check(outpost._choices.get_child(-1).get_global_rect().end.y < 840, "Full merchant conversation at 420×840")
	var context := ResidentActionMenu.new()
	_layout(context)
	outpost.dismiss()
	context.show_context("Профессор Жульбэн", false, true)
	await _capture("context")
	_check(context._back.get_global_rect().end.y < 840, "Context fits")
	context.go_back()
	var interaction := ObjectInteraction.new()
	_layout(interaction)
	var shelf := FieldObject.new(RoomCatalog.Biome.STARTER, 0, FieldObject.HOME_BOOKSHELF, Rect2i(1,1,1,1))
	interaction.present(shelf, preload("res://assets/woodcut/home/bookshelf.png"))
	await _capture("shelf")
	_check(interaction._back.get_global_rect().end.y <= 840, "Object actions fit")
	interaction.inspect()
	await _capture("shelf-look")
	_check(interaction._description.text == FieldObject.HOME_DETAILS[4], "Bookshelf inspection preserved")
	interaction.dismiss()
	for dimension: Vector2i in [Vector2i(360, 640), Vector2i(800, 360)]:
		root.size = dimension
		outpost.present("merchant_magic")
		await _capture("portrait-" + str(dimension.x))
		var scroll := outpost._scroll
		_check(scroll.get_global_rect().end.y < dimension.y and scroll.get_global_rect().end.x < dimension.x, "Dialogue viewport inside " + str(dimension))
		scroll.scroll_vertical = 5000
		await process_frame
		_check(outpost._choices.get_child(-1).get_global_rect().end.y <= scroll.get_global_rect().end.y + 2, "All dialogue options reachable " + str(dimension))
		outpost.dismiss()
	print("ENGRAVED_STORY: ", failures, " failures")
	quit(1 if failures else 0)
