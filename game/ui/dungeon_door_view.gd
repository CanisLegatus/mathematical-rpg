class_name DungeonDoorView
extends Node2D
## Baked top-down sprite parts; simulation state changes on a turn, while
## the visible hinge and splinters animate in ordinary wall-clock time.

signal kicked(world_direction: Vector2)
signal winding_up(world_direction: Vector2)

const ART_SIZE := 128
const OPEN_ANGLE := PI * 0.48
const SWING_SECONDS := 0.28
const ART: Texture2D = preload("res://assets/rooms/dungeon-doors.png")
const OPEN_SFX: AudioStream = preload("res://assets/sfx/door-open.wav")
const CLOSE_SFX: AudioStream = preload("res://assets/sfx/door-close.wav")

var _frame := Sprite2D.new()
var _hinge := Node2D.new()
var _leaf := Sprite2D.new()
var _family: int
var _cell: Vector2i
var _burst: DoorBurst
var _transition: Tween
var _lock_badge := Label.new()
var _foley: AudioStreamPlayer
var _state := -1


func setup(door: DungeonDoor, biome: int, tile_size: float) -> void:
	_cell = door.cell
	_family = 0
	if biome in [RoomCatalog.Biome.ARCHIVE, RoomCatalog.Biome.BEAVER, RoomCatalog.Biome.LUMBER]:
		_family = 1
	elif biome in [RoomCatalog.Biome.COPPER, RoomCatalog.Biome.SPACEX]:
		_family = 2
	scale = Vector2.ONE * (tile_size / ART_SIZE)
	# Canonical frame runs left to right, with travel along the doorway's Y axis.
	rotation = PI * 0.5 if door.axis.x != 0 else 0.0
	_frame.texture = _part(_family, 0)
	_leaf.texture = _part(_family, 1)
	_hinge.position = Vector2(-43, 0)
	_leaf.position = -_hinge.position
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_frame)
	add_child(_hinge)
	_hinge.add_child(_leaf)
	_lock_badge.text = "◆"
	_lock_badge.add_theme_font_size_override("font_size", 22)
	_lock_badge.add_theme_color_override("font_color", Color("#ffe39c"))
	_lock_badge.add_theme_color_override("font_outline_color", Color("#221710"))
	_lock_badge.add_theme_constant_override("outline_size", 5)
	_lock_badge.position = Vector2(-11, -16)
	_lock_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lock_badge)
	sync(door, false)


func sync(door: DungeonDoor, animate: bool = true, hit_direction := Vector2.ZERO, hero_struck := true) -> void:
	var next := door.state
	var open_side := Vector2(door.swing_direction).rotated(-rotation)
	var opened_angle := OPEN_ANGLE if open_side.y > 0 else -OPEN_ANGLE
	if next == _state:
		return
	var before := _state
	_state = next
	_lock_badge.visible = next == DungeonDoor.State.LOCKED
	if _transition != null and _transition.is_valid():
		_transition.kill()
	_leaf.visible = next != DungeonDoor.State.BROKEN
	if not animate or before < 0:
		_hinge.rotation = opened_angle if next == DungeonDoor.State.OPEN else 0.0
		return
	if next == DungeonDoor.State.BROKEN:
		# Use the recorded approach rather than the hero's new position,
		# which is already the door cell when simulation reaches this frame.
		if hit_direction.is_zero_approx():
			_hinge.rotation = 0.0
			return
		var flight := hit_direction.rotated(-rotation).normalized()
		_burst = DoorBurst.new()
		_burst.z_index = 1
		_burst.setup(ART, _family, flight, rotation, hash(_cell))
		if hero_struck:
			_burst.impacted.connect(func() -> void: kicked.emit(flight.rotated(rotation)))
		add_child(_burst)
		if hero_struck:
			winding_up.emit(flight.rotated(rotation))
		return
	if next == DungeonDoor.State.OPEN or before == DungeonDoor.State.OPEN:
		_play_foley(OPEN_SFX if next == DungeonDoor.State.OPEN else CLOSE_SFX)
	_transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var goal := opened_angle if next == DungeonDoor.State.OPEN else 0.0
	_transition.tween_property(_hinge, "rotation", goal, SWING_SECONDS)


func _play_foley(stream: AudioStream) -> void:
	if _foley == null:
		_foley = AudioStreamPlayer.new()
		_foley.volume_db = -5.0
		add_child(_foley)
	_foley.stream = stream
	_foley.play()


static func _part(row: int, column: int) -> AtlasTexture:
	var part := AtlasTexture.new()
	part.atlas = ART
	part.region = Rect2(column * ART_SIZE, row * ART_SIZE, ART_SIZE, ART_SIZE)
	part.filter_clip = true
	return part
