class_name OffroadVehicle
extends VehicleBody3D

signal gear_changed(new_gear_label: String)
signal landing_impact(intensity: float, world_pos: Vector3)
signal water_splash_impact(intensity: float, world_pos: Vector3)
signal overturned_changed(is_overturned_now: bool)
signal nitro_activated()

enum SurfaceType {
	DIRT = 0,
	ROCK = 1,
	GRASS = 2,
	MUD = 3,
	WATER = 4,
}

# Control inputs
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: float = 0.0
var nitro_input: float = 0.0
var controls_enabled: bool = true

var spec: Dictionary = {}
var vehicle_id: String = "sakib"

# Fast O(1) temporal-hint terrain & water query
var surface_query_callable: Callable
var station_hint_idx: int = 0

# Wheel nodes: 0=FL, 1=FR, 2=RL, 3=RR
var wheels: Array[VehicleWheel3D] = []
var wheel_visual_spinners: Array[Node3D] = []
var suspension_struts: Array[Node3D] = []
var suspension_upper_anchors: Array[Vector3] = []

var brake_light_mat: StandardMaterial3D
var reverse_light_mat: StandardMaterial3D
var nitro_jets_node: Node3D
var overhead_tag_label: Label3D

# Drivetrain, Nitro & Physics Telemetry
var current_gear: int = 1
var engine_rpm: float = 950.0
var shift_timer: float = 0.0
var shift_cooldown: float = 0.0
var smoothed_throttle: float = 0.0
var smoothed_steer: float = 0.0

var nitro_charge: float = 100.0
var is_nitro_active: bool = false
var _nitro_depleted_lock: bool = false
var _was_nitro_active: bool = false

var speed_mps: float = 0.0
var forward_speed_mps: float = 0.0
var speed_kmh: float = 0.0
var slope_deg: float = 0.0

var grounded_wheel_count: int = 4
var is_airborne: bool = false
var airtime_sec: float = 0.0
var is_in_mud: bool = false
var is_in_water: bool = false
var water_depth_m: float = 0.0
var water_surface_world_y: float = -9999.0
var water_current_vel: Vector3 = Vector3.ZERO
var wheel_water_depths: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wet_tires_timer: float = 0.0

var max_wheel_slip: float = 0.0
var wheel_slip_ratios: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_surfaces: Array[int] = [SurfaceType.DIRT, SurfaceType.DIRT, SurfaceType.DIRT, SurfaceType.DIRT]
var wheel_compressions: Array[float] = [0.0, 0.0, 0.0, 0.0]

var is_overturned: bool = false
var _overturn_timer: float = 0.0
var _prev_linear_velocity: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _splash_cooldown: float = 0.0
var _was_in_water: bool = false
var _landing_settle_timer: float = 0.0


