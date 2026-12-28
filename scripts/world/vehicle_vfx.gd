class_name VehicleVFX
extends Node3D

# v4.0 AAA Vehicle Visual Effects & Dynamic 3D Night/Tunnel Headlight System:
# - Twin 3D High-Beam SpotLight3D Headlights illuminating night streets, tunnels, traffic & barriers!
# - Asphalt White/Grey Drift Tire Smoke + Off-Road Dirt/Mud Dust Plumes (100% cube-free radial quads!)
# - Additive Cyan/Violet Nitrous Afterburner Flames, Collision Spark Bursts, and 3D Water Wake Rings!

static var _wake_ring_tex: ImageTexture

var vehicle: OffroadVehicle
var is_paved_map: bool = true

var _headlight_l: SpotLight3D
var _headlight_r: SpotLight3D
var _collision_flash_light: OmniLight3D
var _collision_flash_energy: float = 0.0
var _dust_emitter: CPUParticles3D
var _exhaust_smoke_emitter: CPUParticles3D
var _mud_splash_emitter: CPUParticles3D
var _gravel_emitter: CPUParticles3D
var _tire_smoke_emitter: CPUParticles3D
var _water_spray_emitter: CPUParticles3D
var _nitro_flame_emitter: CPUParticles3D
var _splash_burst_emitter: CPUParticles3D
var _impact_spark_emitter: CPUParticles3D
var _coin_emitter: CPUParticles3D
var _water_wake_ring: MeshInstance3D
var _wake_phase: float = 0.0
var _quality_scale: float = 0.85


static func _get_wake_ring_texture() -> ImageTexture:
	if _wake_ring_tex != null:
		return _wake_ring_tex
	var sz := 64
	var img := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var ring1 := exp(-pow((r - 0.82) * 9.5, 2.0)) * 0.72
			var ring2 := exp(-pow((r - 0.54) * 8.0, 2.0)) * 0.48
			var foam_center := clampf(1.0 - r * 1.9, 0.0, 1.0) * 0.25
			var a := clampf((ring1 + ring2 + foam_center) * smoothstep(1.0, 0.88, r), 0.0, 0.85)
			img.set_pixel(x, y, Color(0.88, 0.97, 1.0, a))
	img.generate_mipmaps()
	_wake_ring_tex = ImageTexture.create_from_image(img)
	return _wake_ring_tex


static func _make_soft_quad(size_m: float, color: Color, additive: bool = false, hdr_boost: float = 1.0) -> QuadMesh:
	var qm := QuadMesh.new()
	qm.size = Vector2(size_m, size_m)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = MountainTerrainBuilder.get_soft_radial_particle_texture()
	mat.albedo_color = Color(color.r * hdr_boost, color.g * hdr_boost, color.b * hdr_boost, color.a)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	qm.material = mat
	return qm


