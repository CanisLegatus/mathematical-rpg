class_name NpcApproachFx
extends Node2D
## Short field-only tracks for NPC reinforcements, never player-standoff ribbons.

const FADE := 0.19
const ALLY := Color("#e7bd72")
const HOSTILE := Color("#e67c69")
var tracks: Array[Dictionary] = []
var _screen_sight: Callable


func _ready() -> void:
	set_process(false)


func trace(positions: PackedVector2Array, cells: Array[Vector2i], side: int,
		duration: float, can_show: Callable) -> void:
	if positions.size() < 2 or positions.size() != cells.size():
		return
	_screen_sight = can_show
	tracks.append({
		"points": positions, "cells": cells.duplicate(), "side": side,
		"age": 0.0, "duration": duration,
	})
	set_process(true)
	queue_redraw()


func clear() -> void:
	tracks.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	for i in range(tracks.size() - 1, -1, -1):
		var route := tracks[i]
		route["age"] += delta
		if float(route["age"]) >= float(route["duration"]) + FADE:
			tracks.remove_at(i)
	set_process(not tracks.is_empty())
	queue_redraw()


func visible_segments(track: Dictionary) -> PackedInt32Array:
	var cells: Array[Vector2i] = track["cells"]
	var points: PackedVector2Array = track["points"]
	var shown := PackedInt32Array()
	for i in range(1, cells.size()):
		# Never draw a half-vector that would reveal a destination in fog.
		if _screen_sight.call(cells[i - 1], points[i - 1]) and _screen_sight.call(cells[i], points[i]):
			shown.append(i)
	return shown


func _draw() -> void:
	for track in tracks:
		var points: PackedVector2Array = track["points"]
		var age: float = track["age"]
		var duration: float = track["duration"]
		var head := minf(1.0, age / duration) * float(points.size() - 1)
		var opacity := 1.0 - smoothstep(duration, duration + FADE, age)
		var tint := ALLY if int(track["side"]) == 0 else HOSTILE
		for i: int in visible_segments(track):
			var first := points[i - 1]
			var last := points[i]
			var along := first.direction_to(last)
			var sideways := along.orthogonal()
			var pulse := maxf(0.0, 1.0 - absf((float(i) - 0.5) - head) * 0.65)
			var shade := Color(tint, opacity * (0.13 + pulse * 0.49))
			var start := first.lerp(last, 0.15)
			var end := first.lerp(last, 0.86)
			draw_line(start, end, Color("#281925b3") * Color(1.0, 1.0, 1.0, opacity * pulse), 4.7, true)
			draw_line(start, end, shade, 2.3, true)
			var tip := first.lerp(last, 0.40 + 0.39 * pulse)
			var tail := tip - along * 5.0
			draw_polyline(PackedVector2Array([tail + sideways * 3.4, tip, tail - sideways * 3.4]),
				Color(tint, opacity * (0.20 + pulse * 0.72)), 1.65, true)
