shader_type canvas_item;

// v4.0 Asphalt-Style Radial Velocity Motion Blur & Nitro Speed-Streak Post-FX (Vulkan Mobile Safe)
// Keeps center vehicle & apex road 100% razor-sharp while blurring peripheral scenery at high speed / Nitro!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float blur_strength : hint_range(0.0, 1.0) = 0.0;
uniform float nitro_intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 center = vec2(0.5, 0.48);
	vec2 to_edge = SCREEN_UV - center;
	float dist = length(to_edge);
	// Safe inner deadzone so car, cockpit dashboard, and HUD stay crystal-clear!
	float edge_mask = smoothstep(0.24, 0.68, dist);
	float eff = blur_strength * edge_mask;

	if (eff <= 0.002) {
		COLOR = vec4(0.0);
	} else {
		vec2 dir = normalize(to_edge + vec2(0.0001));
		float max_offset = (0.014 + 0.016 * nitro_intensity) * eff;
		vec3 acc = vec3(0.0);
		acc += texture(screen_tex, clamp(SCREEN_UV - dir * max_offset * 0.20, vec2(0.002), vec2(0.998))).rgb * 0.30;
		acc += texture(screen_tex, clamp(SCREEN_UV - dir * max_offset * 0.48, vec2(0.002), vec2(0.998))).rgb * 0.26;
		acc += texture(screen_tex, clamp(SCREEN_UV - dir * max_offset * 0.76, vec2(0.002), vec2(0.998))).rgb * 0.24;
		acc += texture(screen_tex, clamp(SCREEN_UV - dir * max_offset * 1.00, vec2(0.002), vec2(0.998))).rgb * 0.20;

		// Subtle electric-cyan nitro wind-streak sheen along extreme screen periphery
		float streak = sin(atan(to_edge.y, to_edge.x) * 46.0 + TIME * 24.0) * 0.5 + 0.5;
		acc += vec3(0.12, 0.72, 1.0) * (nitro_intensity * edge_mask * pow(streak, 4.0) * 0.16);

		COLOR = vec4(acc, clamp(eff * 1.35, 0.0, 0.92));
	}
}
