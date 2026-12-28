shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v5.0 Photorealistic 4x4 Mud-Terrain Tire Tread & Metallic Alloy Rim Shader (1 Draw Call per Wheel!)
// Wraps real 1024x1024 photorealistic tire_tread_albedo & tire_tread_normal cylindrically around the rubber
// carcass while keeping strict METALLIC = 0.0 on vulcanized rubber and 0.95 on forged alloy rims & brake discs!

uniform sampler2D tire_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tire_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wetness = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = normalize(NORMAL);
}

void fragment() {
	vec3 srgb_col = COLOR.rgb;
	float luma = dot(srgb_col, vec3(0.299, 0.587, 0.114));
	vec3 col = pow(max(srgb_col, vec3(0.0)), vec3(2.2));
	float radial = length(v_local_pos.yz);

	// Rubber tire carcass & outer tread zone vs forged alloy rim, brake disc & caliper
	float is_rubber = (1.0 - smoothstep(0.18, 0.30, luma)) * smoothstep(0.20, 0.28, radial);
	float is_metal = 1.0 - is_rubber;

	// Cylindrical wrap UV along the tire circumference for crisp knobby mud-terrain tread!
	float theta = atan(v_local_pos.z, v_local_pos.y) / 6.2831853 + 0.5;
	float tread_face = 1.0 - smoothstep(0.45, 0.85, abs(v_local_norm.x));
	vec2 tread_uv = vec2(v_local_pos.x * 2.8 + 0.5, theta * 6.0);
	vec3 t_alb = texture(tire_albedo_tex, tread_uv).rgb;
	vec3 t_nrm = texture(tire_normal_tex, tread_uv).rgb;

	// Deep vulcanized jet-black rubber sidewalls & knobby photographic mud-terrain tread
	vec3 rub_col = mix(col * 1.15 + vec3(0.008), t_alb * 0.55, tread_face * 0.90);

	// Subtle trail dust / wet mud clinging to outer tread grooves
	float mud_band = smoothstep(0.34, 0.48, radial) * (0.5 + 0.5 * sin(theta * 38.0)) * is_rubber * tread_face;
	vec3 mud_tint = mix(vec3(0.08, 0.05, 0.03), vec3(0.03, 0.02, 0.01), wetness);
	rub_col = mix(rub_col, mud_tint, mud_band * 0.26);

	ALBEDO = mix(col, rub_col, is_rubber);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), t_nrm, is_rubber * tread_face * 0.95);
	NORMAL_MAP_DEPTH = 1.45;

	// Strictly non-metal rubber (0.0) vs polished forged alloy rims & ventilated steel brake discs (0.95)
	METALLIC = is_metal * 0.95;
	float r_rubber = mix(0.86, 0.44, wetness * 0.65);
	float r_metal = 0.18;
	ROUGHNESS = mix(r_metal, r_rubber, is_rubber);
	SPECULAR = mix(0.60, 0.36, is_rubber);
}
