class_name WeatherSystem
extends Node3D

# v4.3 Physically Coupled Atmosphere, Volumetric Cloud & Storm Weather Controller:
# Drives atmospheric_volumetric_sky.gdshader, sun lighting, precipitation, wind gusts,
# terrain aerial haze, foliage wind sway, and storm lightning/thunder across all 10 maps!

var weather_mode: String = "clear"
var follow_camera: Camera3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var terrain_builder: MountainTerrainBuilder

var _precip_particles: CPUParticles3D
var _base_sun_energy: float = 1.35
var _base_haze_color: Color = Color(0.72, 0.82, 0.92)
var _base_haze_density: float = 0.00055
var _base_wind_strength: float = 0.25
var _lightning_timer: float = 8.0
var _flash_alpha: float = 0.0
var _pending_thunder: float = -1.0
var _is_night: bool = false


func setup(mode: String, cam: Camera3D, sun: DirectionalLight3D, wenv: WorldEnvironment, env_cfg: Dictionary, terrain: MountainTerrainBuilder = null) -> void:
	weather_mode = mode
	follow_camera = cam
	sun_light = sun
	world_env = wenv
	terrain_builder = terrain
	_is_night = (weather_mode == "night_clear")

	for c in get_children():
		c.queue_free()
	_precip_particles = null

	_apply_atmosphere_preset(env_cfg)
	_build_precipitation_emitter()
	_push_terrain_atmosphere()


func set_particles_enabled(enabled: bool) -> void:
	if _precip_particles != null:
		_precip_particles.emitting = enabled
		_precip_particles.visible = enabled


func is_dark_condition() -> bool:
	return weather_mode in ["night_clear", "storm", "rain"]


func get_lightning_flash() -> float:
	return _flash_alpha


func get_wind_strength() -> float:
	return _base_wind_strength


func _get_sky_shader_mat() -> ShaderMaterial:
	if world_env != null and world_env.environment != null and world_env.environment.sky != null:
		return world_env.environment.sky.sky_material as ShaderMaterial
	return null


