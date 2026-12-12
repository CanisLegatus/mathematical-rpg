class_name FieldEncounterRoutes
extends Node2D
## Short route ribbons under the sprites and under fog. Each animated arrow
## follows an already-validated map path; this layer never steers actors.

var ribbons: Array[PackedVector2Array] = []
var friendly_ribbons: Array[PackedVector2Array] = []
var _age := 0.0


func _ready() -> void:
	set_process(false)


func show_routes(paths: Array[PackedVector2Array], allies: Array[PackedVector2Array] = []) -> void:
	ribbons.assign(paths)
	friendly_ribbons.assign(allies)
	_age = 0.0
	set_process(not ribbons.is_empty() or not friendly_ribbons.is_empty())
	queue_redraw()


func clear() -> void:
	ribbons.clear()
	friendly_ribbons.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	_draw_side(ribbons, false)
	_draw_side(friendly_ribbons, true)


func _draw_side(routes: Array[PackedVector2Array], allied: bool) -> void:
	var edge := Color("#153f42e8") if allied else Color("#421b24e8")
	var core := Color("#45c2b0") if allied else Color("#d13840")
	var shine := Color("#b5fad9") if allied else Color("#ff7d73")
	var arrow := Color("#b3fadb") if allied else Color("#ffa68a")
	for i in range(routes.size()):
		var path := routes[i]
		var pulse := 0.5 + 0.5 * sin(TAU * (_age * 1.15 - float(i) * 0.12))
		core.a = 0.47 + pulse * 0.34
		shine.a = 0.22 + pulse * 0.38
		arrow.a = 0.52 + pulse * 0.42
		draw_polyline(path, edge, 8.0, true)
		draw_polyline(path, core, 5.2, true)
		draw_polyline(path, shine, 1.0, true)
		for j in range(1, path.size()):
			var from := path[j - 1]
			var to := path[j]
			var forward := from.direction_to(to)
			var side := forward.orthogonal()
			var lead := from.lerp(to, fposmod(_age * 1.6 + float(j) * 0.21, 0.62) + 0.19)
			var tail := lead - forward * 5.8
			draw_colored_polygon(PackedVector2Array([lead + forward * 3.2, tail + side * 4.1,
				tail + forward * 2.0, tail - side * 4.1]), arrow)