func setup(target: OffroadVehicle, paved_surface: bool = true) -> void:
	vehicle = target
	is_paved_map = paved_surface
	for c in get_children():
		c.queue_free()

	_update_quality_scale()
	if GameState != null and not GameState.settings_changed.is_connected(_update_quality_scale):
		GameState.settings_changed.connect(_update_quality_scale)

	# 1. Twin 3D High-Beam Vehicle Headlights (attached directly to vehicle front bumper!)
	if vehicle != null and is_instance_valid(vehicle):
		var old_hl := vehicle.get_node_or_null("DynamicHeadlights3D")
		if old_hl != null:
			old_hl.queue_free()
		var hl_root := Node3D.new()
		hl_root.name = "DynamicHeadlights3D"
		var csize: Vector3 = vehicle.spec.get("chassis_size", Vector3(2.0, 0.72, 4.4))
		# Vehicle forward is +Z, whereas Godot SpotLight3D shines along -Z => rotate Y by 180°!
		_headlight_l = _create_headlight_spot(Vector3(csize.x * 0.36, 0.48, csize.z * 0.52))
		_headlight_r = _create_headlight_spot(Vector3(-csize.x * 0.36, 0.48, csize.z * 0.52))
		hl_root.add_child(_headlight_l)
		hl_root.add_child(_headlight_r)
		vehicle.add_child(hl_root)

	# 1b. Temporary Dynamic Collision Flash OmniLight3D (illuminates nearby rock/road on major hits!)
	_collision_flash_light = OmniLight3D.new()
	_collision_flash_light.light_color = Color(1.0, 0.72, 0.34)
	_collision_flash_light.light_energy = 0.0
	_collision_flash_light.omni_range = 16.0
	_collision_flash_light.omni_attenuation = 1.6
	_collision_flash_light.shadow_enabled = false
	_collision_flash_light.visible = false
	add_child(_collision_flash_light)

	# 2. Off-Road Gravel / Sand Dust Plume
	_dust_emitter = CPUParticles3D.new()
	_dust_emitter.emitting = false
	_dust_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust_emitter.emission_box_extents = Vector3(0.95, 0.12, 0.40)
	_dust_emitter.amount = maxi(8, int(18.0 * _quality_scale))
	_dust_emitter.lifetime = 0.68
	_dust_emitter.mesh = _make_soft_quad(0.72, Color(0.72, 0.62, 0.48, 0.38))
	_dust_emitter.spread = 36.0
	_dust_emitter.gravity = Vector3(0.4, 1.4, 0.0)
	_dust_emitter.initial_velocity_min = 1.6
	_dust_emitter.initial_velocity_max = 3.8
	_dust_emitter.scale_amount_min = 0.75
	_dust_emitter.scale_amount_max = 2.0
	add_child(_dust_emitter)

	# 2b. Subtle Exhaust Smoke Puffs (gradual expansion & wind drift)
	_exhaust_smoke_emitter = CPUParticles3D.new()
	_exhaust_smoke_emitter.emitting = false
	_exhaust_smoke_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_exhaust_smoke_emitter.emission_box_extents = Vector3(0.42, 0.05, 0.08)
	_exhaust_smoke_emitter.amount = maxi(6, int(12.0 * _quality_scale))
	_exhaust_smoke_emitter.lifetime = 0.85
	_exhaust_smoke_emitter.mesh = _make_soft_quad(0.40, Color(0.56, 0.58, 0.62, 0.24))
	_exhaust_smoke_emitter.spread = 22.0
	_exhaust_smoke_emitter.gravity = Vector3(0.6, 1.6, 0.0)
	_exhaust_smoke_emitter.initial_velocity_min = 1.2
	_exhaust_smoke_emitter.initial_velocity_max = 2.8
	_exhaust_smoke_emitter.scale_amount_min = 0.6
	_exhaust_smoke_emitter.scale_amount_max = 2.1
	add_child(_exhaust_smoke_emitter)

	# 2c. Mud Splashes flung by rotating wheels in mud/rain!
	_mud_splash_emitter = CPUParticles3D.new()
	_mud_splash_emitter.emitting = false
	_mud_splash_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_mud_splash_emitter.emission_box_extents = Vector3(0.90, 0.08, 0.35)
	_mud_splash_emitter.amount = maxi(8, int(18.0 * _quality_scale))
	_mud_splash_emitter.lifetime = 0.46
	_mud_splash_emitter.mesh = _make_soft_quad(0.28, Color(0.24, 0.16, 0.10, 0.86))
	_mud_splash_emitter.spread = 42.0
	_mud_splash_emitter.gravity = Vector3(0.0, -9.8, 0.0)
	_mud_splash_emitter.initial_velocity_min = 3.2
	_mud_splash_emitter.initial_velocity_max = 6.8
	_mud_splash_emitter.scale_amount_min = 0.55
	_mud_splash_emitter.scale_amount_max = 1.25
	add_child(_mud_splash_emitter)

	# 2d. Loose Gravel & Pebble Kick-Up on off-road trails
	_gravel_emitter = CPUParticles3D.new()
	_gravel_emitter.emitting = false
	_gravel_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_gravel_emitter.emission_box_extents = Vector3(0.92, 0.08, 0.35)
	_gravel_emitter.amount = maxi(6, int(14.0 * _quality_scale))
	_gravel_emitter.lifetime = 0.50
	_gravel_emitter.mesh = _make_soft_quad(0.16, Color(0.56, 0.52, 0.46, 0.90))
	_gravel_emitter.spread = 38.0
	_gravel_emitter.gravity = Vector3(0.0, -9.8, 0.0)
	_gravel_emitter.initial_velocity_min = 3.6
	_gravel_emitter.initial_velocity_max = 7.2
	_gravel_emitter.scale_amount_min = 0.6
	_gravel_emitter.scale_amount_max = 1.2
	add_child(_gravel_emitter)

	# 3. Dense White/Silver Asphalt Drift & Hard-Braking Tire Smoke!
	_tire_smoke_emitter = CPUParticles3D.new()
	_tire_smoke_emitter.emitting = false
	_tire_smoke_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_tire_smoke_emitter.emission_box_extents = Vector3(0.92, 0.08, 0.30)
	_tire_smoke_emitter.amount = maxi(10, int(24.0 * _quality_scale))
	_tire_smoke_emitter.lifetime = 0.72
	_tire_smoke_emitter.mesh = _make_soft_quad(0.84, Color(0.90, 0.93, 0.97, 0.44))
	_tire_smoke_emitter.spread = 36.0
	_tire_smoke_emitter.gravity = Vector3(0.3, 1.7, 0.0)
	_tire_smoke_emitter.initial_velocity_min = 1.6
	_tire_smoke_emitter.initial_velocity_max = 3.8
	_tire_smoke_emitter.scale_amount_min = 0.85
	_tire_smoke_emitter.scale_amount_max = 2.2
	add_child(_tire_smoke_emitter)

	# 4. River Mist & Whitewater Droplet Spray
	_water_spray_emitter = CPUParticles3D.new()
	_water_spray_emitter.emitting = false
	_water_spray_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_water_spray_emitter.emission_box_extents = Vector3(0.95, 0.12, 1.15)
	_water_spray_emitter.amount = maxi(10, int(22.0 * _quality_scale))
	_water_spray_emitter.lifetime = 0.48
	_water_spray_emitter.mesh = _make_soft_quad(0.48, Color(0.88, 0.97, 1.0, 0.58))
	_water_spray_emitter.spread = 48.0
	_water_spray_emitter.gravity = Vector3(0.0, -7.8, 0.0)
	_water_spray_emitter.initial_velocity_min = 2.8
	_water_spray_emitter.initial_velocity_max = 6.4
	_water_spray_emitter.scale_amount_min = 0.6
	_water_spray_emitter.scale_amount_max = 1.5
	add_child(_water_spray_emitter)

	# 5. 3D Circular Expanding Water Surface Wake Ring
	_water_wake_ring = MeshInstance3D.new()
	var wake_q := QuadMesh.new()
	wake_q.size = Vector2(4.8, 6.0)
	wake_q.orientation = PlaneMesh.FACE_Y
	var wake_mat := StandardMaterial3D.new()
	wake_mat.albedo_texture = _get_wake_ring_texture()
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake_q.material = wake_mat
	_water_wake_ring.mesh = wake_q
	_water_wake_ring.visible = false
	_water_wake_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water_wake_ring)

	# 6. Additive Electric-Cyan / Blue HDR Nitrous Exhaust Flame Stream (blooms cleanly under ACES!)
	_nitro_flame_emitter = CPUParticles3D.new()
	_nitro_flame_emitter.emitting = false
	_nitro_flame_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_nitro_flame_emitter.emission_box_extents = Vector3(0.46, 0.06, 0.08)
	_nitro_flame_emitter.amount = maxi(12, int(24.0 * _quality_scale))
	_nitro_flame_emitter.lifetime = 0.24
	_nitro_flame_emitter.mesh = _make_soft_quad(0.46, Color(0.16, 0.85, 1.0, 0.92), true, 2.4)
	_nitro_flame_emitter.spread = 13.0
	_nitro_flame_emitter.gravity = Vector3.ZERO
	_nitro_flame_emitter.initial_velocity_min = 10.0
	_nitro_flame_emitter.initial_velocity_max = 17.5
	_nitro_flame_emitter.scale_amount_min = 0.55
	_nitro_flame_emitter.scale_amount_max = 1.4
	add_child(_nitro_flame_emitter)

	# 7. Bow-Wave River Entry Splash Burst
	_splash_burst_emitter = CPUParticles3D.new()
	_splash_burst_emitter.emitting = false
	_splash_burst_emitter.one_shot = true
	_splash_burst_emitter.explosiveness = 0.88
	_splash_burst_emitter.amount = maxi(12, int(24.0 * _quality_scale))
	_splash_burst_emitter.lifetime = 0.56
	_splash_burst_emitter.mesh = _make_soft_quad(0.64, Color(0.90, 0.98, 1.0, 0.68))
	_splash_burst_emitter.direction = Vector3(0.0, 1.0, 0.30)
	_splash_burst_emitter.spread = 72.0
	_splash_burst_emitter.gravity = Vector3(0.0, -9.2, 0.0)
	_splash_burst_emitter.initial_velocity_min = 4.0
	_splash_burst_emitter.initial_velocity_max = 8.6
	add_child(_splash_burst_emitter)

	# 8. Bright HDR Metallic Collision / Landing Spark Burst!
	_impact_spark_emitter = CPUParticles3D.new()
	_impact_spark_emitter.emitting = false
	_impact_spark_emitter.one_shot = true
	_impact_spark_emitter.explosiveness = 0.94
	_impact_spark_emitter.amount = 18
	_impact_spark_emitter.lifetime = 0.36
	_impact_spark_emitter.mesh = _make_soft_quad(0.24, Color(1.0, 0.72, 0.22, 0.98), true, 3.6)
	_impact_spark_emitter.direction = Vector3(0.0, 0.8, -0.5).normalized()
	_impact_spark_emitter.spread = 95.0
	_impact_spark_emitter.gravity = Vector3(0.0, -9.8, 0.0)
	_impact_spark_emitter.initial_velocity_min = 5.0
	_impact_spark_emitter.initial_velocity_max = 12.0
	add_child(_impact_spark_emitter)

	# 9. Additive Gold Coin Sparkle Burst
	_coin_emitter = CPUParticles3D.new()
	_coin_emitter.emitting = false
	_coin_emitter.one_shot = true
	_coin_emitter.explosiveness = 0.95
	_coin_emitter.amount = 10
	_coin_emitter.lifetime = 0.38
	_coin_emitter.mesh = _make_soft_quad(0.32, Color(1.0, 0.86, 0.20, 0.92), true, 2.2)
	_coin_emitter.direction = Vector3(0.0, 1.0, 0.0)
	_coin_emitter.spread = 110.0
	_coin_emitter.gravity = Vector3(0.0, -5.0, 0.0)
	_coin_emitter.initial_velocity_min = 2.4
	_coin_emitter.initial_velocity_max = 4.8
	add_child(_coin_emitter)

	if vehicle != null:
		if not vehicle.water_splash_impact.is_connected(_on_water_splash):
			vehicle.water_splash_impact.connect(_on_water_splash)
		if not vehicle.landing_impact.is_connected(_on_landing_or_collision_impact):
			vehicle.landing_impact.connect(_on_landing_or_collision_impact)


