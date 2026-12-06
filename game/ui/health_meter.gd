class_name HealthMeter
extends ProgressBar
## The full bar remains at base health. Recoverable gaps are plain charcoal;
## diagonal marks and a bright divider distinguish the injury-locked tail.

class WoundOverlay extends Control:
	var locked := 0.0
	var arcane := false

	func _draw() -> void:
		if locked <= 0.0 or size.x < 4.0 or size.y < 3.0:
			return
		var bottom := size.y - 1.0
		var right := size.x - 1.0
		var left := maxf(1.0, right - locked * (size.x - 2.0))
		draw_rect(Rect2(left, 1.0, right - left, bottom - 1.0), Color("#281a50") if arcane else Color("#451a29"))
		for i in range(floori(left), ceili(size.x + size.y), 5):
			var x := float(i)
			var start_x := clampf(x, left, right)
			var end_x := clampf(x + bottom - 1.0, left, right)
			if end_x > start_x:
				draw_line(Vector2(start_x, bottom - (start_x - x)), Vector2(end_x, bottom - (end_x - x)), Color("#9a81e9") if arcane else Color("#cd726e"), 1.0, true)
		draw_line(Vector2(left, 0), Vector2(left, size.y), Color("#c1a8ff") if arcane else Color("#ffa28a"), 1.5, true)


var _overlay := WoundOverlay.new()
var _effective := 1


func _init() -> void:
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.resized.connect(_overlay.queue_redraw)
	show_percentage = false
	mouse_filter = MOUSE_FILTER_IGNORE


static func make(tint: Color, height: int, arcane := false) -> HealthMeter:
	var bar := HealthMeter.new()
	bar._overlay.arcane = arcane
	bar.custom_minimum_size.y = height
	bar.add_theme_stylebox_override("fill", DungeonStyle.box(tint, Color.TRANSPARENT, 0))
	bar.add_theme_stylebox_override("background", DungeonStyle.box(Color("#282732"), Color("#443748"), 0))
	return bar


func set_health(amount: int, maximum: int, cap: int) -> void:
	max_value = maxi(1, maximum)
	_effective = clampi(cap, 1, int(max_value))
	value = clampi(amount, 0, _effective)
	_overlay.locked = float(int(max_value) - _effective) / max_value
	_overlay.queue_redraw()


static func amount_text(amount: int, maximum: int, cap: int) -> String:
	return "%d/%d · −%d" % [amount, cap, maximum - cap] if cap < maximum else "%d/%d" % [amount, maximum]
