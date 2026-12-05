shader_type canvas_item;
render_mode unshaded;

// The paper is a full-bleed scan. Its grain and the silhouette are independent,
// so no part of the old cutout or its background can bleed through at corners.
uniform vec2 panel_size = vec2(400.0, 620.0);
uniform bool parchment = true;

void fragment() {
	vec2 native_size = 1.0 / TEXTURE_PIXEL_SIZE;
	float panel_aspect = panel_size.x / panel_size.y;
	float material_aspect = native_size.x / native_size.y;
	float ratio = panel_aspect / material_aspect;
	vec2 coverage = vec2(min(1.0, ratio), min(1.0, 1.0 / ratio));
	vec3 grain = texture(TEXTURE, vec2(0.5) + (UV - vec2(0.5)) * coverage).rgb;

	vec2 pixel = (UV - vec2(0.5)) * panel_size;
	float radius = parchment ? 16.0 : 11.0;
	vec2 q = abs(pixel) - (panel_size * 0.5 - vec2(radius + 2.2));
	float edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	float waviness = sin(dot(pixel, vec2(0.123, 0.209))) * 0.34
		+ sin(dot(pixel, vec2(0.76, 1.3))) * 0.23;
	edge += waviness * (parchment ? 1.0 : 0.48);
	float aa = max(fwidth(edge) * 0.6, 0.43);
	float opacity = 1.0 - smoothstep(-aa, aa, edge);
	float rim = smoothstep(-1.75 - aa, -1.75 + aa, edge);
	float patina = smoothstep(-14.0, -0.5, edge) * (parchment ? 0.17 : 0.07);
	vec3 edge_ink = parchment ? vec3(0.27, 0.175, 0.087) : vec3(0.64, 0.53, 0.35);
	vec3 aged = mix(grain, parchment ? vec3(0.40, 0.26, 0.13) : edge_ink, patina);
	COLOR = vec4(mix(aged, edge_ink, rim), opacity);
}