func setup_from_spec(vehicle_spec: Dictionary) -> void:
	spec = vehicle_spec.duplicate(true)
	vehicle_id = String(spec.get("id", "sakib"))

	for child in get_children():
		child.queue_free()
	wheels.clear()
	wheel_visual_spinners.clear()
	suspension_struts.clear()
	suspension_upper_anchors.clear()

	mass = float(spec.get("mass_kg", 1750.0))
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = spec.get("center_of_mass", Vector3(0.0, -0.40, 0.03))
	continuous_cd = true
	can_sleep = false
	linear_damp = 0.04
	angular_damp = 0.48

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.08
	phys_mat.bounce = 0.06
	physics_material_override = phys_mat

	var csize: Vector3 = spec.get("chassis_size", Vector3(2.02, 0.72, 4.40))
	var main_col := CollisionShape3D.new()
	main_col.name = "ChassisCollider"
	main_col.shape = _create_beveled_chassis_shape(csize)
	main_col.position = Vector3(0.0, csize.y * 0.42, 0.0)
	add_child(main_col)

	var cab_col := CollisionShape3D.new()
	cab_col.name = "CabinCollider"
	var cab_box := BoxShape3D.new()
	cab_box.size = Vector3(csize.x * 0.78, csize.y * 0.56, csize.z * 0.44)
	cab_col.shape = cab_box
	cab_col.position = Vector3(0.0, csize.y * 0.96, -csize.z * 0.04)
	add_child(cab_col)

	var body_bundle := VehicleMeshFactory.build_vehicle_body(spec)
	var body_root: Node3D = body_bundle["root"]
	brake_light_mat = body_bundle["brake_mat"]
	reverse_light_mat = body_bundle["reverse_mat"]
	nitro_jets_node = body_bundle.get("nitro_jets", null)
	add_child(body_root)

	var half_track := float(spec.get("track_width", 1.98)) * 0.5
	var half_wb := float(spec.get("wheelbase", 2.86)) * 0.5
	var mount_y := float(spec.get("wheel_mount_y", -0.21))
	var w_radius := float(spec.get("wheel_radius", 0.48))
	var w_width := float(spec.get("wheel_width", 0.37))
	var rim_col: Color = spec.get("rim_color", Color(0.8, 0.82, 0.86))
	var cal_col: Color = spec.get("caliper_color", Color(0.95, 0.22, 0.14))

	var wheel_positions := [
		Vector3(half_track, mount_y, half_wb),
		Vector3(-half_track, mount_y, half_wb),
		Vector3(half_track, mount_y, -half_wb),
		Vector3(-half_track, mount_y, -half_wb),
	]
	var wheel_names := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]

	for i in range(4):
		var w := VehicleWheel3D.new()
		w.name = wheel_names[i]
		w.position = wheel_positions[i]
		w.use_as_steering = (i < 2)
		w.use_as_traction = true
		w.wheel_radius = w_radius
		w.wheel_rest_length = float(spec.get("wheel_rest_length", 0.28))
		w.suspension_travel = float(spec.get("suspension_travel", 0.45))
		w.suspension_stiffness = float(spec.get("suspension_stiffness", 43.0))
		w.damping_compression = float(spec.get("damping_compression", 5.0))
		w.damping_relaxation = float(spec.get("damping_relaxation", 6.2))
		w.suspension_max_force = float(spec.get("suspension_max_force", 54000.0))
		w.wheel_friction_slip = float(spec.get("tire_grip", 3.5))
		w.wheel_roll_influence = clampf(0.28 - float(spec.get("anti_roll_stiffness", 16500.0)) / 85000.0, 0.06, 0.24)
		# Engage hill-hold brake immediately on spawn frame 0 so car never rolls backward before player touches screen!
		w.brake = float(spec.get("max_brake_force", 400.0)) * 0.85
		w.engine_force = 0.0

		var wheel_mesh_root := VehicleMeshFactory.build_wheel_mesh(w_radius, w_width, rim_col, i % 2 == 0, cal_col)
		w.add_child(wheel_mesh_root)
		add_child(w)
		wheels.append(w)
		wheel_visual_spinners.append(wheel_mesh_root)

		var upper_anchor := Vector3(wheel_positions[i].x * 0.76, mount_y + 0.34, wheel_positions[i].z)
		var strut := VehicleMeshFactory.build_suspension_strut(spec.get("accent_color", Color(0.95, 0.74, 0.16)))
		strut.position = upper_anchor
		add_child(strut)
		suspension_struts.append(strut)
		suspension_upper_anchors.append(upper_anchor)

	overhead_tag_label = Label3D.new()
	overhead_tag_label.visible = false
	overhead_tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	overhead_tag_label.font_size = 56
	overhead_tag_label.pixel_size = 0.0085
	overhead_tag_label.outline_size = 14
	overhead_tag_label.outline_modulate = Color(0.02, 0.03, 0.05, 0.95)
	overhead_tag_label.position = Vector3(0.0, 2.15, 0.0)
	add_child(overhead_tag_label)

	engine_rpm = float(spec.get("idle_rpm", 950.0))
	current_gear = 1
	nitro_charge = 100.0
	is_nitro_active = false
	_nitro_depleted_lock = false


func add_nitro(amount: float) -> void:
	nitro_charge = clampf(nitro_charge + amount, 0.0, 100.0)
	if nitro_charge >= 14.0:
		_nitro_depleted_lock = false


func set_player_tag(tag_text: String, tag_color: Color = Color(1.0, 0.85, 0.25)) -> void:
	if overhead_tag_label != null:
		overhead_tag_label.text = tag_text
		overhead_tag_label.modulate = tag_color
		overhead_tag_label.visible = not tag_text.is_empty()


func _create_beveled_chassis_shape(csize: Vector3) -> ConvexPolygonShape3D:
	var hx := csize.x * 0.5
	var hy := csize.y * 0.5
	var hz := csize.z * 0.5
	var pts := PackedVector3Array([
		Vector3(-hx * 0.82, -hy, -hz * 0.82),
		Vector3(hx * 0.82, -hy, -hz * 0.82),
		Vector3(-hx * 0.82, -hy, hz * 0.80),
		Vector3(hx * 0.82, -hy, hz * 0.80),
		Vector3(-hx, -hy * 0.15, -hz),
		Vector3(hx, -hy * 0.15, -hz),
		Vector3(-hx, -hy * 0.15, hz),
		Vector3(hx, -hy * 0.15, hz),
		Vector3(-hx * 0.94, hy, -hz * 0.96),
		Vector3(hx * 0.94, hy, -hz * 0.96),
		Vector3(-hx * 0.94, hy, hz * 0.95),
		Vector3(hx * 0.94, hy, hz * 0.95),
	])
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	return shape


