shader_type canvas_item;
render_mode unshaded;

// Fog is visual only, calculated in world space so it does not follow the screen.
uniform vec2 focus_cell = vec2(-10000.0);
uniform vec2 stairs_cell = vec2(-10000.0);
varying vec2 world_px;

void vertex() {
	world_px = VERTEX;
}

float hash_2d(vec2 p) {
	vec3 v = fract(vec3(p.x, p.y, p.x) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float smooth_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	vec2 f = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(hash_2d(cell), hash_2d(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_2d(cell + vec2(0.0, 1.0)), hash_2d(cell + vec2(1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec2 p = world_px * vec2(0.0085, 0.013);
	float t = TIME * 0.083;
	float broad = smooth_noise(p + vec2(t, 0.42 * t));
	float thin = smooth_noise(p * vec2(2.2, 3.0) + vec2(-1.4 * t + broad, 0.31 * t));
	float banks = smoothstep(0.24, 0.86, broad * 0.73 + thin * 0.27);
	float veils = smoothstep(0.46, 0.81, thin) * banks;
	float player_clear = smoothstep(22.0, 139.0, distance(world_px, focus_cell));
	float stairs_clear = smoothstep(10.0, 56.0, distance(world_px, stairs_cell));
	float alpha = (0.055 + banks * 0.25 + 0.105 * veils) * mix(0.22, 1.0, player_clear) * mix(0.24, 1.0, stairs_clear);
	vec3 fog_color = mix(vec3(0.35, 0.33, 0.50), vec3(0.59, 0.71, 0.63), smoothstep(0.18, 0.82, broad));
	COLOR = vec4(fog_color, min(0.37, alpha));
}
