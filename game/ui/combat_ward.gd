class_name CombatWard
extends Control
## Painted in the target rig's own coordinates, so both aura and seal follow
## lunges, camera movement, recoil and stack expansion.

const COLORS := [Color.TRANSPARENT, Color("#93dcff"), Color("#dfa5ff"), Color("#ffda82")]
var kind := 0
var age := 0.0


static func set_for(rig: Control, value: int) -> void:
	var aura := rig.get_node_or_null("WardSeal") as CombatWard
	if aura == null:
		if value == 0:
			return
		aura = CombatWard.new()
		aura.name = "WardSeal"
		aura.mouse_filter = MOUSE_FILTER_IGNORE
		rig.add_child(aura)
		aura.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if aura.kind != value:
		aura.kind = value
		aura.age = 0.0
		aura.visible = value != 0
		aura.set_process(aura.visible)
		aura.queue_redraw()


func _process(delta: float) -> void:
	age += delta
	queue_redraw()


func _draw() -> void:
	if not kind:
		return
	var tint: Color = COLORS[kind]
	var pulse := 0.72 + 0.16 * sin(age * 3.5)
	var radius := size.y * (0.51 + 0.12 * exp(-age * 9.0))
	var center := size * Vector2(0.5, 0.51)
	draw_set_transform(center, 0, Vector2(0.78, 1.0))
	draw_circle(Vector2.ZERO, radius, Color(tint, pulse * 0.12))
	draw_arc(Vector2.ZERO, radius, 0, TAU, 56, Color(tint, pulse * 0.24), 6, true)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 56, Color(tint, pulse), 1.6, true)
	draw_arc(Vector2.ZERO, radius - 4.0, age, age + 1.7, 22, tint, 1.4, true)
	draw_set_transform(center + Vector2(radius * 0.56, -radius * 0.63), 0)
	var seal := PackedVector2Array([Vector2(-10,-9), Vector2(0,-12), Vector2(10,-9), Vector2(9,3), Vector2(0,12), Vector2(-9,3), Vector2(-10,-9)])
	draw_colored_polygon(seal, Color("#181828"))
	draw_polyline(seal, tint, 2, true)
	# Physical: vertical rivet. Magic: diamond. Absolute: both.
	if kind != ShieldSkeletonDuel.Ward.PHYSICAL:
		draw_polyline(PackedVector2Array([Vector2(0,-6), Vector2(6,0), Vector2(0,6), Vector2(-6,0), Vector2(0,-6)]), tint, 1.5, true)
	if kind != ShieldSkeletonDuel.Ward.MAGICAL:
		draw_line(Vector2(0,-7), Vector2(0,7), tint, 2.5, true)
