shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v5.0 Photorealistic Bark & Dense Evergreen Foliage Wind-Sway + Backlit Transmission Shader
// Samples genuine 1024x1024 furrowed tree_bark and lush evergreen foliage_canopy Albedo + Normal maps
// via world-space triplanar projection — eliminating flat plastic cone trees forever while preserving
// root-anchored wind gusts, zero floating trees, and sunlit backlit foliage glow!

uniform sampler2D foliage_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float wind_strength = 0.25;
uniform float sway_amplitude = 0.18;
uniform float translucency_strength = 0.48;
uniform float base_roughness = 0.84;
uniform float wetness = 0.0;
uniform float lightning_flash = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying float v_local_h;
varying vec3 v_local_pos;

void vertex() {
	vec3 inst_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_local_pos = VERTEX;
	v_local_h = max(0.0, VERTEX.y);
	// Gust-driven harmonic wind sway anchored firmly at roots (y=0 never shifts -> zero floating!)
	float phase = TIME * (1.65 + wind_strength * 2.6) + inst_origin.x * 0.14 + inst_origin.z * 0.11;
	float gust = sin(phase) + 0.42 * sin(phase * 2.17 + 1.1);
	float bend = gust * sway_amplitude * (0.28 + wind_strength * 1.15) * clamp(v_local_h * 0.24, 0.0, 1.6);
	VERTEX.x += bend;
	VERTEX.z += bend * 0.62;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 vc = COLOR.rgb;
	// Distinguish woody trunk/bark vs lush foliage/blossom/snow-dusted canopy cleanly from vertex color
	float is_foliage = smoothstep(0.01, 0.10, vc.g - vc.r * 0.85) + smoothstep(0.60, 0.82, vc.r); // covers green leaves, sakura pink & snow caps!
	is_foliage = clamp(is_foliage, 0.0, 1.0);
	float is_snow_cap = smoothstep(0.76, 0.90, min(vc.r, min(vc.g, vc.b)));

	// Crisp cylindrical/triplanar UVs anchored in local tree space so textures move smoothly with wind sway!
	vec3 an = abs(v_world_norm);
	vec2 fol_uv = (an.y > 0.55) ? v_local_pos.xz * 0.42 : vec2((v_local_pos.x + v_local_pos.z) * 0.40, v_local_pos.y * 0.42);
	float bark_ang = atan(v_local_pos.z, v_local_pos.x) / 6.2831853 + 0.5;
	vec2 bark_uv = vec2(bark_ang * 2.0, v_local_pos.y * 0.65);

	vec3 f_alb = texture(foliage_albedo_tex, fol_uv).rgb;
	vec3 f_nrm = texture(foliage_normal_tex, fol_uv).rgb;
	vec3 b_alb = texture(bark_albedo_tex, bark_uv).rgb;
	vec3 b_nrm = texture(bark_normal_tex, bark_uv).rgb;

	// Modulate photographic foliage detail with biome species tint (Alpine Pine, Palm, Sakura, Jungle, Oak)
	float f_luma = dot(f_alb, vec3(0.299, 0.587, 0.114));
	vec3 species_fol = mix(vc * (0.48 + f_luma * 2.15), f_alb * (vc * 2.35), 0.58);
	// Preserve crisp white snow dusting on Snow Valley pines while keeping needle micro-depth!
	species_fol = mix(species_fol, vc * (0.82 + f_luma * 0.45), is_snow_cap);

	vec3 bark_col = b_alb * (0.65 + vc * 0.95);
	vec3 col = mix(bark_col, species_fol, is_foliage);

	// Subtle height ambient occlusion (darker inner lower boughs, brighter sunlit crown tips)
	float ao = clamp(0.68 + 0.36 * smoothstep(0.4, 5.8, v_local_h), 0.65, 1.06);
	col *= ao;

	// Rain wetness darkens bark & foliage slightly with damp specular
	col *= mix(1.0, 0.78, wetness * 0.55);
	ALBEDO = col;

	NORMAL_MAP = mix(b_nrm, f_nrm, is_foliage);
	NORMAL_MAP_DEPTH = mix(1.35, 1.15, is_foliage);

	// Strictly non-metal organic vegetation
	METALLIC = 0.0;
	float r_base = mix(0.90, base_roughness, is_foliage) + (f_luma - 0.35) * 0.20;
	ROUGHNESS = clamp(mix(r_base, 0.44, wetness * 0.48), 0.40, 0.96);
	SPECULAR = mix(0.32, 0.56, wetness * 0.5);

	// Thin-object backlit sun transmission glowing warmly through pine needles, leaves & grass!
	BACKLIGHT = col * (is_foliage * (1.0 - is_snow_cap * 0.7) * translucency_strength);

	if (lightning_flash > 0.01) {
		EMISSION = col * vec3(0.36, 0.50, 0.72) * (lightning_flash * 0.42);
	}
}
