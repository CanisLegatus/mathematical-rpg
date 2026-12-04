shader_type canvas_item;
render_mode unshaded;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 axis = vec2(0.0);

void fragment() {
	vec2 p = UV - vec2(0.5, 0.54);
	// A slight stretch along the recoil, with stronger pull in the periphery.
	vec2 lens = p * vec2(1.0, 0.89);
	float radius = clamp(length(lens) * 1.64, 0.0, 1.0);
	float rim = smoothstep(0.20, 0.98, radius);
	vec2 warped = UV - p * (0.25 * strength * radius * radius);
	warped -= axis * (0.048 * strength * dot(p, axis));
	vec4 art = texture(TEXTURE, clamp(warped, vec2(0.001), vec2(0.999)));
	float luma = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 quiet = mix(art.rgb, vec3(luma), (0.08 + 0.48 * rim) * strength);
	COLOR = vec4(quiet * (1.0 - (0.085 + 0.73 * rim) * strength), art.a);
}
