shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v4.0 AAA Multi-Biome PBR Normal-Mapped Terrain & Curved Highway Marking Shader (Vulkan Mobile Optimized)
// Vertex UV.x = signed lateral meters from road centerline, UV.y = longitudinal meters along road!
// Vertex COLOR: R = Roadbed weight, G = Mud/Wetbed weight, B = Grass/Verge weight, remainder = Cliff Rock.

uniform sampler2D road_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 road_color : source_color = vec3(0.75, 0.75, 0.78);
uniform vec3 mud_color : source_color = vec3(0.22, 0.16, 0.11);
uniform vec3 grass_color : source_color = vec3(0.72, 0.88, 0.68);
uniform vec3 rock_color : source_color = vec3(0.78, 0.77, 0.75);
uniform vec3 snow_color : source_color = vec3(0.94, 0.97, 1.0);

uniform vec3 center_line_color : source_color = vec3(0.98, 0.78, 0.14);
uniform vec3 edge_line_color : source_color = vec3(0.94, 0.96, 0.99);
uniform float road_half_width = 8.0;
uniform float is_paved_highway = 1.0;
uniform float has_multi_lanes = 0.0;
uniform float night_neon_glow = 0.0;

uniform float snow_height = 185.0;
uniform float wetness = 0.0;
uniform float normal_strength = 0.95;
uniform int texture_detail_level = 2; // 0=Low, 1=Medium, 2=High, 3=Ultra

varying vec3 v_world_pos;
varying float v_upness;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_upness = clamp(wn.y, 0.0, 1.0);
}

