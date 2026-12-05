class_name FieldEncounterRoutes
extends Node2D
## Short route ribbons under the sprites and under fog. Each animated arrow
## follows an already-validated map path; this layer never steers actors.

var ribbons: Array[PackedVector2Array] = []
var _age := 0.0


func _ready() -> void:
	set_process(false)


func show_routes(paths: Array[PackedVector2Array]) -> void:
	ribbons.assign(paths)
	_age = 0.0
	set_process(not ribbons.is_empty())
	queue_redraw()


func clear() -> void:
	ribbons.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	for i in range(ribbons.size()):
		var path := ribbons[i]
		var pulse := 0.5 + 0.5 * sin(TAU * (_age * 1.15 - float(i) * 0.12))
		draw_polyline(path, Color("#421b24e8"), 8.0, true)
		draw_polyline(path, Color(0.82, 0.22, 0.25, 0.47 + pulse * 0.34), 5.2, true)
		draw_polyline(path, Color(1.0, 0.49, 0.45, 0.22 + pulse * 0.38), 1.0, true)
		for j in range(1, path.size()):
			var from := path[j - 1]
			var to := path[j]
			var forward := from.direction_to(to)
			var side := forward.orthogonal()
			var lead := from.lerp(to, fposmod(_age * 1.6 + float(j) * 0.21, 0.62) + 0.19)
			var tail := lead - forward * 5.8
			draw_colored_polygon(PackedVector2Array([lead + forward * 3.2, tail + side * 4.1,
				tail + forward * 2.0, tail - side * 4.1]), Color(1.0, 0.65, 0.54, 0.52 + pulse * 0.42))