func _create_headlight_spot(local_pos: Vector3) -> SpotLight3D:
	var sp := SpotLight3D.new()
	sp.position = local_pos
	sp.rotation_degrees = Vector3(-6.0, 180.0, 0.0) # Shines forward (+Z of vehicle)!
	sp.light_color = Color(0.92, 0.96, 1.0)
	sp.light_energy = 0.0
	sp.spot_range = 46.0
	sp.spot_angle = 32.0
	sp.spot_attenuation = 1.15
	sp.shadow_enabled = false
	sp.visible = false
	return sp


func set_headlights_active(enabled: bool, high_beam_energy: float = 2.85) -> void:
	for hl in [_headlight_l, _headlight_r]:
		if hl != null and is_instance_valid(hl):
			hl.visible = enabled
			hl.light_energy = high_beam_energy if enabled else 0.0


func _update_quality_scale() -> void:
	if GameState == null:
		_quality_scale = 0.85
		return
	match String(GameState.settings.get("graphics_quality", "high")):
		"turbo", "low":
			_quality_scale = 0.45
		"high", "ultra":
			_quality_scale = 1.15
		_:
			_quality_scale = 0.80


func trigger_coin_burst(world_pos: Vector3) -> void:
	if _coin_emitter != null:
		_coin_emitter.global_position = world_pos
		_coin_emitter.restart()