func _apply_atmosphere_preset(env_cfg: Dictionary) -> void:
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	var sky_mat := _get_sky_shader_mat()

	var sky_top: Color = env_cfg.get("sky_top", Color(0.12, 0.42, 0.84))
	var sky_hor: Color = env_cfg.get("sky_horizon", Color(0.72, 0.84, 0.95))
	var gnd_hor: Color = env_cfg.get("ground_horizon", Color(0.28, 0.34, 0.30))
	var sun_col: Color = env_cfg.get("sun_color", Color(1.0, 0.88, 0.68))

	var cloud_cov := 0.38
	var cloud_dens := 0.72
	var storm_dark := 0.0
	var night_f := 0.0
	var wind_spd := 0.85

	match weather_mode:
		"night_clear":
			sky_top = env_cfg.get("sky_top", Color(0.02, 0.03, 0.09))
			sky_hor = env_cfg.get("sky_horizon", Color(0.11, 0.09, 0.24))
			gnd_hor = env_cfg.get("ground_horizon", Color(0.05, 0.05, 0.10))
			sun_col = env_cfg.get("sun_color", Color(0.58, 0.72, 0.98))
			env.ambient_light_energy = 0.62
			env.fog_light_color = env_cfg.get("fog_color", Color(0.09, 0.08, 0.19))
			env.fog_density = float(env_cfg.get("fog_density", 0.0010))
			cloud_cov = 0.34
			cloud_dens = 0.65
			storm_dark = 0.15
			night_f = 1.0
			_base_wind_strength = 0.28
			_base_haze_density = 0.00050
			if sun_light != null:
				sun_light.light_color = sun_col
				sun_light.light_energy = float(env_cfg.get("sun_energy", 0.52))
		"rain":
			sky_top = Color(0.16, 0.23, 0.34)
			sky_hor = Color(0.46, 0.54, 0.62)
			gnd_hor = Color(0.22, 0.26, 0.28)
			sun_col = Color(0.84, 0.90, 0.96)
			env.ambient_light_energy = 0.82
			env.fog_light_color = Color(0.45, 0.52, 0.60)
			env.fog_density = 0.0016
			cloud_cov = 0.74
			cloud_dens = 0.98
			storm_dark = 0.42
			wind_spd = 1.85
			_base_wind_strength = 0.72
			_base_haze_density = 0.00088
			if sun_light != null:
				sun_light.light_color = sun_col
				sun_light.light_energy = 1.05
		"storm":
			sky_top = Color(0.07, 0.11, 0.17)
			sky_hor = Color(0.26, 0.33, 0.42)
			gnd_hor = Color(0.13, 0.16, 0.20)
			sun_col = Color(0.76, 0.85, 0.96)
			env.ambient_light_energy = 0.74
			env.fog_light_color = Color(0.24, 0.30, 0.38)
			env.fog_density = 0.0021
			cloud_cov = 0.86
			cloud_dens = 1.18
			storm_dark = 0.68
			wind_spd = 2.65
			_base_wind_strength = 1.0
			_base_haze_density = 0.00115
			if sun_light != null:
				sun_light.light_color = sun_col
				sun_light.light_energy = 0.86
			_lightning_timer = 4.5
		"snow":
			sky_top = Color(0.20, 0.38, 0.64)
			sky_hor = Color(0.78, 0.86, 0.96)
			gnd_hor = Color(0.58, 0.64, 0.72)
			sun_col = Color(0.98, 0.96, 0.92)
			env.ambient_light_energy = 0.96
			env.fog_light_color = Color(0.76, 0.84, 0.94)
			env.fog_density = 0.0014
			cloud_cov = 0.60
			cloud_dens = 0.84
			storm_dark = 0.18
			wind_spd = 1.55
			_base_wind_strength = 0.62
			_base_haze_density = 0.00078
			if sun_light != null:
				sun_light.light_color = sun_col
				sun_light.light_energy = 1.32
		"sunset":
			sky_top = env_cfg.get("sky_top", Color(0.14, 0.22, 0.54))
			sky_hor = env_cfg.get("sky_horizon", Color(0.94, 0.54, 0.26))
			gnd_hor = env_cfg.get("ground_horizon", Color(0.36, 0.24, 0.18))
			sun_col = env_cfg.get("sun_color", Color(1.0, 0.72, 0.40))
			env.ambient_light_energy = 0.78
			env.fog_light_color = env_cfg.get("fog_color", Color(0.84, 0.54, 0.34))
			env.fog_density = float(env_cfg.get("fog_density", 0.00080))
			cloud_cov = 0.54
			cloud_dens = 0.94
			storm_dark = 0.06
			wind_spd = 1.05
			_base_wind_strength = 0.35
			_base_haze_density = 0.00056
			if sun_light != null:
				sun_light.light_color = sun_col
				sun_light.light_energy = 1.32
				# Dramatic low ~12 deg golden horizon sun illuminating the mountain route!
				sun_light.rotation_degrees.x = -12.5
		_:
			env.ambient_light_energy = 0.84
			env.fog_light_color = env_cfg.get("fog_color", Color(0.64, 0.78, 0.92))
			env.fog_density = float(env_cfg.get("fog_density", 0.00068))
			cloud_cov = 0.48
			cloud_dens = 0.90
			storm_dark = 0.0
			wind_spd = 0.90
			_base_wind_strength = 0.26
			_base_haze_density = 0.00048

	if sky_mat != null:
		sky_mat.set_shader_parameter("sky_top_tint", sky_top)
		sky_mat.set_shader_parameter("sky_horizon_tint", sky_hor)
		sky_mat.set_shader_parameter("ground_tint", gnd_hor)
		sky_mat.set_shader_parameter("sun_color_tint", sun_col)
		sky_mat.set_shader_parameter("night_factor", night_f)
		sky_mat.set_shader_parameter("storm_darken", storm_dark)
		sky_mat.set_shader_parameter("cloud_coverage", cloud_cov)
		sky_mat.set_shader_parameter("cloud_density", cloud_dens)
		sky_mat.set_shader_parameter("wind_speed", wind_spd)
		sky_mat.set_shader_parameter("lightning_flash", 0.0)

	_base_haze_color = env.fog_light_color
	if sun_light != null:
		_base_sun_energy = sun_light.light_energy


func set_cloud_quality(quality: String) -> void:
	var sky_mat := _get_sky_shader_mat()
	if sky_mat == null:
		return
	var steps := 14
	match quality:
		"turbo", "low":
			steps = 8
		"high":
			steps = 18
		"ultra":
			steps = 22
		_:
			steps = 14
	sky_mat.set_shader_parameter("cloud_steps", steps)


