shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Mobile-optimized 60+ FPS crystal-clear flowing mountain river & lake shader (v3.0).
// Smooth organic dual-layer ripples, transparent depth tinting, sun specular glints, and soft bank foam.

uniform sampler2D water_noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.12, 0.64, 0.74);
uniform vec3 deep_color : source_color = vec3(0.03, 0.24, 0.44);
uniform vec3 foam_color : source_color = vec3(0.92, 0.98, 1.0);
uniform vec2 flow_dir = vec2(1.0, 0.2);
uniform float flow_speed = 1.25;
uniform float wave_height = 0.055;
uniform float water_alpha = 0.62;

varying vec3 v_wpos;
varying float v_edge_foam;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_edge_foam = COLOR.r;
	float t = TIME * flow_speed;
	float w1 = sin(wp.x * 1.15 + wp.z * 0.85 + t * 2.0);
	float w2 = cos(wp.x * 0.75 - wp.z * 1.35 - t * 1.6);
	float w3 = sin((wp.x - wp.z) * 2.1 + t * 2.8) * 0.35;
	float amp = wave_height * (1.0 - v_edge_foam * 0.65);
	VERTEX.y += (w1 * 0.5 + w2 * 0.35 + w3 * 0.15) * amp;

	NORMAL = normalize(vec3(-(w1 + w3) * amp * 1.8, 1.0, -(w2 - w3) * amp * 1.8));
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 dir = normalize(flow_dir + vec2(0.0001));
	vec2 uv1 = v_wpos.xz * 0.09 - dir * (TIME * flow_speed * 0.22);
	vec2 uv2 = v_wpos.xz * 0.19 - dir * (TIME * flow_speed * 0.36) + vec2(0.41, 0.27);

	vec4 n1 = texture(water_noise_tex, uv1);
	vec4 n2 = texture(water_noise_tex, uv2);
	float ripple = (n1.r * 0.55 + n2.g * 0.45);
	float caustic = smoothstep(0.54, 0.82, (n1.g + n2.b) * 0.5);

	// Perturb normal smoothly from flowing noise so water shimmers organically (never stripes/blocks!)
	NORMAL = normalize(NORMAL + vec3((n1.r - 0.5) * 0.22, 0.0, (n2.g - 0.5) * 0.22));

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.5);

	vec3 water_col = mix(deep_color, shallow_color, clamp(v_edge_foam * 0.55 + ripple * 0.40, 0.0, 1.0));
	water_col += shallow_color * (caustic * 0.24);
	water_col = mix(water_col, vec3(0.70, 0.88, 0.98), fresnel * 0.46);

	float shore_foam = smoothstep(0.72, 0.96, v_edge_foam + (ripple - 0.5) * 0.28) * 0.72;
	float crest_foam = smoothstep(0.76, 0.92, ripple) * 0.28;
	float total_foam = clamp(max(shore_foam, crest_foam), 0.0, 0.85);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ALPHA = clamp(mix(water_alpha, 0.86, total_foam * 0.75 + fresnel * 0.25), 0.46, 0.88);
	ROUGHNESS = mix(0.06, 0.52, total_foam);
	SPECULAR = 0.88;
	METALLIC = 0.08;
}
