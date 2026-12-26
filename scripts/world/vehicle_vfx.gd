class_name VehicleVFX
extends Node3D

# 60+ FPS Mobile-optimized 3D particle VFX:
# Per-wheel dust, mud clods, whitewater river spray, bow-wave splash burst, exhaust, and coin sparkles.

var vehicle: OffroadVehicle
var _wheel_dust_emitters: Array[CPUParticles3D] = []
var _wheel_mud_emitters: Array[CPUParticles3D] = []
var _wheel_water_emitters: Array[CPUParticles3D] = []
var _splash_burst_emitter: CPUParticles3D
var _impact_emitter: CPUParticles3D
var _coin_emitter: CPUParticles3D
var _quality_scale: float = 1.0


func setup(target: OffroadVehicle) -> void:
	vehicle = target
	for c in get_children():
		c.queue_free()
	_wheel_dust_emitters.clear()
	_wheel_mud_emitters.clear()
	_wheel_water_emitters.clear()

	_update_quality_scale()
	if GameState != null and not GameState.settings_changed.is_connected(_update_quality_scale):
		GameState.settings_changed.connect(_update_quality_scale)

	var dust_mesh := BoxMesh.new()
	dust_mesh.size = Vector3(0.24, 0.24, 0.24)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.albedo_color = Color(0.74, 0.64, 0.50, 0.48)
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mesh.material = dust_mat

	var mud_mesh := BoxMesh.new()
	mud_mesh.size = Vector3(0.12, 0.12, 0.12)
	var mud_mat := StandardMaterial3D.new()
	mud_mat.albedo_color = Color(0.20, 0.13, 0.07)
	mud_mesh.material = mud_mat

	var water_mesh := BoxMesh.new()
	water_mesh.size = Vector3(0.16, 0.16, 0.16)
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.84, 0.95, 1.0, 0.76)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water_mesh.material = water_mat

	for i in range(4):
		var dust := CPUParticles3D.new()
		dust.emitting = false
		dust.amount = maxi(4, int(9.0 * _quality_scale))
		dust.lifetime = 0.50
		dust.mesh = dust_mesh
		dust.spread = 30.0
		dust.gravity = Vector3(0.0, 1.4, 0.0)
		dust.initial_velocity_min = 1.2
		dust.initial_velocity_max = 2.8
		dust.scale_amount_min = 0.8
		dust.scale_amount_max = 1.7
		add_child(dust)
		_wheel_dust_emitters.append(dust)

		var mud := CPUParticles3D.new()
		mud.emitting = false
		mud.amount = maxi(4, int(10.0 * _quality_scale))
		mud.lifetime = 0.48
		mud.mesh = mud_mesh
		mud.spread = 26.0
		mud.gravity = Vector3(0.0, -9.8, 0.0)
		mud.initial_velocity_min = 2.8
		mud.initial_velocity_max = 5.8
		add_child(mud)
		_wheel_mud_emitters.append(mud)

		var spray := CPUParticles3D.new()
		spray.emitting = false
		spray.amount = maxi(6, int(14.0 * _quality_scale))
		spray.lifetime = 0.46
		spray.mesh = water_mesh
		spray.spread = 42.0
		spray.gravity = Vector3(0.0, -8.5, 0.0)
		spray.initial_velocity_min = 3.6
		spray.initial_velocity_max = 7.6
		spray.scale_amount_min = 0.7
		spray.scale_amount_max = 1.9
		add_child(spray)
		_wheel_water_emitters.append(spray)

	# Bow-wave river entry splash burst
	_splash_burst_emitter = CPUParticles3D.new()
	_splash_burst_emitter.emitting = false
	_splash_burst_emitter.one_shot = true
	_splash_burst_emitter.explosiveness = 0.90
	_splash_burst_emitter.amount = maxi(14, int(28.0 * _quality_scale))
	_splash_burst_emitter.lifetime = 0.62
	_splash_burst_emitter.mesh = water_mesh
	_splash_burst_emitter.direction = Vector3(0.0, 1.0, 0.35)
	_splash_burst_emitter.spread = 76.0
	_splash_burst_emitter.gravity = Vector3(0.0, -9.8, 0.0)
	_splash_burst_emitter.initial_velocity_min = 4.8
	_splash_burst_emitter.initial_velocity_max = 10.2
	_splash_burst_emitter.scale_amount_min = 1.0
	_splash_burst_emitter.scale_amount_max = 2.5
	add_child(_splash_burst_emitter)

	# Collision / Landing burst
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.13, 0.13, 0.13)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(0.95, 0.68, 0.25)
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mesh.material = spark_mat

	_impact_emitter = CPUParticles3D.new()
	_impact_emitter.emitting = false
	_impact_emitter.one_shot = true
	_impact_emitter.explosiveness = 0.92
	_impact_emitter.amount = maxi(8, int(16.0 * _quality_scale))
	_impact_emitter.lifetime = 0.48
	_impact_emitter.mesh = spark_mesh
	_impact_emitter.direction = Vector3(0.0, 1.0, 0.0)
	_impact_emitter.spread = 80.0
	_impact_emitter.gravity = Vector3(0.0, -9.8, 0.0)
	_impact_emitter.initial_velocity_min = 3.0
	_impact_emitter.initial_velocity_max = 7.0
	add_child(_impact_emitter)

	# Coin pickup burst
	var coin_p_mesh := BoxMesh.new()
	coin_p_mesh.size = Vector3(0.11, 0.11, 0.11)
	var coin_p_mat := StandardMaterial3D.new()
	coin_p_mat.albedo_color = Color(1.0, 0.86, 0.18)
	coin_p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coin_p_mesh.material = coin_p_mat

	_coin_emitter = CPUParticles3D.new()
	_coin_emitter.emitting = false
	_coin_emitter.one_shot = true
	_coin_emitter.explosiveness = 0.95
	_coin_emitter.amount = 10
	_coin_emitter.lifetime = 0.42
	_coin_emitter.mesh = coin_p_mesh
	_coin_emitter.direction = Vector3(0.0, 1.0, 0.0)
	_coin_emitter.spread = 110.0
	_coin_emitter.gravity = Vector3(0.0, -6.0, 0.0)
	_coin_emitter.initial_velocity_min = 2.5
	_coin_emitter.initial_velocity_max = 5.2
	add_child(_coin_emitter)

	if vehicle != null:
		if not vehicle.landing_impact.is_connected(_on_impact):
			vehicle.landing_impact.connect(_on_impact)
		if not vehicle.water_splash_impact.is_connected(_on_water_splash):
			vehicle.water_splash_impact.connect(_on_water_splash)


