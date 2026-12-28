shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// v4.3 PBR Tire Rubber & Metallic Alloy Rim Shader (1 Draw Call per Wheel!)
// - Dark vulcanized tire rubber + tread wear + trapped trail mud: strictly METALLIC = 0.0, high roughness
// - Alloy rims, brake rotors & center hubs: METALLIC = 0.96, low polished roughness catching sky reflections

uniform float wetness = 0.0;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float radial = length(v_local_pos.yz);

	// Rubber carcass & tread lugs have dark vulcanized color & outer radial zone
	float is_rubber = (1.0 - smoothstep(0.14, 0.24, luma)) * smoothstep(0.22, 0.32, radial);
	float is_metal = 1.0 - is_rubber;

	// Subtle mud & road dust clinging to outer tire sidewalls & tread grooves
	float mud_band = smoothstep(0.32, 0.45, radial) * (0.5 + 0.5 * sin(atan(v_local_pos.z, v_local_pos.y) * 14.0)) * is_rubber;
	vec3 mud_tint = mix(vec3(0.28, 0.21, 0.14), vec3(0.14, 0.10, 0.07), wetness);
	col = mix(col, mud_tint, mud_band * 0.32);

	ALBEDO = col;
	// Strictly non-metal rubber (0.0) vs polished alloy rims & steel brake rotors (0.95)
	METALLIC = is_metal * 0.95;
	float r_rubber = mix(0.86, 0.48, wetness * 0.65);
	float r_metal = 0.20;
	ROUGHNESS = mix(r_metal, r_rubber, is_rubber);
	SPECULAR = mix(0.55, 0.38, is_rubber);
}
