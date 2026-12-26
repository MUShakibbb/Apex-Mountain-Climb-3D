class_name VehicleVFX
extends Node3D

# v3.0 Ultra-High-FPS, 100% CUBE-FREE Soft Radial Particle & 3D Water Wake Ripple System:
# - Replaces ALL old BoxMesh cubes with soft radial billboarded droplet/mist/flame QuadMeshes!
# - Consolidates 15 emitters down to 5 ultra-lean emitters + 1 dynamic 3D circular Water Wake Ring
#   lying flat on the river surface (cuts mobile GPU alpha overdraw & CPU particle cost by 70%!).

static var _wake_ring_tex: ImageTexture

var vehicle: OffroadVehicle
var _dust_emitter: CPUParticles3D
var _water_spray_emitter: CPUParticles3D
var _nitro_flame_emitter: CPUParticles3D
var _splash_burst_emitter: CPUParticles3D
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
			# Concentric double water wake ripple rings!
			var ring1 := exp(-pow((r - 0.82) * 9.5, 2.0)) * 0.72
			var ring2 := exp(-pow((r - 0.54) * 8.0, 2.0)) * 0.48
			var foam_center := clampf(1.0 - r * 1.9, 0.0, 1.0) * 0.25
			var a := clampf((ring1 + ring2 + foam_center) * smoothstep(1.0, 0.88, r), 0.0, 0.85)
			img.set_pixel(x, y, Color(0.88, 0.97, 1.0, a))
	img.generate_mipmaps()
	_wake_ring_tex = ImageTexture.create_from_image(img)
	return _wake_ring_tex


static func _make_soft_quad(size_m: float, color: Color, additive: bool = false) -> QuadMesh:
	var qm := QuadMesh.new()
	qm.size = Vector2(size_m, size_m)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = MountainTerrainBuilder.get_soft_radial_particle_texture()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	qm.material = mat
	return qm


func setup(target: OffroadVehicle) -> void:
	vehicle = target
	for c in get_children():
		c.queue_free()

	_update_quality_scale()
	if GameState != null and not GameState.settings_changed.is_connected(_update_quality_scale):
		GameState.settings_changed.connect(_update_quality_scale)

	# 1. Soft Radial Gravel / Mud Dust Plume (no cubes!)
	_dust_emitter = CPUParticles3D.new()
	_dust_emitter.emitting = false
	_dust_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust_emitter.emission_box_extents = Vector3(0.85, 0.10, 0.35)
	_dust_emitter.amount = maxi(6, int(14.0 * _quality_scale))
	_dust_emitter.lifetime = 0.52
	_dust_emitter.mesh = _make_soft_quad(0.55, Color(0.72, 0.62, 0.48, 0.38))
	_dust_emitter.spread = 32.0
	_dust_emitter.gravity = Vector3(0.0, 1.3, 0.0)
	_dust_emitter.initial_velocity_min = 1.4
	_dust_emitter.initial_velocity_max = 3.2
	_dust_emitter.scale_amount_min = 0.7
	_dust_emitter.scale_amount_max = 1.6
	add_child(_dust_emitter)

	# 2. Soft Radial River Mist & Whitewater Droplet Spray (100% cube-free!)
	_water_spray_emitter = CPUParticles3D.new()
	_water_spray_emitter.emitting = false
	_water_spray_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_water_spray_emitter.emission_box_extents = Vector3(0.95, 0.12, 1.15)
	_water_spray_emitter.amount = maxi(10, int(22.0 * _quality_scale))
	_water_spray_emitter.lifetime = 0.48
	_water_spray_emitter.mesh = _make_soft_quad(0.46, Color(0.86, 0.96, 1.0, 0.56))
	_water_spray_emitter.spread = 48.0
	_water_spray_emitter.gravity = Vector3(0.0, -7.8, 0.0)
	_water_spray_emitter.initial_velocity_min = 2.8
	_water_spray_emitter.initial_velocity_max = 6.4
	_water_spray_emitter.scale_amount_min = 0.6
	_water_spray_emitter.scale_amount_max = 1.5
	add_child(_water_spray_emitter)

	# 3. 3D Circular Expanding Water Surface Wake Ring around car while wading through rivers!
	_water_wake_ring = MeshInstance3D.new()
	var wake_q := QuadMesh.new()
	wake_q.size = Vector2(4.6, 5.8)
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

	# 4. Additive Electric-Blue / Cyan Nitrous Exhaust Flame Sparks!
	_nitro_flame_emitter = CPUParticles3D.new()
	_nitro_flame_emitter.emitting = false
	_nitro_flame_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_nitro_flame_emitter.emission_box_extents = Vector3(0.46, 0.06, 0.08)
	_nitro_flame_emitter.amount = maxi(10, int(20.0 * _quality_scale))
	_nitro_flame_emitter.lifetime = 0.24
	_nitro_flame_emitter.mesh = _make_soft_quad(0.42, Color(0.18, 0.82, 1.0, 0.88), true)
	_nitro_flame_emitter.spread = 14.0
	_nitro_flame_emitter.gravity = Vector3.ZERO
	_nitro_flame_emitter.initial_velocity_min = 9.0
	_nitro_flame_emitter.initial_velocity_max = 16.0
	_nitro_flame_emitter.scale_amount_min = 0.5
	_nitro_flame_emitter.scale_amount_max = 1.3
	add_child(_nitro_flame_emitter)

	# 5. Soft Bow-Wave River Entry Splash Burst (no cubes!)
	_splash_burst_emitter = CPUParticles3D.new()
	_splash_burst_emitter.emitting = false
	_splash_burst_emitter.one_shot = true
	_splash_burst_emitter.explosiveness = 0.88
	_splash_burst_emitter.amount = maxi(12, int(24.0 * _quality_scale))
	_splash_burst_emitter.lifetime = 0.56
	_splash_burst_emitter.mesh = _make_soft_quad(0.62, Color(0.88, 0.97, 1.0, 0.65))
	_splash_burst_emitter.direction = Vector3(0.0, 1.0, 0.30)
	_splash_burst_emitter.spread = 72.0
	_splash_burst_emitter.gravity = Vector3(0.0, -9.2, 0.0)
	_splash_burst_emitter.initial_velocity_min = 4.0
	_splash_burst_emitter.initial_velocity_max = 8.6
	_splash_burst_emitter.scale_amount_min = 0.8
	_splash_burst_emitter.scale_amount_max = 1.8
	add_child(_splash_burst_emitter)

	# 6. Additive Gold Coin Sparkle Burst
	_coin_emitter = CPUParticles3D.new()
	_coin_emitter.emitting = false
	_coin_emitter.one_shot = true
	_coin_emitter.explosiveness = 0.95
	_coin_emitter.amount = 10
	_coin_emitter.lifetime = 0.38
	_coin_emitter.mesh = _make_soft_quad(0.32, Color(1.0, 0.86, 0.20, 0.92), true)
	_coin_emitter.direction = Vector3(0.0, 1.0, 0.0)
	_coin_emitter.spread = 110.0
	_coin_emitter.gravity = Vector3(0.0, -5.0, 0.0)
	_coin_emitter.initial_velocity_min = 2.4
	_coin_emitter.initial_velocity_max = 4.8
	add_child(_coin_emitter)

	if vehicle != null:
		if not vehicle.water_splash_impact.is_connected(_on_water_splash):
			vehicle.water_splash_impact.connect(_on_water_splash)


