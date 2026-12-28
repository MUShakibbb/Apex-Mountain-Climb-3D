shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v5.0 Photorealistic Automotive Clearcoat Paint, Real Carbon-Fiber Trim & Brushed Chrome Shader
// Preserves 1-draw-call sculpted vehicle batching while adding woven carbon normal/albedo maps on trim,
// crisp Fresnel clearcoat sky reflections, deep metallic paint flakes, and subtle lower-sill trail patina!

uniform sampler2D carbon_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D carbon_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wetness = 0.0;
uniform float trail_dust_amount = 0.16;

varying vec3 v_local_pos;
varying vec3 v_local_norm;
varying vec3 v_world_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = normalize(NORMAL);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 srgb_col = COLOR.rgb;
	float luma = dot(srgb_col, vec3(0.299, 0.587, 0.114));
	float sat = max(srgb_col.r, max(srgb_col.g, srgb_col.b)) - min(srgb_col.r, min(srgb_col.g, srgb_col.b));
	vec3 base_col = pow(max(srgb_col, vec3(0.0)), vec3(2.2));

	// Classify bodywork panels cleanly from vertex color:
	// - High-luma neutral => polished billet chrome / stainless steel (METALLIC ~0.96)
	// - Low-luma neutral => real woven carbon-fiber & matte black aero trim (carbon normal map!)
	// - Saturated paint => deep candy-metallic clearcoat automotive paint
	float is_chrome = smoothstep(0.68, 0.80, luma) * (1.0 - smoothstep(0.08, 0.18, sat));
	float is_dark_trim = (1.0 - smoothstep(0.12, 0.24, luma)) * (1.0 - smoothstep(0.08, 0.20, sat));
	float is_paint = clamp(1.0 - is_chrome - is_dark_trim, 0.0, 1.0);

	// Triplanar-like local UV for real woven carbon-fiber texture on splitters, scoops, arches & roofs!
	vec3 an = abs(v_local_norm);
	vec2 carb_uv = (an.y > 0.6) ? v_local_pos.xz * 3.8 : ((an.x > 0.6) ? v_local_pos.zy * 3.8 : v_local_pos.xy * 3.8);
	vec3 carb_alb = texture(carbon_albedo_tex, carb_uv).rgb;
	vec3 carb_n = texture(carbon_normal_tex, carb_uv).rgb;

	// Fine multiplicative metallic flake shimmer + subtle lower-sill trail brush micro-scratches
	float flake = hash31(floor(v_local_pos * 210.0));
	float scratch_wave = sin(v_local_pos.z * 32.0 + sin(v_local_pos.y * 22.0) * 2.5);
	float micro_scratch = smoothstep(0.975, 0.996, scratch_wave) * smoothstep(0.36, 0.06, v_local_pos.y) * is_paint * 0.18;

	// Subtle off-road trail dust clinging strictly along lowest rocker sills (y < 0.24)
	float dust_band = smoothstep(0.24, -0.04, v_local_pos.y);
	float dust_noise = 0.5 + 0.5 * sin(v_local_pos.z * 6.5 + sin(v_local_pos.x * 9.0));
	float dust_mask = clamp(dust_band * (0.48 + 0.52 * dust_noise) * trail_dust_amount, 0.0, 0.44);
	vec3 dust_col = mix(vec3(0.11, 0.075, 0.045), vec3(0.04, 0.025, 0.015), wetness);

	// Deep candy-metallic clearcoat paint with realistic Fresnel flop!
	vec3 paint_col = base_col * (0.94 + flake * 0.16);
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float flop = pow(1.0 - ndotv, 3.0);
	paint_col = mix(paint_col, paint_col * 0.62 + vec3(0.015, 0.020, 0.030), flop * 0.35);

	vec3 trim_col = mix(base_col, base_col * 0.55 + carb_alb * 0.28, 0.72);
	vec3 col = mix(base_col, paint_col, is_paint);
	col = mix(col, trim_col, is_dark_trim);
	col = mix(col, col * 1.15 + vec3(0.015), micro_scratch);
	col = mix(col, dust_col, dust_mask * (1.0 - is_chrome * 0.6));

	ALBEDO = col;

	// Crisp carbon-fiber weave normal map on dark aero trim + glossy smooth body panels
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), carb_n, is_dark_trim * 0.85 * (1.0 - dust_mask));
	NORMAL_MAP_DEPTH = 0.95;

	// Physically accurate metallic separation
	float met = is_chrome * 0.96 + is_paint * 0.64 + is_dark_trim * 0.12;
	METALLIC = met * (1.0 - dust_mask * 0.85);

	// Glossy clearcoat paint & chrome vs satin carbon weave vs matte dust
	float base_r = is_chrome * 0.12 + is_paint * (0.14 + micro_scratch * 0.38) + is_dark_trim * 0.42;
	base_r = mix(base_r, 0.88, dust_mask);
	ROUGHNESS = clamp(mix(base_r, 0.09, wetness * 0.50), 0.05, 0.94);

	CLEARCOAT = clamp((is_paint * 0.96 + is_dark_trim * 0.35 + wetness * 0.35) * (1.0 - dust_mask * 0.85), 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.06, 0.03, wetness);
	SPECULAR = 0.62;
}
