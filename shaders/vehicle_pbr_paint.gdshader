shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v4.3 Physically Based Automotive Metallic Clearcoat Paint, Lower-Body Trail Dust & Scratches Shader
// Preserves 1-draw-call batched vehicle meshes while adding real automotive paint depth,
// metallic flake reflections, lower-panel mud/dust gradient, micro-scratches, and rain gloss!

uniform float wetness = 0.0;
uniform float trail_dust_amount = 0.24;

varying vec3 v_local_pos;
varying vec3 v_world_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base_col = COLOR.rgb;
	float luma = dot(base_col, vec3(0.299, 0.587, 0.114));
	float sat = max(base_col.r, max(base_col.g, base_col.b)) - min(base_col.r, min(base_col.g, base_col.b));

	// Classify vehicle surfaces cleanly from vertex color:
	// - High-luma neutral tones => polished chrome / steel bumpers & trim (METALLIC ~0.95)
	// - Dark low-luma neutral tones => matte black grilles / arches / rubber trim (METALLIC 0.0)
	// - Saturated automotive paint panels => metallic-flake clearcoat paint
	float is_chrome = smoothstep(0.68, 0.80, luma) * (1.0 - smoothstep(0.08, 0.18, sat));
	float is_dark_trim = (1.0 - smoothstep(0.11, 0.22, luma)) * (1.0 - smoothstep(0.08, 0.20, sat));
	float is_paint = clamp(1.0 - is_chrome - is_dark_trim, 0.0, 1.0);

	// Fine multiplicative metallic paint flake shimmer + subtle lower-body brush micro-scratches
	float flake = hash31(floor(v_local_pos * 180.0));
	float scratch_wave = sin(v_local_pos.z * 28.0 + sin(v_local_pos.y * 19.0) * 2.5);
	float micro_scratch = smoothstep(0.97, 0.996, scratch_wave) * smoothstep(0.42, 0.08, v_local_pos.y) * is_paint * 0.24;

	// Organic off-road dust/dirt clinging cleanly along lowest rocker sills & under-bumpers (y < 0.26)
	float dust_band = smoothstep(0.28, -0.02, v_local_pos.y);
	float dust_noise = 0.5 + 0.5 * sin(v_local_pos.z * 6.5 + sin(v_local_pos.x * 9.0));
	float dust_mask = clamp(dust_band * (0.50 + 0.50 * dust_noise) * trail_dust_amount, 0.0, 0.55);
	vec3 dust_col = mix(vec3(0.32, 0.26, 0.19), vec3(0.16, 0.12, 0.09), wetness);

	// Multiplicative flake keeps crimson, sapphire, emerald & gold automotive finishes deep & saturated!
	vec3 col = base_col * mix(1.0, 0.92 + flake * 0.16, is_paint);
	col = mix(col, col * 1.18 + vec3(0.05), micro_scratch);
	col = mix(col, dust_col, dust_mask * (1.0 - is_chrome * 0.55));

	ALBEDO = col;

	// Physically accurate metallic separation (0.0 on matte trim/dust, ~0.96 on chrome/steel, ~0.58 on candy metallic paint)
	float met = is_chrome * 0.96 + is_paint * 0.58;
	METALLIC = met * (1.0 - dust_mask * 0.85);

	// Distinct roughness between polished paint/chrome, matte plastic trim, scratches & dusty sills
	float base_r = is_chrome * 0.14 + is_paint * (0.18 + micro_scratch * 0.40) + is_dark_trim * 0.82;
	base_r = mix(base_r, 0.86, dust_mask);
	ROUGHNESS = clamp(mix(base_r, 0.12, wetness * 0.45), 0.07, 0.92);

	// Deep automotive clearcoat gloss on painted bodywork & wet surfaces (catches Rayleigh/Mie sky & clouds!)
	CLEARCOAT = clamp((is_paint * 0.92 + wetness * 0.35) * (1.0 - dust_mask * 0.85), 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.08, 0.04, wetness);
	SPECULAR = 0.58;
}
