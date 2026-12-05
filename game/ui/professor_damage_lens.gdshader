shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D arena_screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float trauma : hint_range(0.0, 1.0) = 0.0;
uniform vec2 direction = vec2(-1.0, 0.0);

void fragment() {
	// Local UV delimits the stage; SCREEN_UV addresses Godot's copied scene.
	// Keep every tap inside the stage so the effect never smears HUD text in.
	vec2 uv_per_px = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y)));
	vec2 stage_px = 1.0 / max(uv_per_px, vec2(0.00001));
	vec2 stage = stage_px * SCREEN_PIXEL_SIZE;
	vec2 lo = SCREEN_UV - stage * UV + SCREEN_PIXEL_SIZE * 0.65;
	vec2 hi = lo + stage - SCREEN_PIXEL_SIZE * 1.3;
	float strength = clamp(trauma, 0.0, 1.0);
	if (strength <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 travel = length(direction) > 0.001 ? normalize(direction) : vec2(-1.0, 0.0);
		vec2 axis_scale = vec2(clamp(stage_px.x / stage_px.y, 0.80, 1.50), 1.0);
		vec2 center_delta = (UV - vec2(0.41, 0.53)) * axis_scale;
		float radius = length(center_delta);
		float edge = smoothstep(0.14, 0.76, radius);
		vec2 px_scale = SCREEN_PIXEL_SIZE * min(stage_px.x, stage_px.y);
		vec2 radial = center_delta * (0.018 + 0.044 * edge);
		vec2 split = travel * (0.010 + 0.014 * edge);
		vec2 streak = (radial + split) * px_scale * strength;
		vec2 offset = split.yx * vec2(-1.0, 1.0) * px_scale * strength * 0.29;
		vec3 base = texture(arena_screen, clamp(SCREEN_UV, lo, hi)).rgb;
		vec3 away = texture(arena_screen, clamp(SCREEN_UV + streak, lo, hi)).rgb;
		vec3 near_tap = texture(arena_screen, clamp(SCREEN_UV - streak * 0.52, lo, hi)).rgb;
		vec3 ghost = texture(arena_screen, clamp(SCREEN_UV + streak * 1.55 + offset, lo, hi)).rgb;
		vec3 fringe = texture(arena_screen, clamp(SCREEN_UV - streak * 1.10 - offset, lo, hi)).rgb;
		vec3 blur = away * 0.37 + near_tap * 0.40 + base * 0.23;
		vec3 edge_split = vec3(ghost.r, blur.g, fringe.b);
		vec3 color = mix(base, mix(blur, edge_split, 0.19), strength * (0.70 + edge * 0.27));
		float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
		color = mix(color, vec3(luma), strength * 0.22);
		color *= 1.0 - strength * (0.10 + 0.74 * edge);
		color += strength * edge * vec3(0.029, 0.009, 0.014);
		COLOR = vec4(color, 1.0);
	}
}
