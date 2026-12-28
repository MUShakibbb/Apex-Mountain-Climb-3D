shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v4.3 Photorealistic Triplanar PBR Terrain Shader (Vulkan Mobile Optimized)
// Upgrades:
// - True 3-axis Triplanar rock projection on steep cliffs (zero vertical stretching!)
// - Geological strata bands, fractures, alpine moss on flat ledges, darker wet rock near water
// - Calibrated wet rain/puddle sheen (realistic damp gloss without white mirror washout)
// - Physical aerial perspective distance haze matched to the Rayleigh/Mie atmospheric sky
// - Dynamic storm lightning illumination across mountain peaks & cliffs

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
uniform float normal_strength = 1.05;
uniform int texture_detail_level = 2; // 0=Low, 1=Medium, 2=High, 3=Ultra

// Physical atmosphere coupling (updated live by WeatherSystem & GameWorld)
uniform vec3 sun_dir = vec3(0.24, 0.28, -0.92);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.82, 0.56);
uniform vec3 haze_color : source_color = vec3(0.74, 0.82, 0.90);
uniform float haze_density = 0.00055;
uniform float lightning_flash = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_upness;

vec4 sample_triplanar_rock(sampler2D tex, vec3 wp, vec3 wn, float scale) {
	vec3 blend = pow(abs(wn), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec4 tx = texture(tex, wp.zy * scale);
	vec4 ty = texture(tex, wp.xz * scale);
	vec4 tz = texture(tex, wp.xy * scale);
	return tx * blend.x + ty * blend.y + tz * blend.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_upness = clamp(v_world_normal.y, 0.0, 1.0);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float w_road = clamp(COLOR.r, 0.0, 1.0);
	float w_mud = clamp(COLOR.g, 0.0, 1.0);
	float w_grass = clamp(COLOR.b, 0.0, 1.0);

	// Steep mountain slopes naturally expose stratified cliff rock outside the roadbed
	float cliff_mask = smoothstep(0.86, 0.55, v_upness) * (1.0 - w_road * 0.92 - w_mud * 0.88);
	w_grass *= (1.0 - cliff_mask);

	float w_rock = max(0.0, 1.0 - (w_road + w_mud + w_grass));
	float inv_sum = 1.0 / max(0.001, w_road + w_mud + w_grass + w_rock);
	w_road *= inv_sum;
	w_mud *= inv_sum;
	w_grass *= inv_sum;
	w_rock *= inv_sum;

	vec2 uv_road = vec2(UV.x * 0.17, UV.y * 0.14);
	vec2 uv_world = v_world_pos.xz * 0.068;

	vec4 d_macro = texture(detail_tex, v_world_pos.xz * 0.016);
	vec4 d_fine = (texture_detail_level >= 2) ? texture(detail_tex, v_world_pos.xz * 0.095) : vec4(0.5);

	vec4 t_road = (w_road + w_mud > 0.01) ? texture(road_albedo_tex, uv_road) : vec4(0.5, 0.5, 0.5, 0.8);
	vec4 t_grass = (w_grass > 0.01 || w_rock > 0.08) ? texture(grass_albedo_tex, uv_world) : vec4(0.3, 0.45, 0.22, 0.85);

	// True 3-Axis Triplanar projection on cliffs using 2048x2048 photorealistic rock/sandstone maps!
	vec4 t_rock = vec4(0.42, 0.42, 0.44, 0.88);
	if (w_rock > 0.02) {
		if (texture_detail_level >= 1) {
			t_rock = sample_triplanar_rock(rock_albedo_tex, v_world_pos, wn, 0.052);
		} else {
			t_rock = texture(rock_albedo_tex, vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y) * 0.052);
		}
		// Macro geological horizontal strata bands enhancing the 2048x2048 fractured rock face
		float strata = 0.82 + 0.30 * sin(v_world_pos.y * 0.34 + d_macro.r * 4.8 + sin(v_world_pos.x * 0.04) * 1.6);
		float crevice = smoothstep(0.18, 0.74, d_fine.g);
		t_rock.rgb *= strata * (0.84 + 0.26 * crevice);
	}

	vec3 c_road = t_road.rgb * mix(vec3(1.0), road_color, 0.55) * (0.86 + 0.26 * d_macro.g);
	// Realistic dual tire-track darkening & loose shoulder gravel transition
	float lane_wear = exp(-pow((abs(UV.x) - road_half_width * 0.45) * 0.65, 2.0));
	c_road *= mix(1.0, 0.82, lane_wear * w_road);
	float shoulder_gravel = smoothstep(road_half_width * 0.78, road_half_width * 1.05, abs(UV.x)) * (1.0 - is_paved_highway * 0.55);
	c_road = mix(c_road, c_road * vec3(0.88, 0.84, 0.78) * (0.82 + 0.34 * d_fine.r), shoulder_gravel * 0.55);

	vec3 c_mud = mud_color * (0.58 + 0.62 * t_road.r) * (0.80 + 0.34 * d_macro.r);
	vec3 c_grass = t_grass.rgb * mix(vec3(1.0), grass_color, 0.52) * (0.80 + 0.36 * d_macro.r);
	vec3 c_rock = t_rock.rgb * mix(vec3(1.0), rock_color, 0.42) * (0.82 + 0.32 * d_macro.b);

	// Procedural moss growing naturally on flatter upward-facing rocky shelves (below snowline)
	float moss_mask = smoothstep(0.68, 0.90, v_upness) * smoothstep(snow_height, 15.0, v_world_pos.y) * smoothstep(0.38, 0.78, d_macro.g);
	c_rock = mix(c_rock, c_grass * vec3(0.78, 0.92, 0.68), moss_mask * 0.48);

	// Anti-aliased Curved Highway Markings (Zero Z-fighting, 0 extra draw calls)
	float paint_mask = 0.0;
	vec3 paint_col = edge_line_color;
	if (is_paved_highway > 0.5 && w_road > 0.55 && w_mud < 0.35) {
		float abs_lat = abs(UV.x);
		float dash_cycle = fract(UV.y * 0.085);
		float is_dash = smoothstep(0.0, 0.04, dash_cycle) * (1.0 - smoothstep(0.46, 0.50, dash_cycle));

		float center_dbl = smoothstep(0.24, 0.19, abs(abs_lat - 0.16));
		float center_single = smoothstep(0.14, 0.09, abs_lat) * is_dash;
		float center_m = mix(center_single, center_dbl, has_multi_lanes);

		float mid_lane_m = 0.0;
		if (has_multi_lanes > 0.5) {
			mid_lane_m = smoothstep(0.13, 0.08, abs(abs_lat - road_half_width * 0.48)) * is_dash;
		}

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

	// Damp river-edge / wet rain darkening + natural rain puddles
	float puddle = smoothstep(0.48, 0.78, d_macro.b) * wetness * (w_road + w_mud);
	float wet_dark = clamp(wetness * 0.46 + puddle * 0.36 + w_mud * 0.25, 0.0, 0.72);
	base_albedo *= mix(1.0, 0.64, wet_dark);

	// High-altitude crystalline snow accumulation
	float snow_alt = smoothstep(snow_height - 16.0, snow_height + 24.0, v_world_pos.y + d_macro.r * 11.0);
	float snow_factor = snow_alt * smoothstep(0.48, 0.78, v_upness) * (1.0 - w_mud * 0.90 - w_road * 0.82);
	vec3 t_snow = (texture_detail_level >= 1 && snow_factor > 0.02) ? texture(snow_albedo_tex, uv_world * 0.9).rgb : vec3(0.95);
	vec3 final_albedo = mix(base_albedo, t_snow * snow_color, snow_factor);

	// Physical Aerial Perspective Distance Haze (softens & desaturates distant mountains into matching sky horizon!)
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float height_falloff = exp(-max(0.0, v_world_pos.y - 30.0) * 0.0022);
	float aerial_haze = clamp(1.0 - exp(-cam_dist * haze_density * (0.55 + 0.65 * height_falloff)), 0.0, 0.82);
	float luma = dot(final_albedo, vec3(0.299, 0.587, 0.114));
	vec3 soft_albedo = mix(final_albedo, vec3(luma), aerial_haze * 0.38);
	vec3 view_dir_w = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float sun_inscatter = pow(max(0.0, dot(view_dir_w, normalize(sun_dir))), 6.0) * (1.0 - night_neon_glow);
	vec3 sky_haze = haze_color + sun_tint * (sun_inscatter * 0.22);

	ALBEDO = mix(soft_albedo, sky_haze, aerial_haze * 0.56);

	// Triplanar PBR Normal Mapping (crisp 2048x2048 stratified rock cliffs + coarse asphalt + meadow grass)
	if (texture_detail_level >= 1) {
		vec3 n_road = (w_road + w_mud > 0.02) ? texture(road_normal_tex, uv_road).rgb : vec3(0.5, 0.5, 1.0);
		vec3 n_rock = (w_rock > 0.02) ? sample_triplanar_rock(rock_normal_tex, v_world_pos, wn, 0.052).rgb : vec3(0.5, 0.5, 1.0);
		vec3 n_grass = (texture_detail_level >= 2 && w_grass > 0.02) ? texture(grass_normal_tex, uv_world).rgb : vec3(0.5, 0.5, 1.0);
		vec3 blended_n = n_road * (w_road + w_mud) + n_grass * w_grass + n_rock * w_rock;
		blended_n = mix(blended_n, vec3(0.5, 0.5, 1.0), clamp(puddle * 0.80 + paint_mask * 0.45, 0.0, 0.88));
		NORMAL_MAP = blended_n;
		NORMAL_MAP_DEPTH = normal_strength * (texture_detail_level >= 3 ? 1.45 : 1.22);
	}

	// Calibrated physically plausible roughness (non-metal = 0.0, realistic wet gloss without blinding white mirror blobs!)
	float r_road = mix(t_road.a, 0.42, paint_mask * 0.45);
	float base_rough = r_road * w_road + 0.34 * w_mud + t_grass.a * w_grass + t_rock.a * w_rock;
	float wet_rough = mix(0.46, 0.22, puddle);
	base_rough = mix(base_rough, wet_rough, clamp(wetness * 0.52 + puddle * 0.72, 0.0, 0.88));
	ROUGHNESS = clamp(mix(base_rough, 0.72, snow_factor), 0.18, 0.96);
	SPECULAR = mix(0.44, 0.72, clamp(max(w_mud * 0.7, wetness * 0.7 + puddle), 0.0, 1.0));
	METALLIC = 0.0;

	// Dynamic storm lightning illumination + subtle night neon highway markings
	vec3 emit_col = vec3(0.0);
	if (night_neon_glow > 0.01 && paint_mask > 0.05) {
		emit_col += paint_col * (paint_mask * night_neon_glow * 0.75);
	}
	if (lightning_flash > 0.01) {
		emit_col += final_albedo * vec3(0.42, 0.56, 0.78) * (lightning_flash * 0.48);
	}
	// Subtle distant aerial horizon emission prevents distant mountains turning black against glowing horizon
	emit_col += sky_haze * (aerial_haze * 0.14 * (1.0 - night_neon_glow * 0.7));
	EMISSION = emit_col;
}