func _on_water_splash(_intensity: float, world_pos: Vector3) -> void:
	if _splash_burst_emitter != null:
		_splash_burst_emitter.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
		_splash_burst_emitter.restart()


func _on_landing_or_collision_impact(intensity: float, world_pos: Vector3) -> void:
	if _impact_spark_emitter != null and intensity > 0.22:
		_impact_spark_emitter.global_position = world_pos + Vector3(0.0, 0.32, 0.0)
		_impact_spark_emitter.restart()
	if _collision_flash_light != null and intensity > 0.32:
		_collision_flash_light.global_position = world_pos + Vector3(0.0, 0.65, 0.0)
		_collision_flash_energy = maxf(_collision_flash_energy, clampf(intensity * 5.2, 1.2, 6.5))
		_collision_flash_light.light_energy = _collision_flash_energy
		_collision_flash_light.visible = true


func _process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or vehicle.wheels.size() < 4:
		return

	var v_pos := vehicle.global_position
	var back_dir := -vehicle.global_transform.basis.z.normalized()
	var csize: Vector3 = vehicle.spec.get("chassis_size", Vector3(2.0, 0.7, 4.4))
	var rear_pos := v_pos + back_dir * (csize.z * 0.48) - Vector3(0.0, 0.25, 0.0)
	var spd := vehicle.speed_kmh
	var slip := vehicle.max_wheel_slip

	if _nitro_flame_emitter != null:
		_nitro_flame_emitter.global_position = v_pos + back_dir * (csize.z * 0.54) + Vector3(0.0, 0.22, 0.0)
		_nitro_flame_emitter.direction = back_dir
		_nitro_flame_emitter.emitting = vehicle.is_nitro_active

	# Decay temporary dynamic collision light flash
	if _collision_flash_energy > 0.01 and _collision_flash_light != null:
		_collision_flash_energy = maxf(0.0, _collision_flash_energy - delta * 22.0)
		_collision_flash_light.light_energy = _collision_flash_energy
		if _collision_flash_energy <= 0.01:
			_collision_flash_light.visible = false

	# Subtle exhaust smoke puffs when engine running & accelerating (non-nitro)
	if _exhaust_smoke_emitter != null:
		_exhaust_smoke_emitter.global_position = v_pos + back_dir * (csize.z * 0.52) + Vector3(0.0, 0.14, 0.0)
		_exhaust_smoke_emitter.direction = (back_dir * 0.85 + Vector3(0.0, 0.35, 0.0)).normalized()
		_exhaust_smoke_emitter.emitting = (not vehicle.is_nitro_active and (vehicle.throttle_input > 0.15 or spd < 12.0))

	if vehicle.is_in_water and vehicle.water_depth_m > 0.04:
		_dust_emitter.emitting = false
		_tire_smoke_emitter.emitting = false
		_mud_splash_emitter.emitting = false
		_gravel_emitter.emitting = false
		_water_spray_emitter.global_position = Vector3(v_pos.x, vehicle.water_surface_world_y + 0.08, v_pos.z)
		_water_spray_emitter.direction = (back_dir * 0.7 + Vector3(0.0, 1.0, 0.0)).normalized()
		_water_spray_emitter.emitting = (spd > 3.5 or slip > 0.18)

		_wake_phase = fmod(_wake_phase + delta * (1.8 + spd * 0.05), 1.0)
		_water_wake_ring.visible = true
		_water_wake_ring.global_position = Vector3(v_pos.x, vehicle.water_surface_world_y + 0.04, v_pos.z)
		_water_wake_ring.rotation.y = vehicle.global_rotation.y
		var pulse_s := 0.88 + 0.24 * sin(_wake_phase * TAU)
		_water_wake_ring.scale = Vector3(pulse_s, 1.0, pulse_s * (1.0 + clampf(spd / 90.0, 0.0, 0.45)))
		return

	_water_spray_emitter.emitting = false
	_water_wake_ring.visible = false

	var grounded := (vehicle.grounded_wheel_count >= 1)
	var hard_braking := grounded and spd > 22.0 and (vehicle.brake_input > 0.55 or vehicle.handbrake_input > 0.45)

	# Mud splashes when spinning wheels in mud
	if _mud_splash_emitter != null:
		if grounded and vehicle.is_in_mud and (spd > 6.0 or slip > 0.22):
			_mud_splash_emitter.global_position = rear_pos
			_mud_splash_emitter.direction = (back_dir * 0.75 + Vector3(0.0, 0.95, 0.0)).normalized()
			_mud_splash_emitter.emitting = true
		else:
			_mud_splash_emitter.emitting = false

	# Loose gravel kick-up on off-road mountain tracks
	if _gravel_emitter != null:
		if grounded and not is_paved_map and not vehicle.is_in_mud and (spd > 18.0 or slip > 0.28):
			_gravel_emitter.global_position = rear_pos
			_gravel_emitter.direction = (back_dir * 0.8 + Vector3(0.0, 0.72, 0.0)).normalized()
			_gravel_emitter.emitting = true
		else:
			_gravel_emitter.emitting = false

	# Distinguish crisp white Asphalt Drift/Braking Smoke vs Off-Road Dust Clouds!
	if is_paved_map and not vehicle.is_in_mud:
		_dust_emitter.emitting = false
		if grounded and (slip > 0.34 or hard_braking):
			_tire_smoke_emitter.global_position = rear_pos
			_tire_smoke_emitter.direction = (back_dir + Vector3(0.0, 0.45, 0.0)).normalized()
			_tire_smoke_emitter.emitting = true
		else:
			_tire_smoke_emitter.emitting = false
	else:
		_tire_smoke_emitter.emitting = false
		if grounded and (spd > 14.0 or slip > 0.26 or hard_braking):
			_dust_emitter.global_position = rear_pos
			_dust_emitter.direction = (back_dir + Vector3(0.0, 0.45, 0.0)).normalized()
			_dust_emitter.emitting = true
		else:
			_dust_emitter.emitting = false
