class_name WeatherSystem
extends Node3D

# v4.0 Dynamic 60+ FPS 3D Racing Weather & Day/Night Atmosphere Controller:
# Supports "clear", "sunset", "rain", "storm", "snow", and "night_clear" (Tokyo Night / Industrial City)!

var weather_mode: String = "clear"
var follow_camera: Camera3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment

var _precip_particles: CPUParticles3D
var _base_sun_energy: float = 1.25
var _base_sky_horizon: Color = Color(0.65, 0.80, 0.92)
var _lightning_timer: float = 8.0
var _flash_alpha: float = 0.0
var _pending_thunder: float = -1.0


func setup(mode: String, cam: Camera3D, sun: DirectionalLight3D, wenv: WorldEnvironment, env_cfg: Dictionary) -> void:
	weather_mode = mode
	follow_camera = cam
	sun_light = sun
	world_env = wenv

	for c in get_children():
		c.queue_free()
	_precip_particles = null

	_apply_atmosphere_preset(env_cfg)
	_build_precipitation_emitter()


func set_particles_enabled(enabled: bool) -> void:
	if _precip_particles != null:
		_precip_particles.emitting = enabled
		_precip_particles.visible = enabled


func is_dark_condition() -> bool:
	return weather_mode in ["night_clear", "storm", "rain"]


func _apply_atmosphere_preset(env_cfg: Dictionary) -> void:
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial

	match weather_mode:
		"night_clear":
			if sky_mat != null:
				sky_mat.sky_top_color = env_cfg.get("sky_top", Color(0.02, 0.03, 0.09))
				sky_mat.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.10, 0.08, 0.22))
				sky_mat.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.05, 0.05, 0.10))
			env.ambient_light_color = Color(0.28, 0.34, 0.52)
			env.ambient_light_energy = 0.55
			env.fog_light_color = env_cfg.get("fog_color", Color(0.09, 0.07, 0.18))
			env.fog_density = float(env_cfg.get("fog_density", 0.0011))
			if sun_light != null:
				sun_light.light_color = env_cfg.get("sun_color", Color(0.56, 0.70, 0.98))
				sun_light.light_energy = float(env_cfg.get("sun_energy", 0.45))
		"rain":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.18, 0.25, 0.36)
				sky_mat.sky_horizon_color = Color(0.48, 0.56, 0.64)
				sky_mat.ground_horizon_color = Color(0.24, 0.28, 0.30)
			env.fog_light_color = Color(0.46, 0.53, 0.60)
			env.fog_density = 0.0020
			if sun_light != null:
				sun_light.light_color = Color(0.84, 0.90, 0.96)
				sun_light.light_energy = 1.04
		"storm":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.08, 0.11, 0.18)
				sky_mat.sky_horizon_color = Color(0.26, 0.32, 0.40)
				sky_mat.ground_horizon_color = Color(0.14, 0.17, 0.20)
			env.fog_light_color = Color(0.25, 0.30, 0.37)
			env.fog_density = 0.0028
			if sun_light != null:
				sun_light.light_color = Color(0.76, 0.84, 0.95)
				sun_light.light_energy = 0.82
			_lightning_timer = 4.5
		"snow":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.20, 0.36, 0.60)
				sky_mat.sky_horizon_color = Color(0.78, 0.86, 0.95)
				sky_mat.ground_horizon_color = Color(0.58, 0.64, 0.72)
			env.fog_light_color = Color(0.78, 0.85, 0.94)
			env.fog_density = 0.0018
			if sun_light != null:
				sun_light.light_color = Color(0.96, 0.97, 1.0)
				sun_light.light_energy = 1.28
		"sunset":
			if sky_mat != null:
				sky_mat.sky_top_color = env_cfg.get("sky_top", Color(0.16, 0.18, 0.44))
				sky_mat.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.98, 0.50, 0.22))
				sky_mat.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.36, 0.22, 0.18))
			env.fog_light_color = env_cfg.get("fog_color", Color(0.88, 0.52, 0.32))
			env.fog_density = float(env_cfg.get("fog_density", 0.0012))
			if sun_light != null:
				sun_light.light_color = env_cfg.get("sun_color", Color(1.0, 0.76, 0.44))
				sun_light.light_energy = 1.40
				sun_light.rotation_degrees.x = -23.0
		_:
			if sky_mat != null:
				sky_mat.sky_top_color = env_cfg.get("sky_top", Color(0.12, 0.42, 0.84))
				sky_mat.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.66, 0.84, 0.97))
				sky_mat.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.32, 0.38, 0.34))
			env.fog_light_color = env_cfg.get("fog_color", Color(0.66, 0.80, 0.92))
			env.fog_density = float(env_cfg.get("fog_density", 0.0009))

	if sun_light != null:
		_base_sun_energy = sun_light.light_energy
	if sky_mat != null:
		_base_sky_horizon = sky_mat.sky_horizon_color


