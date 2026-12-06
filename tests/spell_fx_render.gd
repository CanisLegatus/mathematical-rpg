extends SceneTree
## Timeline and cancellation regression. Add --capture after -- in a graphical
## run to save representative PNG frames (no external image compositing).

const FX = preload("res://game/ui/knowledge_spell_fx.gd")
const CAPTURE_DIR := "/tmp/krpg-knowledge-spell-fx"
var _fx: KnowledgeSpellFX
var _strikes: Array[Vector2] = []
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_fx = FX.new()
	root.add_child(_fx)
	_fx.meteor_impact.connect(_on_impact)
	var crowd: Array[Vector2] = []
	for i in 15:
		crowd.append(Vector2(155.0 + i % 6 * 35.0, 157.0 + floorf(float(i) / 6.0) * 35.0))
	_fx.meteor(crowd)
	_fx.set_process(false)
	_fx._process(FX.METEOR_FIRST_CONTACT - 0.01)
	_check(_strikes.is_empty(), "Pre-contact must not flash grounded results")
	_fx._process(0.02)
	_check(_strikes == [crowd[0]], "First impact hits the first target's exact ground anchor")
	_fx._process(FX.METEOR_LAST_CONTACT)
	_check(_strikes == crowd, "A long frame still emits all 15 impacts in order and without dropping targets")
	_fx._process(FX.METEOR_SECONDS)
	_check(not _fx.is_processing() and _fx._points.is_empty(), "Finish releases every meteor anchor")
	_strikes.clear()
	_fx.meteor(crowd)
	_fx.heal(Vector2(55, 190))
	_fx.set_process(false)
	_fx._process(FX.HEAL_SECONDS)
	_check(_strikes.is_empty() and _fx._points.is_empty(), "Starting healing cancels the old meteor volley")
	if "--capture" in OS.get_cmdline_user_args():
		await _capture()
	_fx.queue_free()
	await process_frame
	await process_frame
	if _failed == 0:
		print("KNOWLEDGE_SPELL_FX_OK")
	quit(int(_failed > 0))


func _on_impact(index: int, point: Vector2) -> void:
	_check(index == _strikes.size(), "Impact must have the target's original index")
	_strikes.append(point)


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(CAPTURE_DIR)
	root.size = Vector2i(640, 400)
	root.content_scale_size = root.size
	var backdrop := Sprite2D.new()
	backdrop.texture = load("res://assets/backdrop.png") as Texture2D
	if backdrop.texture == null:
		_check(false, "Graphical capture needs editor import")
		return
	backdrop.centered = false
	backdrop.scale = Vector2(640.0, 400.0) / backdrop.texture.get_size()
	root.add_child(backdrop)
	root.move_child(backdrop, 0)
	var heal_point := Vector2(178, 299)
	var targets: Array[Vector2] = [Vector2(350, 282), Vector2(432, 309), Vector2(530, 248)]
	_fx.heal(heal_point, 1.15)
	_fx.set_process(false)
	_fx._process(0.43)
	await _save_frame("heal")
	_strikes.clear()
	_fx.meteor(targets, 1.2)
	_fx.set_process(false)
	_fx._process(0.275)
	await _save_frame("trajectory")
	_fx._process(0.179)
	await _save_frame("impacts")
	_fx._process(0.16)
	await _save_frame("debris")
	_fx.clear()
	backdrop.queue_free()


func _save_frame(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame != null and frame.save_png(CAPTURE_DIR.path_join(label + ".png")) == OK, "Could not capture frame: " + label)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error(message)
