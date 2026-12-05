shader_type canvas_item;
render_mode unshaded, blend_mix;

// RG store the previous and current opacity. B means this cell has never
// been explored, so its underlying tiles must never appear in the feather.
uniform sampler2D fog_mask : filter_nearest, repeat_disable;
uniform float fade_fraction : hint_range(0.0, 1.0) = 1.0;
const vec3 UNKNOWN = vec3(0.0352941, 0.0431373, 0.0549020);
const vec3 SHADE = vec3(0.039, 0.047, 0.062);

vec3 read_cell(ivec2 at, ivec2 dims) {
	return texelFetch(fog_mask, clamp(at, ivec2(0), dims - ivec2(1)), 0).rgb;
}

float opacity(vec3 state) {
	return mix(state.r, state.g, fade_fraction);
}

void fragment() {
	ivec2 dims = textureSize(fog_mask, 0);
	vec2 grid = UV * vec2(dims);
	ivec2 at = ivec2(floor(grid));
	vec3 home = read_cell(at, dims);
	if (home.b > 0.5) {
		// Feather on the known side only. A never-seen cell is fully opaque,
		// even right at its edge or after changing the world zoom.
		COLOR = vec4(UNKNOWN, 1.0);
	} else {
		vec2 local = fract(grid) - vec2(0.5);
		ivec2 toward = ivec2(local.x >= 0.0 ? 1 : -1, local.y >= 0.0 ? 1 : -1);
		vec2 f = smoothstep(vec2(0.09), vec2(0.5), abs(local));
		vec3 beside = read_cell(at + ivec2(toward.x, 0), dims);
		vec3 across = read_cell(at + ivec2(0, toward.y), dims);
		vec3 corner = read_cell(at + toward, dims);
		// Midpoint interpolation keeps the contour continuous between known
		// cells; the diagonal tap gently rounds steps at the end of a ray.
		vec2 u = f * 0.5;
		float soft = mix(mix(opacity(home), opacity(beside), u.x),
			mix(opacity(across), opacity(corner), u.x), u.y);
		// The same inside-only rim recedes smoothly while newly seen floor fades in.
		float rim = max(smoothstep(0.61, 1.0, opacity(beside)) * f.x,
			smoothstep(0.61, 1.0, opacity(across)) * f.y);
		float alpha = max(soft, rim);
		vec3 tint = mix(SHADE, UNKNOWN, smoothstep(0.60, 1.0, alpha));
		COLOR = vec4(tint, alpha);
	}
}