func _physics_process(delta: float) -> void:
	if wheels.size() < 4:
		return

	var eff_throttle := clampf(throttle_input, 0.0, 1.0) if controls_enabled else 0.0
	var eff_brake := clampf(brake_input, 0.0, 1.0) if controls_enabled else 0.65
	var eff_steer := clampf(steer_input, -1.0, 1.0) if controls_enabled else 0.0
	var eff_handbrake := clampf(handbrake_input, 0.0, 1.0) if controls_enabled else 0.0
	var eff_nitro := clampf(nitro_input, 0.0, 1.0) if controls_enabled else 0.0

	# Update 3D Nitro Boost state & auto-throttle assist (pressing NITRO automatically commands full forward gas!)
	_update_nitro_state(delta, eff_nitro, eff_brake)
	if is_nitro_active:
		eff_throttle = 1.0
		eff_brake = 0.0

	var fwd_dir := global_transform.basis.z.normalized()
	speed_mps = linear_velocity.length()
	forward_speed_mps = linear_velocity.dot(fwd_dir)
	speed_kmh = speed_mps * 3.6
	slope_deg = rad_to_deg(asin(clampf(fwd_dir.y, -1.0, 1.0)))

	# 1. Progressive speed-sensitive steering with snappy self-centering
	var sensitivity := 0.95
	if GameState != null:
		sensitivity = float(GameState.settings.get("steering_sensitivity", 0.95))
	var low_steer := deg_to_rad(float(spec.get("max_steer_deg", 35.0)))
	var high_steer := deg_to_rad(float(spec.get("high_speed_steer_deg", 13.8)))
	var speed_factor := clampf(speed_kmh / 88.0, 0.0, 1.0)
	var max_steer_rad := lerpf(low_steer, high_steer, speed_factor)
	var target_steer := -eff_steer * max_steer_rad * clampf(sensitivity, 0.6, 1.35)
	var base_rate := float(spec.get("steer_response", 7.2))
	var active_rate := base_rate if absf(eff_steer) > 0.05 else base_rate * 1.85
	smoothed_steer = lerpf(smoothed_steer, target_steer, 1.0 - exp(-active_rate * delta))
	steering = smoothed_steer

	# 2. Independent wheel surfaces, mud & 3D river water depth evaluation
	_update_wheels_surfaces_and_water(delta)

	# 3. 5-speed automatic transmission, automatic stationary hill-hold & instant first-press launch!
	_update_transmission_and_drivetrain(delta, eff_throttle, eff_brake, eff_handbrake)

	# 4. Anti-roll bar, Nitro 3D jet thrust, downforce, self-righting assist & 3D Archimedes water hydrodynamics!
	_apply_chassis_nitro_and_water_forces(delta, eff_throttle, eff_steer)

	# 5. Airborne, landing impacts, water splash entry & rollover detection
	_update_airborne_and_impacts(delta)

	# 6. Visual suspension struts, brake/reverse LEDs & Twin 3D Nitro Afterburner Flame Cones!
	_update_visual_elements(eff_brake)

	if AudioManager != null:
		AudioManager.update_vehicle_audio(engine_rpm, smoothed_throttle, max_wheel_slip, is_in_mud or is_in_water, is_nitro_active)

	_prev_linear_velocity = linear_velocity


func _update_nitro_state(delta: float, eff_nitro: float, eff_brake: float) -> void:
	var wants_nitro := (eff_nitro > 0.25 and eff_brake < 0.35 and not _nitro_depleted_lock and nitro_charge > 0.5)
	if wants_nitro:
		is_nitro_active = true
		var dur := maxf(2.5, float(spec.get("nitro_duration_sec", 4.5)))
		nitro_charge = maxf(0.0, nitro_charge - (100.0 / dur) * delta)
		if nitro_charge <= 0.4:
			nitro_charge = 0.0
			is_nitro_active = false
			_nitro_depleted_lock = true
	else:
		is_nitro_active = false
		# Multi-source Nitro regeneration: passive trickle + airtime jumps + wheelspin/drift!
		var regen_rate := 6.8
		if is_airborne:
			regen_rate += 18.0
		if max_wheel_slip > 0.32 or handbrake_input > 0.4:
			regen_rate += 13.5
		nitro_charge = minf(100.0, nitro_charge + regen_rate * delta)
		if _nitro_depleted_lock and nitro_charge >= 14.0:
			_nitro_depleted_lock = false

	if is_nitro_active and not _was_nitro_active:
		nitro_activated.emit()
		if AudioManager != null:
			AudioManager.play_sfx("nitro", randf_range(0.96, 1.05), -2.5)
	_was_nitro_active = is_nitro_active


