shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec4 mud_tint : source_color = vec4(0.14, 0.09, 0.05, 0.84);
varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ripple = sin(v_wpos.x * 3.4 + TIME * 1.4) * cos(v_wpos.z * 3.1 - TIME * 1.1);
	ALBEDO = mud_tint.rgb * (0.88 + 0.12 * ripple);
	ALPHA = mud_tint.a;
	ROUGHNESS = 0.24 + 0.05 * abs(ripple);
	SPECULAR = 0.55;
	METALLIC = 0.02;
}