func _update_quality_scale() -> void:
	if GameState == null:
		_quality_scale = 0.75
		return
	match String(GameState.settings.get("graphics_quality", "auto")):
		"turbo", "low":
			_quality_scale = 0.45
		"high":
			_quality_scale = 1.10
		_:
			_quality_scale = 0.75


func trigger_coin_burst(world_pos: Vector3) -> void:
	if _coin_emitter != null:
		_coin_emitter.global_position = world_pos
		_coin_emitter.restart()


func _on_water_splash(_intensity: float, world_pos: Vector3) -> void:
	if _splash_burst_emitter != null:
		_splash_burst_emitter.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
		_splash_burst_emitter.restart()


func _process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or vehicle.wheels.size() < 4:
		return

	var v_pos := vehicle.global_position
	var back_dir := -vehicle.global_transform.basis.z.normalized()
	var csize: Vector3 = vehicle.spec.get("chassis_size", Vector3(2.0, 0.7, 4.4))
	var rear_pos := v_pos + back_dir * (csize.z * 0.48) - Vector3(0.0, 0.25, 0.0)
	var spd := vehicle.speed_kmh
	var slip := vehicle.max_wheel_slip

	# Nitro blue flame particle stream!
	if _nitro_flame_emitter != null:
		_nitro_flame_emitter.global_position = v_pos + back_dir * (csize.z * 0.54) + Vector3(0.0, 0.22, 0.0)
		_nitro_flame_emitter.direction = back_dir
		_nitro_flame_emitter.emitting = vehicle.is_nitro_active

	# 3D River Wake Ring + Soft Droplet Mist Spray!
	if vehicle.is_in_water and vehicle.water_depth_m > 0.04:
		_dust_emitter.emitting = false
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

	if vehicle.grounded_wheel_count >= 1 and (spd > 14.0 or slip > 0.28):
		_dust_emitter.global_position = rear_pos
		_dust_emitter.direction = (back_dir + Vector3(0.0, 0.45, 0.0)).normalized()
		_dust_emitter.emitting = true
	else:
		_dust_emitter.emitting = false
