class_name WeatherSystem
extends Node3D

# Dynamic 60+ FPS 3D Mountain Weather Controller:
# Supports "clear", "sunset", "rain", "storm" (with live lightning flashes & thunder!), and "snow" (alpine blizzard).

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


func _apply_atmosphere_preset(env_cfg: Dictionary) -> void:
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial

	match weather_mode:
		"rain":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.18, 0.24, 0.34)
				sky_mat.sky_horizon_color = Color(0.46, 0.54, 0.62)
				sky_mat.ground_horizon_color = Color(0.24, 0.28, 0.30)
			env.fog_light_color = Color(0.46, 0.53, 0.60)
			env.fog_density = 0.0028
			if sun_light != null:
				sun_light.light_color = Color(0.82, 0.88, 0.95)
				sun_light.light_energy = 0.95
		"storm":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.08, 0.11, 0.18)
				sky_mat.sky_horizon_color = Color(0.26, 0.32, 0.40)
				sky_mat.ground_horizon_color = Color(0.14, 0.17, 0.20)
			env.fog_light_color = Color(0.25, 0.30, 0.37)
			env.fog_density = 0.0038
			if sun_light != null:
				sun_light.light_color = Color(0.74, 0.82, 0.94)
				sun_light.light_energy = 0.78
			_lightning_timer = 4.5
		"snow":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.22, 0.36, 0.58)
				sky_mat.sky_horizon_color = Color(0.78, 0.86, 0.95)
				sky_mat.ground_horizon_color = Color(0.58, 0.64, 0.72)
			env.fog_light_color = Color(0.78, 0.85, 0.94)
			env.fog_density = 0.0026
			if sun_light != null:
				sun_light.light_color = Color(0.96, 0.97, 1.0)
				sun_light.light_energy = 1.25
		"sunset":
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.16, 0.18, 0.44)
				sky_mat.sky_horizon_color = Color(0.98, 0.50, 0.22)
				sky_mat.ground_horizon_color = Color(0.36, 0.22, 0.18)
			env.fog_light_color = Color(0.88, 0.52, 0.32)
			env.fog_density = 0.0018
			if sun_light != null:
				sun_light.light_color = Color(1.0, 0.72, 0.42)
				sun_light.light_energy = 1.38
				sun_light.rotation_degrees.x = -21.0
		_:
			# Level's default clear/alpine preset
			if sky_mat != null:
				sky_mat.sky_top_color = env_cfg.get("sky_top", Color(0.14, 0.42, 0.80))
				sky_mat.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.66, 0.83, 0.96))
				sky_mat.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.32, 0.38, 0.34))
			env.fog_light_color = env_cfg.get("fog_color", Color(0.64, 0.78, 0.90))
			env.fog_density = float(env_cfg.get("fog_density", 0.0013))

	if sun_light != null:
		_base_sun_energy = sun_light.light_energy
	if sky_mat != null:
		_base_sky_horizon = sky_mat.sky_horizon_color


func _build_precipitation_emitter() -> void:
	if not (weather_mode in ["rain", "storm", "snow"]):
		return

	var q_mult := 1.0
	if GameState != null:
		var q := String(GameState.settings.get("graphics_quality", "medium"))
		q_mult = 0.55 if q == "low" else (1.3 if q == "high" else 0.9)

	_precip_particles = CPUParticles3D.new()
	_precip_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_precip_particles.emission_box_extents = Vector3(18.0, 2.0, 18.0)

	if weather_mode == "snow":
		var flake := BoxMesh.new()
		flake.size = Vector3(0.11, 0.11, 0.11)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.96, 0.98, 1.0, 0.86)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flake.material = fmat

		_precip_particles.mesh = flake
		_precip_particles.amount = maxi(45, int(95.0 * q_mult))
		_precip_particles.lifetime = 2.4
		_precip_particles.direction = Vector3(0.45, -1.0, -0.30).normalized()
		_precip_particles.spread = 24.0
		_precip_particles.gravity = Vector3(1.6, -3.4, -0.8)
		_precip_particles.initial_velocity_min = 3.2
		_precip_particles.initial_velocity_max = 5.8
	else:
		# Fast angled 3D rain streaks
		var streak := BoxMesh.new()
		streak.size = Vector3(0.032, 0.72, 0.032)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.74, 0.86, 0.98, 0.52 if weather_mode == "rain" else 0.68)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak.material = rmat

		_precip_particles.mesh = streak
		var base_amt := 90.0 if weather_mode == "rain" else 135.0
		_precip_particles.amount = maxi(50, int(base_amt * q_mult))
		_precip_particles.lifetime = 0.75
		_precip_particles.direction = Vector3(0.18, -1.0, -0.15).normalized()
		_precip_particles.spread = 6.0
		_precip_particles.gravity = Vector3(2.5, -24.0, -2.0)
		_precip_particles.initial_velocity_min = 16.0
		_precip_particles.initial_velocity_max = 22.0

	_precip_particles.emitting = true
	add_child(_precip_particles)


func _process(delta: float) -> void:
	if follow_camera != null and is_instance_valid(follow_camera) and _precip_particles != null:
		var cam_fwd := -follow_camera.global_transform.basis.z.normalized()
		_precip_particles.global_position = follow_camera.global_position + cam_fwd * 8.0 + Vector3(0.0, 10.5, 0.0)

	# Dramatic lightning flashes & rolling thunder in Monsoon Storm mode!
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
				sun_light.light_energy = _base_sun_energy + _flash_alpha * 3.2
			if world_env != null and world_env.environment != null:
				var sm := world_env.environment.sky.sky_material as ProceduralSkyMaterial
				if sm != null:
					sm.sky_horizon_color = _base_sky_horizon.lerp(Color(0.92, 0.96, 1.0), _flash_alpha * 0.85)


func get_wetness_amount() -> float:
	if weather_mode == "storm":
		return 0.95
	elif weather_mode == "rain":
		return 0.78
	return 0.0
