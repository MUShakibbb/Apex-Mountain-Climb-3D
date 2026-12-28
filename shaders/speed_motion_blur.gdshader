shader_type canvas_item;

// v4.3 6-Stage Cinematic Film Post-Processing Shader (CanvasLayer 1 — strictly below HUD Layer 2!)
// Combined with Godot's native ACES Filmic Tone Mapping & Selective HDR Bloom (threshold > 1.15):
// 1. Peripheral Velocity / Speed & Nitro Motion Blur (keeps vehicle & cockpit razor sharp!)
// 2. Soft Radial Atmospheric Sunlight Shafts (God Rays from live projected 3D sun screen UV)
// 3. Cinematic Color Grading (cool alpine teal shadows, warm sunlit highlights, balanced contrast)
// 4. Light Vignette & Very Fine Animated Film Grain
// All HUD elements (speedometer, gear, score, buttons) remain 100% crisp outside this layer!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float blur_strength : hint_range(0.0, 1.0) = 0.0;
uniform float nitro_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float post_fx_strength : hint_range(0.0, 1.0) = 0.85;
uniform float is_night_map : hint_range(0.0, 1.0) = 0.0;

uniform vec2 sun_screen_uv = vec2(0.5, 0.25);
uniform float sun_visible : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_tint : source_color = vec3(1.0, 0.82, 0.56);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_tex, uv).rgb;

	// Stage 1: Peripheral Speed & Nitro Motion Blur (center vehicle & cockpit stay razor sharp!)
	vec2 center = vec2(0.5, 0.52);
	vec2 to_edge = uv - center;
	float dist = length(to_edge);
	float edge_mask = smoothstep(0.24, 0.68, dist);
	float blur_eff = blur_strength * edge_mask;

	if (blur_eff > 0.005) {
		vec2 dir = normalize(to_edge + vec2(0.0001));
		float max_off = (0.013 + 0.015 * nitro_intensity) * blur_eff;
		vec3 blur_acc = col * 0.28;
		blur_acc += texture(screen_tex, clamp(uv - dir * max_off * 0.25, vec2(0.002), vec2(0.998))).rgb * 0.26;
		blur_acc += texture(screen_tex, clamp(uv - dir * max_off * 0.55, vec2(0.002), vec2(0.998))).rgb * 0.24;
		blur_acc += texture(screen_tex, clamp(uv - dir * max_off * 0.90, vec2(0.002), vec2(0.998))).rgb * 0.22;
		col = mix(col, blur_acc, clamp(blur_eff * 1.25, 0.0, 0.90));

		// Subtle electric-cyan nitro wind streaks along extreme screen periphery
		if (nitro_intensity > 0.05) {
			float streak = sin(atan(to_edge.y, to_edge.x) * 46.0 + TIME * 24.0) * 0.5 + 0.5;
			col += vec3(0.10, 0.70, 1.0) * (nitro_intensity * edge_mask * pow(streak, 4.0) * 0.13);
		}
	}

	float s = post_fx_strength;
	if (s > 0.01) {
		// Stage 2: Soft Radial Atmospheric Sunlight Shafts (God Rays when facing sun & mountain ridges)
		if (sun_visible > 0.02 && is_night_map < 0.5) {
			vec2 delta_s = uv - sun_screen_uv;
			float sun_dist = length(delta_s);
			if (sun_dist < 0.85) {
				vec2 step_uv = delta_s * (0.72 / 10.0);
				vec2 ray_uv = uv;
				float decay = 1.0;
				float shaft_acc = 0.0;
				for (int i = 0; i < 10; i++) {
					ray_uv -= step_uv;
					vec3 samp = texture(screen_tex, clamp(ray_uv, vec2(0.002), vec2(0.998))).rgb;
					float samp_luma = dot(samp, vec3(0.2126, 0.7152, 0.0722));
					float bright_sky = smoothstep(0.84, 1.15, samp_luma);
					shaft_acc += bright_sky * decay;
					decay *= 0.85;
				}
				float radial_falloff = smoothstep(0.78, 0.04, sun_dist);
				float rays = (shaft_acc / 10.0) * sun_visible * radial_falloff * (0.16 * s);
				col += sun_tint * rays;
			}
		}

		// Stage 3: Cinematic Color Grading (Cool Teal Shadows, Warm Highlights, Crisp Alpine Contrast)
		vec3 graded = col;
		float luma = dot(graded, vec3(0.2126, 0.7152, 0.0722));
		float shadow_w = 1.0 - smoothstep(0.02, 0.44, luma);
		float high_w = smoothstep(0.46, 0.94, luma);
		float day_grade = 1.0 - is_night_map * 0.55;
		graded += vec3(-0.016, 0.012, 0.024) * shadow_w * day_grade;
		graded += vec3(0.026, 0.011, -0.014) * high_w * day_grade;
		// Gentle cinematic S-curve contrast & natural vibrance
		graded = mix(graded, smoothstep(vec3(0.0), vec3(1.0), graded), 0.14);
		float avg = (graded.r + graded.g + graded.b) * 0.3333;
		graded = mix(vec3(avg), graded, 1.06);
		col = mix(col, clamp(graded, vec3(0.0), vec3(1.0)), s);

		// Stage 4: Light Vignette & Very Fine Animated Film Grain
		vec2 centered = uv - vec2(0.5);
		float vig = 1.0 - dot(centered, centered) * (0.34 * s);
		col *= clamp(vig, 0.72, 1.0);

		float grain = (hash12(FRAGCOORD.xy + fract(TIME * 11.7) * 512.0) - 0.5) * (0.010 * s);
		col = clamp(col + vec3(grain), vec3(0.0), vec3(1.0));
	}

	COLOR = vec4(col, 1.0);
}