func _update_wheels_surfaces_and_water(delta: float) -> void:
	var base_grip := float(spec.get("tire_grip", 3.45))
	var mud_factor := float(spec.get("mud_grip_factor", 0.82))
	var water_factor := float(spec.get("water_ford_factor", 0.86))
	var mount_y := float(spec.get("wheel_mount_y", -0.21))
	var rest_len := float(spec.get("wheel_rest_length", 0.28))
	var max_travel := float(spec.get("suspension_travel", 0.45))
	var w_radius := float(spec.get("wheel_radius", 0.48))
	var uncompressed_y := mount_y - rest_len

	grounded_wheel_count = 0
	is_in_mud = false
	is_in_water = false
	water_depth_m = 0.0
	water_surface_world_y = -9999.0
	water_current_vel = Vector3.ZERO
	max_wheel_slip = 0.0

	if surface_query_callable.is_valid():
		var c_info: Dictionary = surface_query_callable.call(global_position, station_hint_idx)
		station_hint_idx = int(c_info.get("station_idx", station_hint_idx))
		var wy := float(c_info.get("water_y", -9999.0))
		var belly_y := global_position.y - w_radius * 0.78
		if wy > belly_y:
			is_in_water = true
			water_surface_world_y = maxf(water_surface_world_y, wy)
			water_depth_m = maxf(water_depth_m, wy - belly_y)
			water_current_vel = c_info.get("water_flow", Vector3.ZERO)

	for i in range(4):
		var w := wheels[i]
		wheel_compressions[i] = clampf(w.position.y - uncompressed_y, 0.0, max_travel)
		var tire_bottom := w.global_position - global_transform.basis.y * w_radius

		var surf := SurfaceType.DIRT
		var zone_grip_mult := 1.0
		var w_depth := 0.0
		if surface_query_callable.is_valid():
			var info: Dictionary = surface_query_callable.call(tire_bottom, station_hint_idx)
			surf = int(info.get("surface", SurfaceType.DIRT))
			zone_grip_mult = float(info.get("grip_mult", 1.0))
			var wy := float(info.get("water_y", -9999.0))
			if wy > tire_bottom.y + 0.03:
				w_depth = wy - tire_bottom.y
				surf = SurfaceType.WATER
				is_in_water = true
				water_surface_world_y = maxf(water_surface_world_y, wy)
				water_depth_m = maxf(water_depth_m, w_depth)
				water_current_vel = info.get("water_flow", water_current_vel)

		wheel_water_depths[i] = w_depth

		if is_in_water:
			_wet_tires_timer = 1.4
		elif _wet_tires_timer > 0.0:
			_wet_tires_timer = maxf(0.0, _wet_tires_timer - delta * 0.35)

		if w.is_in_contact():
			grounded_wheel_count += 1
			var cbody := w.get_contact_body()
			if cbody != null and cbody.has_meta("surface_type") and surf != SurfaceType.WATER:
				surf = int(cbody.get_meta("surface_type"))

			wheel_surfaces[i] = surf

			var eff_grip := base_grip
			match surf:
				SurfaceType.DIRT:
					eff_grip = base_grip * zone_grip_mult
				SurfaceType.ROCK:
					eff_grip = base_grip * 1.06 * zone_grip_mult
				SurfaceType.GRASS:
					eff_grip = base_grip * 0.88 * zone_grip_mult
				SurfaceType.MUD:
					is_in_mud = true
					eff_grip = base_grip * mud_factor * zone_grip_mult
				SurfaceType.WATER:
					var hydroplane := clampf((speed_kmh - 48.0) / 95.0, 0.0, 0.20) * clampf(w_depth * 1.4, 0.2, 1.0)
					eff_grip = base_grip * (water_factor - hydroplane) * zone_grip_mult

			if not is_in_water and _wet_tires_timer > 0.0:
				eff_grip *= lerpf(1.0, 0.93, _wet_tires_timer / 1.4)

			if i >= 2 and handbrake_input > 0.5 and speed_kmh > 12.0:
				eff_grip *= 0.76

			w.wheel_friction_slip = maxf(0.95, eff_grip)

			var rim_speed := (w.get_rpm() / 60.0) * TAU * w_radius
			var long_diff := absf(rim_speed - forward_speed_mps)
			var long_slip := clampf((long_diff - 1.0) / maxf(4.0, absf(forward_speed_mps) + 3.0), 0.0, 1.0)
			var skid_slip := clampf(1.0 - w.get_skidinfo(), 0.0, 1.0)
			var total_slip := maxf(long_slip, skid_slip)
			if surf == SurfaceType.MUD and smoothed_throttle > 0.35:
				total_slip = maxf(total_slip, smoothed_throttle * 0.55)
			elif surf == SurfaceType.WATER and smoothed_throttle > 0.45 and w_depth > 0.18:
				total_slip = maxf(total_slip, smoothed_throttle * 0.42)

			wheel_slip_ratios[i] = lerpf(wheel_slip_ratios[i], total_slip, minf(1.0, delta * 15.0))
			max_wheel_slip = maxf(max_wheel_slip, wheel_slip_ratios[i])

			if wheel_slip_ratios[i] > 0.25 and smoothed_throttle > 0.2 and i < wheel_visual_spinners.size():
				var extra_spin := wheel_slip_ratios[i] * smoothed_throttle * 13.0 * delta * (-1.0 if current_gear < 0 else 1.0)
				wheel_visual_spinners[i].rotate_x(extra_spin)
		else:
			if w_depth > 0.05:
				wheel_surfaces[i] = SurfaceType.WATER
			wheel_slip_ratios[i] = lerpf(wheel_slip_ratios[i], 0.0, minf(1.0, delta * 10.0))


