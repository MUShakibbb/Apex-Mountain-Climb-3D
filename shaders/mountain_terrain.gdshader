shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Ultra-fast 60+ FPS Android Vulkan Mobile multi-biome terrain shader.
// Uses pre-baked hardware-mipmapped RGBA detail texture (2 TMU reads vs 340 ALU noise ops!).
// Vertex COLOR channels: R = Dirt Road, G = Wet Mud/Riverbed, B = Alpine Grass, remainder = Cliff Rock.

uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 road_color : source_color = vec3(0.48, 0.38, 0.27);
uniform vec3 mud_color : source_color = vec3(0.18, 0.13, 0.09);
uniform vec3 grass_color : source_color = vec3(0.22, 0.45, 0.18);
uniform vec3 rock_color : source_color = vec3(0.43, 0.41, 0.39);
uniform vec3 snow_color : source_color = vec3(0.91, 0.94, 0.98);
uniform float snow_height = 145.0;
uniform float wetness = 0.0;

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

	// Steep slopes expose stratified cliff rock outside roadbed
	float cliff_mask = smoothstep(0.75, 0.45, v_upness) * (1.0 - w_road * 0.88 - w_mud * 0.90);
	w_grass *= (1.0 - cliff_mask);

	float w_rock = max(0.0, 1.0 - (w_road + w_mud + w_grass));
	float inv_sum = 1.0 / max(0.001, w_road + w_mud + w_grass + w_rock);
	w_road *= inv_sum;
	w_mud *= inv_sum;
	w_grass *= inv_sum;
	w_rock *= inv_sum;

	// Only 2 hardware-mipmapped texture fetches per pixel — blazing fast on mobile GPUs!
	vec4 d_macro = texture(detail_tex, v_world_pos.xz * 0.045);
	vec4 d_fine = texture(detail_tex, v_world_pos.xz * 0.34 + vec2(v_world_pos.y * 0.18, 0.0));

	vec3 c_road = road_color * (0.78 + 0.28 * d_macro.g + 0.18 * d_fine.b);
	vec3 c_mud = mud_color * (0.72 + 0.36 * d_macro.r + 0.16 * d_fine.g);
	vec3 c_grass = mix(grass_color * 0.78, grass_color * 1.24, d_macro.r * 0.65 + d_fine.g * 0.35);
	vec3 c_rock = rock_color * (0.70 + 0.38 * d_fine.a + 0.18 * d_macro.b);

	vec3 base_albedo = c_road * w_road + c_mud * w_mud + c_grass * w_grass + c_rock * w_rock;

	// Rain/riverbank darkening when wet
	base_albedo *= mix(1.0, 0.80, wetness * 0.65);

	// High-altitude snowline
	float snow_alt = smoothstep(snow_height - 14.0, snow_height + 22.0, v_world_pos.y + d_macro.r * 9.0);
	float snow_factor = snow_alt * smoothstep(0.52, 0.80, v_upness) * (1.0 - w_mud * 0.90 - w_road * 0.70);

	ALBEDO = mix(base_albedo, snow_color * (0.90 + 0.10 * d_fine.b), snow_factor);

	float base_rough = 0.86 * w_road + 0.28 * w_mud + 0.90 * w_grass + 0.82 * w_rock;
	base_rough = mix(base_rough, base_rough * 0.58, wetness);
	ROUGHNESS = clamp(mix(base_rough, 0.72, snow_factor), 0.18, 0.96);
	SPECULAR = mix(0.42, 0.56, max(w_mud, wetness));
	METALLIC = 0.0;
}
