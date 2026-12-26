shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// v4.0 AAA Realistic Fresnel Reflective Water, Ocean & Waterfall Cascade Shader (Vulkan Mobile Optimized)
// Dual counter-scrolling 1024x1024 normal maps, lacy cellular whitewater shoreline/waterfall foam,
// Schlick Fresnel sky/sun reflection, depth caustics, and organic wave swells.

uniform sampler2D water_normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D water_normal_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D water_foam_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D water_noise_tex : filter_linear_mipmap, repeat_enable;

uniform vec3 shallow_color : source_color = vec3(0.08, 0.72, 0.80);
uniform vec3 deep_color : source_color = vec3(0.02, 0.22, 0.44);
uniform vec3 sky_reflect_color : source_color = vec3(0.62, 0.84, 0.98);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 1.0);

uniform vec2 flow_dir = vec2(1.0, 0.2);
uniform float flow_speed = 1.25;
uniform float wave_height = 0.075;
uniform float water_alpha = 0.74;
uniform float normal_scale = 1.05;
uniform float is_waterfall = 0.0;

varying vec3 v_wpos;
varying float v_edge_foam;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_edge_foam = COLOR.r;
	float t = TIME * flow_speed;

	if (is_waterfall < 0.5) {
		float w1 = sin(wp.x * 0.95 + wp.z * 0.75 + t * 2.1);
		float w2 = cos(wp.x * 0.62 - wp.z * 1.25 - t * 1.7);
		float w3 = sin((wp.x - wp.z) * 1.85 + t * 2.9) * 0.35;
		float amp = wave_height * (1.0 - v_edge_foam * 0.55);
		VERTEX.y += (w1 * 0.50 + w2 * 0.35 + w3 * 0.15) * amp;
		NORMAL = normalize(vec3(-(w1 + w3) * amp * 1.6, 1.0, -(w2 - w3) * amp * 1.6));
	}
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 dir = normalize(flow_dir + vec2(0.0001));
	vec2 base_coord = (is_waterfall > 0.5) ? vec2(UV.x * 2.2, UV.y * 5.5) : (v_wpos.xz * 0.085);

	vec2 uv_a = base_coord - dir * (TIME * flow_speed * 0.18);
	vec2 uv_b = base_coord * 1.75 - dir * (TIME * flow_speed * 0.31) + vec2(0.37, 0.61);

	vec3 na = texture(water_normal_a, uv_a).rgb;
	vec3 nb = texture(water_normal_b, uv_b).rgb;
	// Reoriented normal blend
	vec3 blended_norm = normalize(vec3((na.xy - 0.5) + (nb.xy - 0.5), 1.0)) * 0.5 + 0.5;
	NORMAL_MAP = blended_norm;
	NORMAL_MAP_DEPTH = normal_scale;

	vec4 foam_s1 = texture(water_foam_tex, base_coord * 1.4 - dir * (TIME * flow_speed * 0.24));
	vec4 foam_s2 = texture(water_foam_tex, base_coord * 2.6 - dir * (TIME * flow_speed * 0.38) + vec2(0.21, 0.49));
	float lace = clamp(foam_s1.a * 0.65 + foam_s2.a * 0.55, 0.0, 1.0);

	float wave_crest = clamp((na.r - 0.5) + (nb.g - 0.5) + 0.5, 0.0, 1.0);
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.8);

	// Depth & caustic color transition
	float shallow_mix = clamp(v_edge_foam * 0.68 + wave_crest * 0.32, 0.0, 1.0);
	vec3 water_col = mix(deep_color, shallow_color, shallow_mix);
	float caustic = smoothstep(0.45, 0.85, lace * wave_crest * 1.45);
	water_col += shallow_color * (caustic * 0.28 * (0.4 + 0.6 * shallow_mix));

	// Crisp Fresnel sky & sun horizon reflection
	water_col = mix(water_col, sky_reflect_color, clamp(fresnel * 0.72, 0.0, 0.82));

	// Realistic lacy shoreline transitions & cascading whitewater waterfall foam
	float shore_foam = smoothstep(0.38, 0.88, v_edge_foam + lace * 0.44) * (0.45 + 0.55 * lace);
	float crest_foam = smoothstep(0.68, 0.92, wave_crest * (0.55 + 0.45 * lace)) * 0.42;
	float waterfall_foam = is_waterfall * clamp(0.42 + lace * 0.65, 0.0, 0.95);
	float total_foam = clamp(max(max(shore_foam, crest_foam), waterfall_foam), 0.0, 0.94);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ALPHA = clamp(mix(water_alpha, 0.94, max(total_foam * 0.85, fresnel * 0.45)), 0.52, 0.96);
	ROUGHNESS = mix(0.045, 0.58, total_foam);
	SPECULAR = 0.95;
	METALLIC = mix(0.14, 0.0, total_foam);
}
