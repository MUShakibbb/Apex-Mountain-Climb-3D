shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v4.3 Wind-Swaying Foliage & Thin-Object Backlit Sun Light Transmission Shader (Vulkan Mobile Safe)
// Preserves vertex colors across all 5 tree species (pine, snow_pine, palm, jungle, oak/cactus),
// understory bushes & alpine grass while adding organic wind gusts, backlit sun translucency & storm lightning!

uniform float wind_strength = 0.25;
uniform float sway_amplitude = 0.18;
uniform float translucency_strength = 0.45;
uniform float base_roughness = 0.82;
uniform float wetness = 0.0;
uniform float lightning_flash = 0.0;

varying vec3 v_world_pos;
varying float v_local_h;

void vertex() {
	vec3 inst_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_local_h = max(0.0, VERTEX.y);
	// Gust-driven harmonic wind sway anchored firmly at roots (y=0 never shifts -> zero floating!)
	float phase = TIME * (1.65 + wind_strength * 2.6) + inst_origin.x * 0.14 + inst_origin.z * 0.11;
	float gust = sin(phase) + 0.42 * sin(phase * 2.17 + 1.1);
	float bend = gust * sway_amplitude * (0.28 + wind_strength * 1.15) * clamp(v_local_h * 0.24, 0.0, 1.6);
	VERTEX.x += bend;
	VERTEX.z += bend * 0.62;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Subtle procedural leaf/bark tonal micro-variation across crown height
	float micro_var = 0.90 + 0.18 * sin(v_world_pos.x * 1.7 + v_world_pos.y * 2.3 + v_world_pos.z * 1.5);
	vec3 col = COLOR.rgb * micro_var;

	// Rain wetness darkens bark & leaves slightly with a subtle damp sheen
	col *= mix(1.0, 0.78, wetness * 0.55);
	ALBEDO = col;

	// Non-metal organic vegetation with natural roughness variation
	METALLIC = 0.0;
	float r_var = clamp(base_roughness + (micro_var - 1.0) * 0.35, 0.52, 0.96);
	ROUGHNESS = mix(r_var, 0.46, wetness * 0.48);
	SPECULAR = mix(0.36, 0.58, wetness * 0.5);

	// Thin-object light transmission (backlit golden sunlight glowing through pine needles, leaves & grass!)
	float leaf_mask = smoothstep(0.18, 0.38, COLOR.g - COLOR.r * 0.35) + step(v_local_h, 1.2) * 0.5;
	BACKLIGHT = col * (clamp(leaf_mask, 0.0, 1.0) * translucency_strength);

	if (lightning_flash > 0.01) {
		EMISSION = col * vec3(0.36, 0.50, 0.72) * (lightning_flash * 0.42);
	}
}
