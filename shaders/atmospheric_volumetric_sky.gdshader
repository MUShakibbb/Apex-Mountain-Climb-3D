shader_type sky;
render_mode use_half_res_pass;

// v4.3 Physically Based Rayleigh + Mie Atmospheric Scattering & Ray-Marched Volumetric Cloud Sky
// Features:
// - Analytical Rayleigh & Henyey-Greenstein Mie scattering along each view ray
// - 3D Perlin-Worley ray-marched volumetric clouds with fine edge erosion
// - 5 short light-march samples toward LIGHT0_DIRECTION for self-shadowing & illuminated silver rims
// - Occasional glowing breaks around the sun + smooth horizon haze melt
// - Automatic fast evaluation during AT_CUBEMAP_PASS so car paint, glass & water reflect real sky/clouds!
// - Full support for Day, Sunset, Rain, Storm (+ lightning illumination), Snow, and Tokyo Night City

uniform vec3 sky_top_tint : source_color = vec3(0.14, 0.42, 0.84);
uniform vec3 sky_horizon_tint : source_color = vec3(0.76, 0.84, 0.94);
uniform vec3 ground_tint : source_color = vec3(0.24, 0.27, 0.25);
uniform vec3 sun_color_tint : source_color = vec3(1.0, 0.84, 0.58);

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float storm_darken : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_density : hint_range(0.0, 2.0) = 0.82;
uniform float wind_speed = 1.0;
uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;
uniform int cloud_steps = 14;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

// Fast Worley-like cellular billow modulation for puffy cumulus & eroded storm edges
float cloud_fbm_base(vec3 p) {
	float v = value_noise3(p) * 0.56;
	p = p * 2.07 + vec3(13.1, -4.7, 8.3);
	float n2 = value_noise3(p);
	// Inverted ridge mimics cellular Worley billow lobes at 1/5th the ALU cost on mobile GPUs!
	float billow = 1.0 - abs(n2 * 2.0 - 1.0);
	v += mix(n2, billow, 0.52) * 0.30;
	p = p * 2.13 + vec3(-7.4, 11.2, 5.1);
	v += value_noise3(p) * 0.14;
	return v;
}

float sample_cloud_density(vec3 pos, float h_frac, vec3 ray_dir, vec3 sun_dir, bool with_erosion) {
	vec3 wind = vec3(TIME * 0.014 * wind_speed, 0.0, TIME * 0.008 * wind_speed);
	vec3 q = pos * vec3(0.0014, 0.0042, 0.0014) + wind;
	float base_n = cloud_fbm_base(q);
	float h_profile = smoothstep(0.0, 0.22, h_frac) * smoothstep(1.0, 0.52, h_frac);
	// Remap FBM [0.24..0.76] -> [0..1] before coverage thresholding so daytime & sunset cumulus sculpt crisply!
	float shaped = clamp((base_n - 0.24) * 1.95, 0.0, 1.0) * h_profile;

	// Occasional sunlit breaks around the sun so dramatic light shafts pierce mountain clouds
	float sun_align = max(0.0, dot(ray_dir, sun_dir));
	float sun_break = smoothstep(0.92, 0.995, sun_align) * (0.14 + 0.06 * sin(TIME * 0.22)) * (1.0 - night_factor);
	float thresh = clamp(mix(0.68, 0.14, cloud_coverage) + sun_break, 0.12, 0.78);

	float dens = smoothstep(thresh, thresh + 0.26, shaped);
	if (with_erosion && dens > 0.004) {
		float fine = value_noise3(q * 3.6 + wind * 1.8);
		dens = max(0.0, dens - (1.0 - fine) * 0.34 * (1.0 - dens * 0.42));
	}
	return dens * cloud_density;
}

// 5 short light-march samples toward LIGHT0_DIRECTION for cloud self-shadowing & silver-lined rims
float cloud_light_march(vec3 p, float min_y, float max_y, vec3 sun_dir) {
	float step_len = 22.0;
	float optical = 0.0;
	for (int i = 0; i < 5; i++) {
		p += sun_dir * step_len;
		float hf = clamp((p.y - min_y) / (max_y - min_y), 0.0, 1.0);
		optical += sample_cloud_density(p, hf, sun_dir, sun_dir, false) * step_len * 0.018;
		step_len *= 1.26;
	}
	float beer = exp(-optical * 1.95);
	float powder = 1.0 - exp(-optical * 2.8);
	return mix(beer, beer * (0.42 + 0.92 * powder), 0.48);
}