void fragment() {
	float w_road = clamp(COLOR.r, 0.0, 1.0);
	float w_mud = clamp(COLOR.g, 0.0, 1.0);
	float w_grass = clamp(COLOR.b, 0.0, 1.0);

	// Steep mountain slopes naturally expose stratified cliff rock outside the roadbed
	float cliff_mask = smoothstep(0.76, 0.42, v_upness) * (1.0 - w_road * 0.92 - w_mud * 0.88);
	w_grass *= (1.0 - cliff_mask);

	float w_rock = max(0.0, 1.0 - (w_road + w_mud + w_grass));
	float inv_sum = 1.0 / max(0.001, w_road + w_mud + w_grass + w_rock);
	w_road *= inv_sum;
	w_mud *= inv_sum;
	w_grass *= inv_sum;
	w_rock *= inv_sum;

	// Road-aligned UV for crisp tire tracks & asphalt grain; triplanar-assisted world UV for cliffs & meadows
	vec2 uv_road = vec2(UV.x * 0.22, UV.y * 0.16);
	vec2 uv_world = v_world_pos.xz * 0.095;
	vec2 uv_cliff = vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y * 1.35) * 0.075;

	vec4 t_road = texture(road_albedo_tex, uv_road);
	vec4 t_grass = texture(grass_albedo_tex, uv_world);
	vec4 t_rock = texture(rock_albedo_tex, mix(uv_world, uv_cliff, cliff_mask));
	vec4 d_macro = texture(detail_tex, v_world_pos.xz * 0.022);

	vec3 c_road = t_road.rgb * road_color * (0.86 + 0.28 * d_macro.g);
	// Subtle darker tire-groove wear bands in driving lanes on paved roads
	float lane_wear = exp(-pow((abs(UV.x) - road_half_width * 0.45) * 0.65, 2.0));
	c_road *= mix(1.0, 0.86, lane_wear * is_paved_highway * w_road);

	vec3 c_mud = mud_color * (0.65 + 0.55 * t_road.r) * (0.82 + 0.30 * d_macro.r);
	vec3 c_grass = t_grass.rgb * grass_color * (0.78 + 0.42 * d_macro.r);
	vec3 c_rock = t_rock.rgb * rock_color * (0.76 + 0.40 * d_macro.b);

	// Procedural Anti-Aliased Curved Highway Markings (Zero Z-fighting, 0 extra draw calls!)
	float paint_mask = 0.0;
	vec3 paint_col = edge_line_color;
	if (is_paved_highway > 0.5 && w_road > 0.55 && w_mud < 0.35) {
		float abs_lat = abs(UV.x);
		float dash_cycle = fract(UV.y * 0.085);
		float is_dash = smoothstep(0.0, 0.04, dash_cycle) * (1.0 - smoothstep(0.46, 0.50, dash_cycle));

		// Double center highway divider line
		float center_dbl = smoothstep(0.24, 0.19, abs(abs_lat - 0.16));
		float center_single = smoothstep(0.14, 0.09, abs_lat) * is_dash;
		float center_m = mix(center_single, center_dbl, has_multi_lanes);

		// Multi-lane overtaking dashes at half-lane offset (Dubai / Tokyo / Coastal / Industrial highways)
		float mid_lane_m = 0.0;
		if (has_multi_lanes > 0.5) {
			mid_lane_m = smoothstep(0.13, 0.08, abs(abs_lat - road_half_width * 0.48)) * is_dash;
		}

		// Crisp outer shoulder boundary stripes + red/white apex kerbs on curves
		float edge_pos = max(2.5, road_half_width - 0.68);
		float shoulder_m = smoothstep(0.17, 0.11, abs(abs_lat - edge_pos));

		if (center_m > 0.01) {
			paint_mask = center_m;
			paint_col = center_line_color;
		}
		if (mid_lane_m > paint_mask) {
			paint_mask = mid_lane_m;
			paint_col = edge_line_color;
		}
		if (shoulder_m > paint_mask) {
			paint_mask = shoulder_m;
			paint_col = edge_line_color;
		}
		paint_mask *= smoothstep(0.55, 0.85, w_road);
		c_road = mix(c_road, paint_col, paint_mask * 0.92);
	}

	vec3 base_albedo = c_road * w_road + c_mud * w_mud + c_grass * w_grass + c_rock * w_rock;

	// Rain / wet asphalt puddle darkening & specular mirror boost
	float puddle = smoothstep(0.46, 0.72, d_macro.b) * wetness * (w_road + w_mud);
	base_albedo *= mix(1.0, 0.68, wetness * 0.55 + puddle * 0.35);

	// High-altitude snow accumulation
	float snow_alt = smoothstep(snow_height - 16.0, snow_height + 24.0, v_world_pos.y + d_macro.r * 11.0);
	float snow_factor = snow_alt * smoothstep(0.48, 0.78, v_upness) * (1.0 - w_mud * 0.90 - w_road * 0.82);
	vec3 t_snow = (texture_detail_level >= 1) ? texture(snow_albedo_tex, uv_world * 1.1).rgb : vec3(0.95);

	ALBEDO = mix(base_albedo, t_snow * snow_color, snow_factor);

	// Tangent-space PBR Normal Mapping (scales gracefully with Texture Quality setting)
	if (texture_detail_level >= 1) {
		vec3 n_road = texture(road_normal_tex, uv_road).rgb;
		vec3 n_rock = texture(rock_normal_tex, mix(uv_world, uv_cliff, cliff_mask)).rgb;
		vec3 n_grass = (texture_detail_level >= 2) ? texture(grass_normal_tex, uv_world).rgb : vec3(0.5, 0.5, 1.0);
		vec3 blended_n = n_road * (w_road + w_mud) + n_grass * w_grass + n_rock * w_rock;
		// Flatten normals slightly over painted road lines and wet puddles for realistic gloss!
		blended_n = mix(blended_n, vec3(0.5, 0.5, 1.0), clamp(puddle * 0.85 + paint_mask * 0.5, 0.0, 0.92));
		NORMAL_MAP = blended_n;
		NORMAL_MAP_DEPTH = normal_strength * (texture_detail_level >= 3 ? 1.18 : 0.92);
	}

	float r_road = mix(t_road.a, 0.38, paint_mask * 0.5);
	float base_rough = r_road * w_road + 0.22 * w_mud + t_grass.a * w_grass + t_rock.a * w_rock;
	base_rough = mix(base_rough, 0.11, clamp(wetness * 0.48 + puddle * 0.78, 0.0, 0.92));
	ROUGHNESS = clamp(mix(base_rough, 0.68, snow_factor), 0.08, 0.96);
	SPECULAR = mix(0.46, 0.82, clamp(max(w_mud, wetness + puddle), 0.0, 1.0));
	METALLIC = 0.0;

	// Subtle glowing cat's-eye / neon lane paint reflection on night city highways (Tokyo / Industrial)
	if (night_neon_glow > 0.01 && paint_mask > 0.05) {
		EMISSION = paint_col * (paint_mask * night_neon_glow * 0.65);
	}
}