func _build_precipitation_emitter() -> void:
	if not (weather_mode in ["rain", "storm", "snow"]):
		return

	var q_mult := 0.8
	if GameState != null:
		var q := String(GameState.settings.get("graphics_quality", "high"))
		q_mult = 0.45 if q in ["turbo", "low"] else (1.15 if q in ["high", "ultra"] else 0.75)

	_precip_particles = CPUParticles3D.new()
	_precip_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_precip_particles.emission_box_extents = Vector3(17.0, 2.0, 17.0)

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
		_precip_particles.amount = maxi(35, int(80.0 * q_mult))
		_precip_particles.lifetime = 2.2
		_precip_particles.direction = Vector3(0.45, -1.0, -0.30).normalized()
		_precip_particles.spread = 24.0
		_precip_particles.gravity = Vector3(1.5, -3.4, -0.8)
		_precip_particles.initial_velocity_min = 3.0
		_precip_particles.initial_velocity_max = 5.4
	else:
		var streak := QuadMesh.new()
		streak.size = Vector2(0.035, 0.75)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.76, 0.88, 0.99, 0.50 if weather_mode == "rain" else 0.64)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		streak.material = rmat

		_precip_particles.mesh = streak
		var base_amt := 80.0 if weather_mode == "rain" else 110.0
		_precip_particles.amount = maxi(38, int(base_amt * q_mult))
		_precip_particles.lifetime = 0.70
		_precip_particles.direction = Vector3(0.15, -1.0, -0.15).normalized()
		_precip_particles.spread = 5.0
		_precip_particles.gravity = Vector3(2.2, -24.0, -1.8)
		_precip_particles.initial_velocity_min = 16.0
		_precip_particles.initial_velocity_max = 22.0

	_precip_particles.emitting = true
	add_child(_precip_particles)


func _process(delta: float) -> void:
	if follow_camera != null and is_instance_valid(follow_camera) and _precip_particles != null and _precip_particles.visible:
		var cam_fwd := -follow_camera.global_transform.basis.z.normalized()
		_precip_particles.global_position = follow_camera.global_position + cam_fwd * 7.5 + Vector3(0.0, 10.0, 0.0)

	if weather_mode == "storm":
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = randf_range(6.5, 13.5)
			_flash_alpha = 1.0
			_pending_thunder = randf_range(0.25, 0.65)

		if _pending_thunder > 0.0:
			_pending_thunder -= delta
			if _pending_thunder <= 0.0 and AudioManager != null:
				AudioManager.play_sfx("thunder", randf_range(0.85, 1.12), -2.5)

		if _flash_alpha > 0.0:
			_flash_alpha = maxf(0.0, _flash_alpha - delta * 4.2)
			if sun_light != null:
				sun_light.light_energy = _base_sun_energy + _flash_alpha * 3.0
			if world_env != null and world_env.environment != null:
				var sm := world_env.environment.sky.sky_material as ProceduralSkyMaterial
				if sm != null:
					sm.sky_horizon_color = _base_sky_horizon.lerp(Color(0.92, 0.96, 1.0), _flash_alpha * 0.85)


func get_wetness_amount() -> float:
	if weather_mode == "storm":
		return 0.95
	elif weather_mode == "rain":
		return 0.80
	elif weather_mode == "night_clear":
		return 0.35 # Subtle night street sheen for neon skyscraper reflections!
	return 0.0