func _update_quality_scale() -> void:
	if GameState == null:
		_quality_scale = 0.85
		return
	match String(GameState.settings.get("graphics_quality", "medium")):
		"low":
			_quality_scale = 0.45
		"high":
			_quality_scale = 1.15
		_:
			_quality_scale = 0.85


func trigger_coin_burst(world_pos: Vector3) -> void:
	if _coin_emitter != null:
		_coin_emitter.global_position = world_pos
		_coin_emitter.restart()


func _on_impact(_intensity: float, world_pos: Vector3) -> void:
	if _impact_emitter != null:
		_impact_emitter.global_position = world_pos
		_impact_emitter.restart()


func _on_water_splash(_intensity: float, world_pos: Vector3) -> void:
	if _splash_burst_emitter != null:
		_splash_burst_emitter.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
		_splash_burst_emitter.restart()


func _process(_delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or vehicle.wheels.size() < 4:
		return

	var w_radius := float(vehicle.spec.get("wheel_radius", 0.48))
	var up_dir := vehicle.global_transform.basis.y.normalized()
	var back_dir := -vehicle.global_transform.basis.z.normalized()
	var left_dir := vehicle.global_transform.basis.x.normalized()

	for i in range(4):
		var w := vehicle.wheels[i]
		var contact_pos := w.global_position - up_dir * (w_radius * 0.82)
		var out_side := left_dir if (i % 2 == 0) else -left_dir

		_wheel_dust_emitters[i].global_position = contact_pos
		_wheel_mud_emitters[i].global_position = contact_pos
		_wheel_water_emitters[i].global_position = contact_pos + Vector3(0.0, 0.14, 0.0)

		_wheel_dust_emitters[i].direction = (back_dir + Vector3(0.0, 0.4, 0.0)).normalized()
		_wheel_mud_emitters[i].direction = (back_dir + Vector3(0.0, 0.85, 0.0)).normalized()
		_wheel_water_emitters[i].direction = (back_dir * 0.65 + out_side * 0.65 + Vector3(0.0, 0.95, 0.0)).normalized()

		var w_depth := vehicle.wheel_water_depths[i]
		var slip := vehicle.wheel_slip_ratios[i]
		var spd := vehicle.speed_kmh

		if w_depth > 0.05:
			_wheel_dust_emitters[i].emitting = false
			_wheel_mud_emitters[i].emitting = false
			_wheel_water_emitters[i].emitting = (spd > 3.5 or slip > 0.18)
			continue

		_wheel_water_emitters[i].emitting = false
		if not w.is_in_contact():
			_wheel_dust_emitters[i].emitting = false
			_wheel_mud_emitters[i].emitting = false
			continue

		if vehicle.wheel_surfaces[i] == OffroadVehicle.SurfaceType.MUD:
			_wheel_dust_emitters[i].emitting = false
			_wheel_mud_emitters[i].emitting = (spd > 5.0 or slip > 0.22)
		else:
			_wheel_mud_emitters[i].emitting = false
			_wheel_dust_emitters[i].emitting = (spd > 12.0 or slip > 0.28)