func _update_transmission_and_drivetrain(delta: float, eff_throttle: float, eff_brake: float, eff_handbrake: float) -> void:
	var idle_rpm := float(spec.get("idle_rpm", 950.0))
	var peak_rpm := float(spec.get("peak_torque_rpm", 3500.0))
	var redline_rpm := float(spec.get("redline_rpm", 7200.0)) * (1.12 if is_nitro_active else 1.0)
	var peak_torque := float(spec.get("peak_torque_nm", 950.0))
	var gear_ratios: Array = spec.get("gear_ratios", [3.8, 2.38, 1.62, 1.18, 0.86])
	var rev_ratio := float(spec.get("reverse_ratio", 3.55))
	var final_drive := float(spec.get("final_drive", 3.90))
	var w_radius := float(spec.get("wheel_radius", 0.48))

	if shift_timer > 0.0:
		shift_timer = maxf(0.0, shift_timer - delta)
	if shift_cooldown > 0.0:
		shift_cooldown = maxf(0.0, shift_cooldown - delta)

	var prev_gear := current_gear
	var wants_reverse := (eff_brake > 0.22 and eff_throttle < 0.12)
	var wants_forward := (eff_throttle > 0.10)

	var service_brake_amount := 0.0
	var drive_command := 0.0
	var auto_hill_hold := false

	if current_gear >= 0:
		if wants_reverse:
			if forward_speed_mps > 1.85:
				service_brake_amount = eff_brake
				drive_command = 0.0
			else:
				current_gear = -1
				shift_timer = 0.03
				drive_command = eff_brake
		elif wants_forward:
			if current_gear <= 0:
				current_gear = 1
			# Instant forward thrust even if a head-on crash knocked the car backward!
			drive_command = eff_throttle
			service_brake_amount = 0.0
		else:
			# Neither gas nor brake pressed: engage smooth automatic Hill-Hold Assist when stopped/creeping (< 0.9 m/s)
			# so the car NEVER rolls backward at start or on steep mountain slopes!
			drive_command = 0.0
			service_brake_amount = eff_brake
			if absf(forward_speed_mps) < 0.90 and eff_handbrake < 0.1 and not (is_in_water and water_depth_m > 0.25):
				auto_hill_hold = true
				current_gear = 1
	else:
		if wants_forward:
			current_gear = 1
			shift_timer = 0.03
			drive_command = eff_throttle
			service_brake_amount = 0.0
		elif wants_reverse:
			drive_command = eff_brake
			service_brake_amount = 0.0
		else:
			drive_command = 0.0
			if absf(forward_speed_mps) < 0.65:
				current_gear = 1
				auto_hill_hold = true

	if service_brake_amount > 0.05:
		smoothed_throttle = 0.0
	else:
		# Snappy throttle response (rate 18.0) so first tap launches instantaneously!
		smoothed_throttle = lerpf(smoothed_throttle, drive_command, 1.0 - exp(-18.0 * delta))
		if smoothed_throttle < 0.005 and drive_command <= 0.001:
			smoothed_throttle = 0.0

	var active_ratio := 0.0
	if current_gear == -1:
		active_ratio = rev_ratio
	elif current_gear >= 1:
		active_ratio = float(gear_ratios[clampi(current_gear - 1, 0, gear_ratios.size() - 1)])

	var avg_wheel_rpm := 0.0
	for w in wheels:
		avg_wheel_rpm += absf(w.get_rpm())
	avg_wheel_rpm *= 0.25

	var coupled_rpm := avg_wheel_rpm * active_ratio * final_drive
	var clutch_rpm_floor := idle_rpm + smoothed_throttle * (peak_rpm - idle_rpm) * (0.78 if is_nitro_active else 0.62)
	var slip_flare := max_wheel_slip * smoothed_throttle * 900.0
	var target_rpm := clampf(maxf(idle_rpm, maxf(coupled_rpm, clutch_rpm_floor) + slip_flare), idle_rpm, redline_rpm * 1.04)
	engine_rpm = lerpf(engine_rpm, target_rpm, 1.0 - exp(-15.0 * delta))

	if current_gear >= 1 and shift_cooldown <= 0.0 and grounded_wheel_count >= 2:
		var climb_sin := clampf(global_transform.basis.z.y, -0.5, 0.85)
		var climb_bias := maxf(0.0, climb_sin) * 500.0 + (320.0 if is_in_water else 0.0)
		var upshift_rpm := redline_rpm * 0.84 + climb_bias
		var downshift_rpm := idle_rpm + (redline_rpm - idle_rpm) * 0.29 + climb_bias * 1.1

		if coupled_rpm > upshift_rpm and current_gear < gear_ratios.size() and max_wheel_slip < 0.48:
			current_gear += 1
			shift_timer = float(spec.get("shift_duration", 0.09)) * (0.45 if is_nitro_active else 1.0)
			shift_cooldown = 0.44
		elif (coupled_rpm < downshift_rpm or (climb_sin > 0.24 and smoothed_throttle > 0.72 and coupled_rpm < peak_rpm * 0.80)) and current_gear > 1:
			current_gear -= 1
			shift_timer = float(spec.get("shift_duration", 0.09)) * 0.65
			shift_cooldown = 0.36

	if current_gear != prev_gear:
		gear_changed.emit(get_gear_label())
		if AudioManager != null and prev_gear != 0 and current_gear != 0:
			AudioManager.play_sfx("shift", randf_range(0.94, 1.06), -8.0)

	var norm_torque := _sample_torque_curve(engine_rpm, idle_rpm, peak_rpm, redline_rpm)
	var nitro_t_mult := float(spec.get("nitro_torque_mult", 1.64)) if is_nitro_active else 1.0
	var current_engine_torque := peak_torque * norm_torque * nitro_t_mult

	var launch_mult := 1.0
	if coupled_rpm < peak_rpm * 0.50:
		launch_mult = lerpf(1.66, 1.0, clampf(coupled_rpm / (peak_rpm * 0.50), 0.0, 1.0))

	var shift_mult := 0.35 if shift_timer > 0.0 else 1.0
	if engine_rpm > redline_rpm * 1.02 and not is_nitro_active:
		shift_mult *= 0.20
	if current_gear == -1 and forward_speed_mps < -10.5:
		shift_mult *= clampf(1.0 - (-forward_speed_mps - 10.5) * 0.5, 0.0, 1.0)

	var total_wheel_torque := current_engine_torque * smoothed_throttle * launch_mult * shift_mult * active_ratio * final_drive * 0.90
	var total_tractive_force := total_wheel_torque / maxf(0.20, w_radius)

	var engine_brake_force := 0.0
	if smoothed_throttle == 0.0 and service_brake_amount < 0.05 and not auto_hill_hold and active_ratio > 0.0 and speed_mps > 1.8:
		var eb_torque := float(spec.get("engine_braking_torque", 160.0)) * (engine_rpm / redline_rpm)
		engine_brake_force = (eb_torque * active_ratio * final_drive) / (4.0 * w_radius) * 0.024

	var front_split := float(spec.get("front_torque_split", 0.47))
	var rear_split := 1.0 - front_split
	var sign_dir := -1.0 if current_gear == -1 else (1.0 if current_gear >= 1 else 0.0)
	var max_brk := float(spec.get("max_brake_force", 410.0))
	var h_brk := float(spec.get("handbrake_force", 740.0))

	for i in range(4):
		var is_front := (i < 2)
		var axle_share := (front_split * 0.5) if is_front else (rear_split * 0.5)
		var wheel_brk := service_brake_amount * max_brk * (1.14 if is_front else 0.86) + engine_brake_force
		if auto_hill_hold:
			wheel_brk = maxf(wheel_brk, max_brk * 0.88)
		if not is_front and eff_handbrake > 0.05:
			wheel_brk = maxf(wheel_brk, eff_handbrake * h_brk)

		if service_brake_amount > 0.02 or auto_hill_hold or (not is_front and eff_handbrake > 0.05) or smoothed_throttle == 0.0:
			wheels[i].engine_force = 0.0
			wheels[i].brake = wheel_brk
		else:
			wheels[i].brake = 0.0
			wheels[i].engine_force = total_tractive_force * axle_share * sign_dir


