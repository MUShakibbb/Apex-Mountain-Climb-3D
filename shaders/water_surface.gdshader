shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

// Mobile-optimized 60+ FPS 3D flowing river, mountain stream & lake water shader.
// Features animated vertex waves, flowing UV current, Fresnel reflection, and whitewater foam.

uniform sampler2D water_noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.10, 0.56, 0.64);
uniform vec3 deep_color : source_color = vec3(0.04, 0.24, 0.42);
uniform vec3 foam_color : source_color = vec3(0.90, 0.96, 1.0);
uniform vec2 flow_dir = vec2(1.0, 0.2);
uniform float flow_speed = 1.35;
uniform float wave_height = 0.09;
uniform float water_alpha = 0.78;

varying vec3 v_wpos;
varying float v_edge_foam;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// COLOR.r carries riverbank shoreline proximity (1.0 at shore, 0.0 in deep channel)
	v_edge_foam = COLOR.r;
	float t = TIME * flow_speed;
	float w1 = sin(wp.x * 1.35 + wp.z * 0.95 + t * 2.2);
	float w2 = cos(wp.x * 0.85 - wp.z * 1.55 - t * 1.7);
	float amp = wave_height * (1.0 - v_edge_foam * 0.55);
	VERTEX.y += (w1 * 0.6 + w2 * 0.4) * amp;

	// Perturb vertex normal cheaply for dynamic sun sparkles on ripples
	NORMAL = normalize(vec3(-w1 * amp * 1.4, 1.0, -w2 * amp * 1.4));
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 dir = normalize(flow_dir + vec2(0.0001));
	vec2 uv1 = v_wpos.xz * 0.14 - dir * (TIME * flow_speed * 0.28);
	vec2 uv2 = v_wpos.xz * 0.27 - dir * (TIME * flow_speed * 0.44) + vec2(0.37, 0.61);

	vec4 n1 = texture(water_noise_tex, uv1);
	vec4 n2 = texture(water_noise_tex, uv2);
	float ripple = (n1.r + n2.g) * 0.5;

	// Fresnel glancing sky highlight
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	vec3 water_col = mix(deep_color, shallow_color, clamp(v_edge_foam * 0.7 + ripple * 0.45, 0.0, 1.0));
	water_col = mix(water_col, vec3(0.62, 0.82, 0.96), fresnel * 0.52);

	// Shoreline & rapids whitewater foam streaks
	float rapids_foam = smoothstep(0.67, 0.84, ripple) * 0.55;
	float shore_foam = smoothstep(0.55, 0.92, v_edge_foam + (ripple - 0.5) * 0.35);
	float total_foam = clamp(max(rapids_foam, shore_foam), 0.0, 1.0);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ALPHA = clamp(mix(water_alpha, 0.95, total_foam + fresnel * 0.25), 0.55, 0.97);
	ROUGHNESS = mix(0.09, 0.65, total_foam);
	SPECULAR = 0.82;
	METALLIC = 0.06;
}
