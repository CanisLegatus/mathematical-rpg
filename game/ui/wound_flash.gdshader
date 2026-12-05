shader_type canvas_item;
render_mode unshaded, blend_mix;

void fragment() {
	vec2 edge_distance = min(UV, 1.0 - UV);
	float edge = 1.0 - smoothstep(0.0, 0.23, min(edge_distance.x * 0.87, edge_distance.y));
	float corner = pow(clamp(2.0 * length(UV - vec2(0.5)) - 0.35, 0.0, 1.0), 2.0);
	float ember = 1.0 - smoothstep(0.0, 0.085, min(edge_distance.x, edge_distance.y));
	COLOR = vec4(vec3(0.87 + 0.13 * ember, 0.023 + 0.12 * ember, 0.058), max(0.72 * edge, 0.78 * corner) * COLOR.a);
}