func _sample_torque_curve(rpm: float, idle_rpm: float, peak_rpm: float, redline_rpm: float) -> float:
	if rpm <= peak_rpm:
		var t := clampf((rpm - idle_rpm) / maxf(100.0, peak_rpm - idle_rpm), 0.0, 1.0)
		return 0.74 + 0.26 * sin(t * PI * 0.5)
	else:
		var t := clampf((rpm - peak_rpm) / maxf(100.0, redline_rpm - peak_rpm), 0.0, 1.0)
		return 1.00 - 0.18 * (t * t)


func _apply_chassis_nitro_and_water_forces(_delta: float, eff_throttle: float, eff_steer: float) -> void:
	var fwd_dir := global_transform.basis.z.normalized()
	var up_dir := global_transform.basis.y.normalized()

	# 0. Uphill & Post-Crash Clutch Catch Assist: if player presses GAS after a head-on bump or uphill rollback,
	#    arrest backward rebound cleanly so the car bites and surges forward immediately!
	if current_gear >= 1 and eff_throttle > 0.15 and forward_speed_mps < -0.04 and forward_speed_mps >= -14.0 and grounded_wheel_count >= 1:
		var catch_accel := minf(18.5, -forward_speed_mps * 7.5 + 4.5)
		apply_central_force(fwd_dir * (mass * catch_accel))

	# 0b. ESC Post-Crash Spin-Out Stabilization + Low-Speed AWD Escape Torque-Vectoring:
	#     Prevents violent uncontrolled 360° spins after clipping traffic, and lets GAS/REVERSE + STEER
	#     pivot effortlessly away from walls or collided cars even from 0 km/h!
	var yaw_rate := angular_velocity.dot(up_dir)
	if absf(yaw_rate) > 1.75 and handbrake_input < 0.35:
		var excess_yaw := yaw_rate - signf(yaw_rate) * 1.75
		apply_torque(-up_dir * (excess_yaw * mass * 2.8))

	if grounded_wheel_count >= 2 and speed_kmh < 22.0 and smoothed_throttle > 0.20 and absf(eff_steer) > 0.18:
		var low_blend := 1.0 - clampf(speed_kmh / 22.0, 0.0, 1.0)
		var esc_dir := -1.0 if current_gear == -1 else 1.0
		apply_torque(up_dir * (-eff_steer * esc_dir * smoothed_throttle * low_blend * mass * 3.5))
		apply_central_force(fwd_dir * (esc_dir * smoothed_throttle * low_blend * mass * 3.8))

	# 1. REAL 3D NITRO / NOS JET PROPULSION + EXTRA PLANTED AERO DOWNFORCE!
	if is_nitro_active:
		var nitro_acc := float(spec.get("nitro_accel_mps2", 9.4))
		var air_scale := 1.0 if grounded_wheel_count >= 1 else 0.42
		# Taper boost smoothly above 165 km/h so cars hit exhilarating 150-175 km/h speeds while staying controllable!
		var top_taper := clampf(1.0 - maxf(0.0, speed_kmh - 155.0) / 45.0, 0.25, 1.0)
		var thrust_dir := fwd_dir
		if grounded_wheel_count == 0:
			# In mid-air, keep Nitro thrust strictly horizontal so boosting over crests shoots forward instead of skyward!
			var h_fwd := Vector3(fwd_dir.x, 0.0, fwd_dir.z)
			if h_fwd.length_squared() > 0.01:
				thrust_dir = h_fwd.normalized()
		apply_central_force(thrust_dir * (mass * nitro_acc * air_scale * top_taper))
		if grounded_wheel_count >= 1:
			apply_central_force(-up_dir * (mass * 4.4))

	# 2. Progressive anti-roll stabilization across front & rear axles
	var arb := float(spec.get("anti_roll_stiffness", 16500.0))
	var max_travel := maxf(0.15, float(spec.get("suspension_travel", 0.44)))
	if wheels[0].is_in_contact() or wheels[1].is_in_contact():
		var diff_front := (wheel_compressions[0] - wheel_compressions[1]) / max_travel
		apply_torque(fwd_dir * (diff_front * arb))
	if wheels[2].is_in_contact() or wheels[3].is_in_contact():
		var diff_rear := (wheel_compressions[2] - wheel_compressions[3]) / max_travel
		apply_torque(fwd_dir * (diff_rear * arb))

	# 3. Gentle Active Roll-Recovery Assist when tilted > 45° while driver steers/throttles
	if up_dir.y < 0.72 and (eff_throttle > 0.15 or brake_input > 0.15 or absf(eff_steer) > 0.15):
		var right_axis := up_dir.cross(Vector3.UP)
		if right_axis.length_squared() > 0.01:
			apply_torque(right_axis.normalized() * (mass * 12.5))

	# 4. Supercar Ground-Effect Aero Downforce (glues tires firmly over high-speed crests & corners!)
	if grounded_wheel_count >= 1 and speed_mps > 5.0:
		var downforce := minf(mass * 7.2, 2.55 * speed_mps * speed_mps)
		apply_central_force(-up_dir * downforce)

	# 4b. Crisp 0.5–0.6s Airborne Gravity, Crest Launch Limiter & Air Attitude Leveling (eliminates floaty moon-jumps!)
	if grounded_wheel_count == 0 and not is_in_water:
		var air_extra_g := 16.2 + clampf((airtime_sec - 0.28) * 20.0, 0.0, 11.0)
		var vert_down_accel := air_extra_g
		if linear_velocity.y > 3.4:
			# Soft-clamp excessive upward launch speed off high-speed crests for tight, realistic 0.5-0.6s supercar hops!
			vert_down_accel += (linear_velocity.y - 3.4) * 5.8
		apply_central_force(Vector3.DOWN * (mass * vert_down_accel))

		# Gentle aerodynamic pitch/roll self-leveling in air so landings hit flat on all 4 wheels cleanly
		var air_level_axis := up_dir.cross(Vector3.UP)
		if air_level_axis.length_squared() > 0.004:
			apply_torque(air_level_axis * (mass * 5.4))
		var pitch_roll_ang := angular_velocity - up_dir * angular_velocity.dot(up_dir)
		apply_torque(-pitch_roll_ang * (mass * 2.2))

	# 4c. Anti-Bounce Landing Absorption (sticks the landing cleanly in one suspension stroke with zero pogo-bounce!)
	if _landing_settle_timer > 0.0 and grounded_wheel_count >= 1 and linear_velocity.y > 0.35:
		apply_central_force(Vector3.DOWN * (mass * linear_velocity.y * 5.5))

	# 5. Aerodynamic quadratic air drag
	if speed_mps > 0.5:
		apply_central_force(-linear_velocity.normalized() * (0.48 * speed_mps * speed_mps))

	# 6. Mud viscous resistance
	if is_in_mud and grounded_wheel_count > 0:
		var mud_wheels := 0
		for s in wheel_surfaces:
			if s == SurfaceType.MUD:
				mud_wheels += 1
		var mud_ratio := float(mud_wheels) * 0.25
		var mud_resist := 1.05 - float(spec.get("mud_grip_factor", 0.80)) * 0.55
		if speed_mps > 0.2:
			apply_central_force(-linear_velocity * (mass * 0.30 * mud_ratio * mud_resist))

	# 7. TRUE 3D ARCHIMEDES WATER HYDRODYNAMICS (4-Corner Buoyancy + River Current + Smooth Hydro-Damping!)
	if is_in_water and water_depth_m > 0.02:
		var ford_ability := float(spec.get("water_ford_factor", 0.86))
		for i in range(4):
			var wd := wheel_water_depths[i]
			if wd > 0.16:
				var sub_frac := clampf((wd - 0.16) / 0.82, 0.0, 1.0)
				var corner_buoyancy := (mass * 9.81 * 0.25) * (0.68 * sub_frac)
				var offset := wheels[i].global_position - global_position
				apply_force(Vector3.UP * corner_buoyancy, offset)

		var rel_vel := linear_velocity - water_current_vel
		var rel_spd := rel_vel.length()
		var submergence := clampf(water_depth_m / 0.72, 0.10, 1.30)
		var drag_scale := (1.22 - ford_ability * 0.55) * submergence
		if rel_spd > 0.05:
			var hydro_force := -rel_vel * (mass * (0.52 + 0.048 * rel_spd) * drag_scale)
			hydro_force += water_current_vel * (mass * 0.54 * submergence)
			hydro_force.y = -linear_velocity.y * mass * 1.75 * submergence
			apply_central_force(hydro_force)


