shader_type canvas_item;

float lantern(vec2 uv, vec2 point, vec2 radius, float phase) {
	vec2 gap = (uv - point) / radius;
	float flash = 0.72 + 0.14 * sin(TIME * 6.1 + phase) + 0.09 * sin(TIME * 9.7 + phase * 2.3) + 0.05 * sin(TIME * 19.5);
	return exp(-dot(gap, gap) * 2.7) * flash;
}

void fragment() {
	vec2 flame = (UV - vec2(0.123, 0.069)) / vec2(0.030, 0.050);
	float live = exp(-dot(flame, flame) * 2.4);
	vec2 ripple = vec2(sin(TIME * 12.0 + UV.y * 150.0), cos(TIME * 9.0 + UV.x * 91.0));
	vec4 art = texture(TEXTURE, UV + ripple * live * vec2(0.0026, 0.0009));
	float light = lantern(UV, vec2(0.119, 0.085), vec2(0.135, 0.22), 0.8);
	light += 0.72 * lantern(UV, vec2(0.48, 0.214), vec2(0.075, 0.12), 2.4);
	light += 0.78 * lantern(UV, vec2(0.93, 0.205), vec2(0.083, 0.15), 3.2);
	light += 0.25 * lantern(UV, vec2(0.43, 0.77), vec2(0.30, 0.36), 1.7);
	art.rgb += light * vec3(0.12, 0.063, 0.009);
	COLOR = art;
}