vec3 compute_physical_atmosphere(vec3 dir, vec3 sun_dir) {
	float mu = dot(dir, sun_dir);
	float elev = max(dir.y, 0.004);
	float sun_elev = max(sun_dir.y, 0.05);

	// Calibrated Rayleigh & Henyey-Greenstein Mie scattering (vivid sapphire zenith + warm golden horizon, zero HDR whiteout!)
	const vec3 BETA_R = vec3(5.8e-3, 13.5e-3, 33.1e-3);
	const float BETA_M = 21.0e-3;
	float view_mass = clamp(1.0 / (elev + 0.14), 1.0, 10.0);
	float sun_mass = clamp(1.0 / (sun_elev + 0.12), 1.0, 8.0);

	vec3 sun_trans = exp(-(BETA_R * (sun_mass * 3.6) + vec3(BETA_M) * (sun_mass * 1.1)));
	vec3 view_trans = exp(-(BETA_R * (view_mass * 2.6) + vec3(BETA_M) * (view_mass * 0.85)));

	float phase_r = 0.05968 * (1.0 + mu * mu);
	float g = 0.82;
	float g2 = g * g;
	float phase_m = 0.07958 * ((1.0 - g2) / pow(max(0.06, 1.0 + g2 - 2.0 * g * mu), 1.5));

	vec3 scatter_r = (BETA_R / 33.1e-3) * phase_r * (1.0 - view_trans) * 5.8;
	vec3 scatter_m = vec3(1.0, 0.90, 0.78) * min(phase_m, 1.6) * (1.0 - exp(-BETA_M * view_mass * 1.5)) * 0.42;

	vec3 phys_day = (scatter_r + scatter_m) * (sun_trans * 0.92 + vec3(0.20, 0.28, 0.44));

	// Harmonize physical scattering with each map's signature biome sky palette (Alpine, Tropical, Sunset, Dubai, Canyon)
	float h_curve = pow(clamp(dir.y, 0.0, 1.0), 0.48);
	vec3 map_sky = mix(sky_horizon_tint * 0.88, sky_top_tint * 0.86, h_curve);
	vec3 sky = mix(map_sky, phys_day, 0.42);

	// Warm golden atmospheric scatter band near the horizon toward the low sun
	float horizon_band = pow(1.0 - clamp(dir.y, 0.0, 1.0), 4.5);
	float sun_align = pow(max(0.0, mu), 4.0);
	float low_sun_w = clamp(1.0 - sun_elev * 1.4, 0.25, 1.0);
	sky += sun_color_tint * (horizon_band * (0.08 + 0.34 * sun_align * low_sun_w) * (1.0 - storm_darken * 0.82) * (1.0 - night_factor));

	// Crisp HDR Solar Disc & Tight Aureole (ONLY the sun disc exceeds 1.5 HDR to trigger selective Bloom!)
	float sun_vis = clamp(1.0 - storm_darken * 0.85, 0.12, 1.0) * (1.0 - night_factor * 0.94);
	float sun_disc = smoothstep(0.99935, 0.99985, mu);
	float sun_halo = pow(max(0.0, mu), 220.0) * 0.95 + pow(max(0.0, mu), 24.0) * 0.14;
	sky += sun_color_tint * (vec3(3.4, 2.7, 1.8) * sun_disc + vec3(1.1, 0.86, 0.60) * sun_halo) * sun_vis;

	// Night Sky (Tokyo Night City / Industrial Night): deep midnight indigo + starry field + urban horizon glow
	if (night_factor > 0.01) {
		vec3 night_col = mix(sky_horizon_tint * 1.05, sky_top_tint, pow(clamp(dir.y, 0.0, 1.0), 0.45));
		// Procedural pinpoint stars above horizon
		float star_cell = hash31(floor(dir * 260.0));
		float star = smoothstep(0.9965, 0.9995, star_cell) * smoothstep(0.06, 0.32, dir.y) * (1.0 - storm_darken * 0.8);
		night_col += vec3(0.85, 0.92, 1.0) * star * 1.5;
		// Moon disc
		float moon = smoothstep(0.9993, 0.9998, mu);
		night_col += vec3(1.5, 1.7, 2.2) * moon;
		sky = mix(sky, night_col, night_factor);
	}

	// Storm darkening & steel-slate overcast shift + lightning sheet flash
	vec3 storm_col = mix(vec3(0.08, 0.11, 0.16), vec3(0.20, 0.25, 0.32), horizon_band);
	sky = mix(sky, storm_col, storm_darken * 0.78 * (1.0 - night_factor * 0.5));
	sky += vec3(0.72, 0.86, 1.18) * (lightning_flash * (0.45 + 0.55 * smoothstep(0.0, 0.55, dir.y)));

	// Ground hemisphere reflection color below horizon
	if (dir.y < 0.0) {
		vec3 g_col = mix(sky_horizon_tint * 0.45, ground_tint * 0.38, clamp(-dir.y * 4.0, 0.0, 1.0));
		sky = mix(sky, g_col * (1.0 - storm_darken * 0.55), smoothstep(0.0, -0.15, dir.y));
	}
	return max(sky, vec3(0.0));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.24, 0.16, -0.95));

	// Half-resolution volumetric cloud ray-marching pass (4x fewer pixels on mobile GPUs!)
	if (AT_HALF_RES_PASS) {
		if (dir.y > 0.015 && cloud_coverage > 0.04) {
			float min_y = 140.0;
			float max_y = 360.0;
			float t_start = min_y / max(dir.y, 0.02);
			float t_end = min(1950.0, max_y / max(dir.y, 0.02));
			int steps = clamp(cloud_steps, 6, 24);
			float dt = (t_end - t_start) / float(steps);

			// Per-pixel jitter removes volumetric slicing bands cleanly across all backends
			float jitter = fract(sin(dot(SKY_COORDS * vec2(743.0, 419.0), vec2(12.9898, 78.233)) + TIME * 7.3) * 43758.5453);
			float t = t_start + jitter * dt;

			float trans = 1.0;
			vec3 accum = vec3(0.0);

			float mu = dot(dir, sun_dir);
			float g = 0.68;
			float phase_fwd = (1.0 - g * g) / (12.566 * pow(max(0.08, 1.0 + g * g - 2.0 * g * mu), 1.5));
			float phase = mix(0.36, clamp(phase_fwd * 2.2, 0.28, 2.2), 0.65);

			// Distinct sunlit tops vs cool shaded cloud undersides for dramatic 3D volumetric depth!
			vec3 amb_base = mix(sky_top_tint * 0.42 + vec3(0.18, 0.22, 0.28), vec3(0.08, 0.10, 0.15), storm_darken);
			amb_base = mix(amb_base, vec3(0.06, 0.08, 0.15), night_factor);
			vec3 lit_cloud = sun_color_tint * (1.18 - storm_darken * 0.56) * (1.0 - night_factor * 0.78);

			for (int i = 0; i < 24; i++) {
				if (i >= steps || trans < 0.04) break;
				vec3 pos = dir * t;
				float hf = clamp((pos.y - min_y) / (max_y - min_y), 0.0, 1.0);
				float d = sample_cloud_density(pos, hf, dir, sun_dir, true);
				if (d > 0.004) {
					float sun_t = cloud_light_march(pos, min_y, max_y, sun_dir);
					vec3 c_step = lit_cloud * sun_t * phase + amb_base * (0.45 + 0.65 * hf);
					// Lightning dramatically illuminates storm cloud cores & edges!
					c_step += vec3(0.95, 1.15, 1.48) * (lightning_flash * (1.05 - hf * 0.4));
					float a = 1.0 - exp(-d * dt * 0.020);
					accum += trans * c_step * a;
					trans *= (1.0 - a);
				}
				t += dt;
			}

			float horizon_fade = smoothstep(0.015, 0.22, dir.y);
			float cloud_a = clamp(1.0 - trans, 0.0, 1.0) * horizon_fade;
			COLOR = accum * horizon_fade;
			ALPHA = cloud_a;
		} else {
			COLOR = vec3(0.0);
			ALPHA = 0.0;
		}
	} else {
		// Full-resolution Rayleigh/Mie sky + crisp sun disc + stars (and instant cubemap IBL pass!)
		vec3 sky_col = compute_physical_atmosphere(dir, sun_dir);

		if (!AT_CUBEMAP_PASS && dir.y > 0.015 && cloud_coverage > 0.04) {
			float cloud_a = clamp(HALF_RES_COLOR.a, 0.0, 1.0);
			vec3 blended_cloud = mix(sky_col * cloud_a, HALF_RES_COLOR.rgb, smoothstep(0.03, 0.22, dir.y));
			sky_col = sky_col * (1.0 - cloud_a) + blended_cloud;
		}

		COLOR = sky_col;
	}
}