func _update_airborne_and_impacts(delta: float) -> void:
	if _impact_cooldown > 0.0:
		_impact_cooldown -= delta
	if _splash_cooldown > 0.0:
		_splash_cooldown -= delta
	if _landing_settle_timer > 0.0:
		_landing_settle_timer = maxf(0.0, _landing_settle_timer - delta)

	if is_in_water and water_depth_m > 0.09:
		if not _was_in_water and speed_kmh > 12.0 and _splash_cooldown <= 0.0:
			_splash_cooldown = 0.45
			var sp_intensity := clampf(speed_kmh / 65.0 + water_depth_m * 0.5, 0.25, 1.0)
			water_splash_impact.emit(sp_intensity, global_position)
			if AudioManager != null:
				AudioManager.play_sfx("splash", randf_range(0.92, 1.08), lerpf(-8.5, -2.0, sp_intensity))
		_was_in_water = true
	elif water_depth_m < 0.04:
		_was_in_water = false

	var was_airborne := is_airborne
	if grounded_wheel_count == 0:
		airtime_sec += delta
		if airtime_sec > 0.12:
			is_airborne = true
	else:
		if airtime_sec > 0.14:
			_landing_settle_timer = 0.28
		if was_airborne and airtime_sec > 0.20 and _impact_cooldown <= 0.0:
			var vert_drop := absf(_prev_linear_velocity.y - linear_velocity.y)
			var intensity := clampf((vert_drop + airtime_sec * 3.5) / 11.0, 0.2, 1.0)
			_trigger_impact(intensity)
		is_airborne = false
		airtime_sec = 0.0

	if _impact_cooldown <= 0.0:
		var dv := (_prev_linear_velocity - linear_velocity).length()
		if dv > 5.0:
			_trigger_impact(clampf((dv - 4.4) / 12.0, 0.22, 1.0))

	var up_dot := global_transform.basis.y.y
	if up_dot < 0.22 and speed_mps < 2.8:
		_overturn_timer += delta
		if _overturn_timer > 1.6 and not is_overturned:
			is_overturned = true
			overturned_changed.emit(true)
	else:
		_overturn_timer = maxf(0.0, _overturn_timer - delta * 2.2)
		if up_dot > 0.52 and is_overturned:
			is_overturned = false
			overturned_changed.emit(false)


