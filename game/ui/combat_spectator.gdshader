shader_type canvas_item;

// Look-through blur samples just the silhouette texture, not the HUD or active fighter.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 step_px = TEXTURE_PIXEL_SIZE * 2.4;
	vec4 cutout = texture(TEXTURE, UV) * 0.48;
	cutout += texture(TEXTURE, UV + vec2(step_px.x, 0.0)) * 0.13;
	cutout += texture(TEXTURE, UV - vec2(step_px.x, 0.0)) * 0.13;
	cutout += texture(TEXTURE, UV + vec2(0.0, step_px.y)) * 0.13;
	cutout += texture(TEXTURE, UV - vec2(0.0, step_px.y)) * 0.13;
	float grey = dot(cutout.rgb, vec3(0.299, 0.587, 0.114));
	vec3 restrained = mix(cutout.rgb, vec3(grey), 0.76);
	COLOR = vec4(restrained * 0.64, cutout.a * 0.82) * tint;
}