func _push_terrain_atmosphere() -> void:
	if terrain_builder == null:
		return
	var s_dir := Vector3(0.24, 0.22, -0.94).normalized()
	var s_tint := Color(1.0, 0.86, 0.64)
	if sun_light != null:
		# Godot DirectionalLight3D shines along -Z, so direction TOWARD sun is +Z of basis
		s_dir = sun_light.global_transform.basis.z.normalized()
		s_tint = sun_light.light_color
	terrain_builder.set_atmosphere_params(s_dir, s_tint, _base_haze_color, _base_haze_density, _base_wind_strength, _flash_alpha)


func _build_precipitation_emitter() -> void:
	if not (weather_mode in ["rain", "storm", "snow"]):
		return

	var q_mult := 0.85
	if GameState != null:
		var q := String(GameState.settings.get("graphics_quality", "high"))
		q_mult = 0.45 if q in ["turbo", "low"] else (1.20 if q in ["high", "ultra"] else 0.80)

	_precip_particles = CPUParticles3D.new()
	_precip_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_precip_particles.emission_box_extents = Vector3(18.0, 2.0, 18.0)

	if weather_mode == "snow":
		var flake := QuadMesh.new()
		flake.size = Vector2(0.16, 0.16)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = MountainTerrainBuilder.get_soft_radial_particle_texture()
		fmat.albedo_color = Color(0.96, 0.98, 1.0, 0.88)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		fmat.billboard_keep_scale = true
		flake.material = fmat

		_precip_particles.mesh = flake
		_precip_particles.amount = maxi(40, int(90.0 * q_mult))
		_precip_particles.lifetime = 2.2
		_precip_particles.direction = Vector3(0.45, -1.0, -0.30).normalized()
		_precip_particles.spread = 24.0
		_precip_particles.gravity = Vector3(1.5, -3.4, -0.8)
		_precip_particles.initial_velocity_min = 3.0
		_precip_particles.initial_velocity_max = 5.4
	else:
		var streak := QuadMesh.new()
		streak.size = Vector2(0.026, 0.82)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.78, 0.89, 1.0, 0.42 if weather_mode == "rain" else 0.56)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		rmat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		rmat.distance_fade_min_distance = 2.8
		rmat.distance_fade_max_distance = 5.5
		streak.material = rmat

		_precip_particles.mesh = streak
		var base_amt := 90.0 if weather_mode == "rain" else 130.0
		_precip_particles.amount = maxi(42, int(base_amt * q_mult))
		_precip_particles.lifetime = 0.68
		_precip_particles.direction = Vector3(0.22, -1.0, -0.18).normalized()
		_precip_particles.spread = 5.0
		_precip_particles.gravity = Vector3(3.2, -25.0, -2.2)
		_precip_particles.initial_velocity_min = 17.0
		_precip_particles.initial_velocity_max = 24.0

	_precip_particles.emitting = true
	add_child(_precip_particles)


func _process(delta: float) -> void:
	if follow_camera != null and is_instance_valid(follow_camera) and _precip_particles != null and _precip_particles.visible:
		var cam_fwd := -follow_camera.global_transform.basis.z.normalized()
		_precip_particles.global_position = follow_camera.global_position + cam_fwd * 7.5 + Vector3(0.0, 10.0, 0.0)

	if weather_mode == "storm":
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = randf_range(6.0, 13.0)
			_flash_alpha = 1.0
			_pending_thunder = randf_range(0.25, 0.65)

		if _pending_thunder > 0.0:
			_pending_thunder -= delta
			if _pending_thunder <= 0.0 and AudioManager != null:
				AudioManager.play_sfx("thunder", randf_range(0.85, 1.12), -2.5)

		if _flash_alpha > 0.0:
			_flash_alpha = maxf(0.0, _flash_alpha - delta * 3.9)
			if sun_light != null:
				sun_light.light_energy = _base_sun_energy + _flash_alpha * 3.4
			var sky_mat := _get_sky_shader_mat()
			if sky_mat != null:
				sky_mat.set_shader_parameter("lightning_flash", _flash_alpha)
			_push_terrain_atmosphere()


func get_wetness_amount() -> float:
	if weather_mode == "storm":
		return 0.92
	elif weather_mode == "rain":
		return 0.78
	elif weather_mode == "night_clear":
		return 0.32
	return 0.0