func _trigger_impact(intensity: float) -> void:
	_impact_cooldown = 0.28
	if is_in_water and water_depth_m > 0.12:
		water_splash_impact.emit(intensity, global_position)
		if AudioManager != null:
			AudioManager.play_sfx("splash", 0.95, -3.0)
	else:
		landing_impact.emit(intensity, global_position)
		if AudioManager != null:
			AudioManager.play_sfx("impact", lerpf(1.15, 0.78, intensity), lerpf(-10.0, -1.5, intensity))


func _update_visual_elements(eff_brake: float) -> void:
	for i in range(mini(4, suspension_struts.size())):
		var strut := suspension_struts[i]
		var top_local := suspension_upper_anchors[i]
		var hub_local := wheels[i].position + Vector3(-signf(wheels[i].position.x) * 0.12, 0.04, 0.0)
		var dist := maxf(0.12, (hub_local - top_local).length())
		strut.position = (top_local + hub_local) * 0.5
		strut.scale = Vector3(1.0, dist / 0.55, 1.0)

	if brake_light_mat != null:
		var braking_now := (eff_brake > 0.1 and current_gear >= 0) or (throttle_input > 0.1 and current_gear == -1 and forward_speed_mps < -1.1) or handbrake_input > 0.3
		brake_light_mat.emission_energy_multiplier = 3.2 if braking_now else 0.38
	if reverse_light_mat != null:
		var rev_now := (current_gear == -1)
		reverse_light_mat.emission_enabled = rev_now
		reverse_light_mat.emission_energy_multiplier = 2.6 if rev_now else 0.0

	if nitro_jets_node != null:
		nitro_jets_node.visible = is_nitro_active
		if is_nitro_active:
			var pulse := randf_range(0.86, 1.24)
			nitro_jets_node.scale = Vector3(randf_range(0.92, 1.10), randf_range(0.92, 1.10), pulse)


func get_gear_label() -> String:
	if current_gear == -1:
		return "R"
	elif current_gear == 0:
		return "N"
	return str(current_gear)


func recover_to_transform(safe_transform: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_linear_velocity = Vector3.ZERO
	# safe_transform ALREADY encodes exact +0.86m resting height above road/bridge deck (no double air-drop!)
	global_transform = safe_transform
	current_gear = 1
	engine_rpm = float(spec.get("idle_rpm", 950.0))
	smoothed_throttle = 0.0
	smoothed_steer = 0.0
	steering = 0.0
	is_nitro_active = false
	nitro_charge = maxf(nitro_charge, 100.0)
	_nitro_depleted_lock = false
	for w in wheels:
		w.engine_force = 0.0
		w.brake = float(spec.get("max_brake_force", 400.0)) * 0.88
	_overturn_timer = 0.0
	is_airborne = false
	airtime_sec = 0.0
	_landing_settle_timer = 0.0
	if is_overturned:
		is_overturned = false
		overturned_changed.emit(false)
	gear_changed.emit(get_gear_label())
	if AudioManager != null:
		AudioManager.play_sfx("recover", 1.0, -5.0)
