extends Node
## A single ambient playlist for the whole game, independent of UI and SFX.

const TRACKS: Array[AudioStreamOggVorbis] = [
	preload("res://assets/audio/music/sirens.ogg"),
	preload("res://assets/audio/music/crystal.ogg"),
	preload("res://assets/audio/music/mysterious.ogg"),
]
const MUSIC_BUS: StringName = &"Music"

var _player: AudioStreamPlayer
var _playlist: Array[AudioStreamOggVorbis] = []
var _index := -1


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("ambient-smoke"):
		return
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, MUSIC_BUS)
	_playlist.assign(TRACKS)
	_playlist.shuffle()
	_player = AudioStreamPlayer.new()
	_player.bus = MUSIC_BUS
	_player.volume_db = -19.0
	_player.finished.connect(_next_track)
	add_child(_player)
	_next_track()


func _next_track() -> void:
	if _playlist.is_empty():
		return
	_index = (_index + 1) % _playlist.size()
	_player.stream = _playlist[_index]
	_player.play()


func stop() -> void:
	if is_instance_valid(_player):
		_player.stop()
		_player.stream = null
	_playlist.clear()


func _exit_tree() -> void:
	stop()
