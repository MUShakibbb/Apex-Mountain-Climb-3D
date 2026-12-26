class_name ChaseCamera3D
extends Camera3D

signal camera_mode_changed(mode_index: int, mode_name: String)

# v4.0 Crash-Proof 5-Mode Racing Camera System:
# 0: Third-Person Chase Camera
# 1: Close Chase Camera
# 2: Hood Camera
# 3: First-Person Cockpit Camera (with live 3D steering wheel & dashboard telemetry!)
# 4: Cinematic Camera
#
# Complete Crash Elimination:
# - Replaces Node3D.look_at_from_position(..., Vector3.UP) with explicit NaN-safe, collinearity-proof
#   orthonormal basis construction (_safe_look_basis), preventing degenerate matrix crashes during
#   camera switches, vertical jumps, steep loops, or rollovers!
# - Anchors Hood & Cockpit modes cleanly to vehicle-local orthonormal mounts so switching never
#   interpolates through the vehicle mesh or hits zero-length look vectors.

const PRESETS := [
	{"id": "chase", "name": "Third-Person Chase", "dist": 7.1, "height": 2.95, "look_ahead": 4.4, "fov": 65.0},
	{"id": "close_chase", "name": "Close Chase", "dist": 5.0, "height": 2.08, "look_ahead": 3.8, "fov": 68.0},
	{"id": "hood", "name": "Hood Camera", "dist": -0.45, "height": 1.24, "look_ahead": 12.0, "fov": 72.0},
	{"id": "cockpit", "name": "First-Person Cockpit", "dist": 0.0, "height": 1.08, "look_ahead": 14.0, "fov": 74.0},
	{"id": "cinematic", "name": "Cinematic Camera", "dist": 9.6, "height": 3.85, "look_ahead": 3.2, "fov": 61.0},
]

var target_vehicle: OffroadVehicle
var cockpit_node: CockpitInterior3D
var preset_index: int = 0
var zoom_offset: float = 0.0

var _smoothed_pos: Vector3 = Vector3.ZERO
var _smoothed_look: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _smoothed_pitch_boost: float = 0.0
var _cockpit_g_offset: Vector3 = Vector3.ZERO
var _cinematic_orbit_time: float = 0.0
var _transition_blend: float = 0.0
var _initialized: bool = false

var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	near = 0.08
	far = 850.0
	if GameState != null:
		preset_index = clampi(int(GameState.settings.get("camera_distance_preset", 0)), 0, PRESETS.size() - 1)
		zoom_offset = float(GameState.settings.get("camera_zoom_offset", 0.0))


static func get_preset_names() -> Array[String]:
	var out: Array[String] = []
	for p in PRESETS:
		out.append(String(p["name"]))
	return out


func get_current_mode_name() -> String:
	return String(PRESETS[clampi(preset_index, 0, PRESETS.size() - 1)]["name"])


func attach_to_vehicle(vehicle: OffroadVehicle) -> void:
	target_vehicle = vehicle
	_initialized = false
	if target_vehicle != null and is_instance_valid(target_vehicle):
		if not target_vehicle.landing_impact.is_connected(_on_vehicle_impact):
			target_vehicle.landing_impact.connect(_on_vehicle_impact)

		var existing_cp := target_vehicle.get_node_or_null("CockpitInterior3D") as CockpitInterior3D
		if existing_cp == null:
			cockpit_node = CockpitInterior3D.new()
			cockpit_node.name = "CockpitInterior3D"
			target_vehicle.add_child(cockpit_node)
			cockpit_node.setup(target_vehicle)
		else:
			cockpit_node = existing_cp

		_apply_mode_visibility()
		snap_immediately()


func set_preset_index(new_index: int, persist: bool = true) -> String:
	var clamped := posmod(new_index, PRESETS.size())
	preset_index = clamped
	_transition_blend = 1.0
	_cockpit_g_offset = Vector3.ZERO
	_apply_mode_visibility()
	snap_immediately()
	if persist and GameState != null:
		GameState.update_setting("camera_distance_preset", preset_index)
	var m_name := get_current_mode_name()
	camera_mode_changed.emit(preset_index, m_name)
	return m_name


func cycle_preset() -> String:
	return set_preset_index(preset_index + 1, true)


func adjust_distance(delta_zoom: float) -> void:
	zoom_offset = clampf(zoom_offset + delta_zoom, -2.0, 4.0)
	if GameState != null:
		GameState.update_setting("camera_zoom_offset", zoom_offset)


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _on_vehicle_impact(intensity: float, _pos: Vector3) -> void:
	add_trauma(0.24 + intensity * 0.62)


func _apply_mode_visibility() -> void:
	near = 0.06 if (preset_index in [2, 3]) else 0.14
	if cockpit_node != null and is_instance_valid(cockpit_node):
		cockpit_node.set_cockpit_active(preset_index == 3)
	elif target_vehicle != null and is_instance_valid(target_vehicle):
		var ext_body := target_vehicle.get_node_or_null("VehicleBodyVisual") as Node3D
		if ext_body != null:
			ext_body.visible = (preset_index != 3)


# Mathematically guaranteed non-singular, NaN-free orthonormal Camera3D Basis builder!
static func _safe_look_basis(from_pos: Vector3, target_pos: Vector3, ref_up: Vector3 = Vector3.UP) -> Basis:
	if not from_pos.is_finite() or not target_pos.is_finite():
		return Basis.IDENTITY
	var to_target := target_pos - from_pos
	var len_sq := to_target.length_squared()
	if len_sq < 0.0004 or not is_finite(len_sq):
		return Basis.IDENTITY

	# Camera3D looks along -Z in Godot 4
	var z_axis := (-to_target / sqrt(len_sq))
	var up_v := ref_up if (ref_up.is_finite() and ref_up.length_squared() > 0.01) else Vector3.UP
	up_v = up_v.normalized()

	# Guard against collinearity (e.g. vertical jumps, loops, or rollover pitch = ±90°)
	if absf(z_axis.dot(up_v)) > 0.985:
		up_v = Vector3.FORWARD if absf(z_axis.z) < 0.9 else Vector3.RIGHT

	var x_axis := up_v.cross(z_axis)
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	else:
		x_axis = x_axis.normalized()

	var y_axis := z_axis.cross(x_axis).normalized()
	if not (x_axis.is_finite() and y_axis.is_finite() and z_axis.is_finite()):
		return Basis.IDENTITY
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


func snap_immediately() -> void:
	if target_vehicle == null or not is_instance_valid(target_vehicle):
		return
	var v_xf := target_vehicle.global_transform
	var v_basis := v_xf.basis.orthonormalized()
	var v_pos := v_xf.origin
	var fwd := v_basis.z
	if not fwd.is_finite() or fwd.length_squared() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	_smoothed_yaw = atan2(fwd.x, fwd.z)

	var cfg: Dictionary = PRESETS[clampi(preset_index, 0, PRESETS.size() - 1)]
	fov = float(cfg["fov"])

	if preset_index == 3:
		# Cockpit driver eye mount
		var eye_pos := v_pos + v_basis * CockpitInterior3D.DRIVER_EYE_LOCAL
		var look_pt := eye_pos + v_basis.z * 16.0 - v_basis.y * 0.45
		_smoothed_pos = eye_pos
		_smoothed_look = look_pt
		global_transform = Transform3D(_safe_look_basis(eye_pos, look_pt, v_basis.y), eye_pos)
	elif preset_index == 2:
		# Hood mount
		var csize: Vector3 = target_vehicle.spec.get("chassis_size", Vector3(2.0, 0.72, 4.4))
		var hood_local := Vector3(0.0, csize.y * 1.18 + 0.24, csize.z * 0.16)
		var h_pos := v_pos + v_basis * hood_local
		var h_look := h_pos + v_basis.z * 15.0 - v_basis.y * 0.35
		_smoothed_pos = h_pos
		_smoothed_look = h_look
		global_transform = Transform3D(_safe_look_basis(h_pos, h_look, v_basis.y), h_pos)
	else:
		var dist := maxf(3.0, float(cfg["dist"]) + zoom_offset)
		_smoothed_pos = v_pos - fwd * dist + Vector3(0.0, float(cfg["height"]), 0.0)
		_smoothed_look = v_pos + fwd * float(cfg["look_ahead"]) + Vector3(0.0, 1.05, 0.0)
		global_transform = Transform3D(_safe_look_basis(_smoothed_pos, _smoothed_look, Vector3.UP), _smoothed_pos)

	_initialized = true


func _physics_process(delta: float) -> void:
	if target_vehicle == null or not is_instance_valid(target_vehicle) or not target_vehicle.is_inside_tree():
		return
	if not _initialized:
		snap_immediately()
		return

	var safe_idx := clampi(preset_index, 0, PRESETS.size() - 1)
	var cfg: Dictionary = PRESETS[safe_idx]
	_transition_blend = maxf(0.0, _transition_blend - delta * 6.5)

	# Speed & Nitro FOV sensation (subtle in Cockpit/Hood so instruments stay readable, bold in Chase/Cinematic!)
	var is_interior := (safe_idx in [2, 3])
	var nitro_fov_kick := (4.2 if is_interior else 9.5) if target_vehicle.is_nitro_active else 0.0
	var speed_fov_kick := clampf(target_vehicle.speed_kmh * (0.035 if is_interior else 0.08), 0.0, 4.0 if is_interior else 7.8)
	var transition_fov_dip := -2.5 * sin(_transition_blend * PI)
	var target_fov := clampf(float(cfg["fov"]) + speed_fov_kick + nitro_fov_kick + transition_fov_dip, 48.0, 94.0)
	fov = lerpf(fov, target_fov, 1.0 - exp(-8.0 * delta))

	if target_vehicle.is_nitro_active:
		_trauma = maxf(_trauma, 0.14)
	elif target_vehicle.max_wheel_slip > 0.48 and target_vehicle.grounded_wheel_count > 0:
		_trauma = maxf(_trauma, target_vehicle.max_wheel_slip * 0.12)

	_trauma = maxf(0.0, _trauma - delta * 1.75)
	_shake_time += delta * 28.0
	var shake_mag := _trauma * _trauma
	var shake_local := Vector3(
		sin(_shake_time * 1.3) * 0.18 * shake_mag,
		cos(_shake_time * 1.7) * 0.16 * shake_mag,
		sin(_shake_time * 0.9) * 0.09 * shake_mag
	)

	var v_xf := target_vehicle.global_transform
	if not v_xf.origin.is_finite():
		return
	var v_pos := v_xf.origin
	var v_basis := v_xf.basis.orthonormalized()
	var v_fwd := v_basis.z
	var v_up := v_basis.y

	# MODE 3: First-Person Cockpit Camera (rigidly mounted inside cabin with subtle G-force head sway!)
	if safe_idx == 3:
		var target_g := Vector3(
			clampf(-target_vehicle.smoothed_steer * 0.025, -0.03, 0.03),
			clampf(-target_vehicle.linear_velocity.y * 0.004, -0.025, 0.025),
			clampf(-target_vehicle.smoothed_throttle * 0.022 + (0.018 if target_vehicle.brake_input > 0.3 else 0.0), -0.035, 0.03)
		)
		_cockpit_g_offset = _cockpit_g_offset.lerp(target_g, 1.0 - exp(-12.0 * delta))
		var eye_local := CockpitInterior3D.DRIVER_EYE_LOCAL + _cockpit_g_offset + shake_local * 0.14
		var eye_world := v_pos + v_basis * eye_local
		var look_world := eye_world + v_fwd * 16.0 - v_up * 0.42 - v_basis.x * (target_vehicle.smoothed_steer * 1.1)
		_smoothed_pos = eye_world
		_smoothed_look = look_world
		global_transform = Transform3D(_safe_look_basis(eye_world, look_world, v_up), eye_world)
		return

	# MODE 2: Hood Camera (mounted cleanly above front hood cowl — never clips into hood or roof!)
	if safe_idx == 2:
		var csize: Vector3 = target_vehicle.spec.get("chassis_size", Vector3(2.0, 0.72, 4.4))
		var hood_local := Vector3(0.0, csize.y * 1.18 + 0.24, csize.z * 0.18) + shake_local * 0.28
		var hood_world := v_pos + v_basis * hood_local
		var hood_look := hood_world + v_fwd * 16.0 - v_up * 0.32
		_smoothed_pos = hood_world
		_smoothed_look = hood_look
		global_transform = Transform3D(_safe_look_basis(hood_world, hood_look, v_up), hood_world)
		return

	# MODES 0, 1, 4: Exterior Chase, Close Chase & Dynamic Cinematic Camera
	var horiz_fwd := Vector3(v_fwd.x, 0.0, v_fwd.z)
	if target_vehicle.forward_speed_mps > 2.5:
		var vel_h := Vector3(target_vehicle.linear_velocity.x, 0.0, target_vehicle.linear_velocity.z)
		if vel_h.length_squared() > 1.0:
			horiz_fwd = horiz_fwd.lerp(vel_h.normalized(), 0.35)
	if horiz_fwd.length_squared() < 0.01:
		horiz_fwd = Vector3(0.0, 0.0, 1.0)
	horiz_fwd = horiz_fwd.normalized()

	var desired_yaw := atan2(horiz_fwd.x, horiz_fwd.z)
	if safe_idx == 4:
		# Cinematic Camera gently sweeps laterally to showcase both supercar profile and mountain/city skyline!
		_cinematic_orbit_time += delta * 0.38
		desired_yaw += sin(_cinematic_orbit_time) * 0.42

	var yaw_speed := 3.4 if safe_idx == 4 else (7.0 if safe_idx == 1 else 5.2)
	_smoothed_yaw = lerp_angle(_smoothed_yaw, desired_yaw, 1.0 - exp(-yaw_speed * delta))
	var cam_back_dir := Vector3(sin(_smoothed_yaw), 0.0, cos(_smoothed_yaw))

	var climb_y := clampf(v_fwd.y, -0.65, 0.75)
	_smoothed_pitch_boost = lerpf(_smoothed_pitch_boost, climb_y, 1.0 - exp(-4.5 * delta))

	var eff_dist := maxf(3.0, float(cfg["dist"]) + zoom_offset)
	var eff_height := maxf(1.30, float(cfg["height"]) + zoom_offset * 0.30 - _smoothed_pitch_boost * 1.10)
	if safe_idx == 4:
		eff_height += sin(_cinematic_orbit_time * 0.7) * 0.55

	var pivot := v_pos + Vector3(0.0, 1.18, 0.0)
	var desired_cam_pos := v_pos - cam_back_dir * eff_dist + Vector3(0.0, eff_height, 0.0)

	# Terrain & Tunnel Ceiling Raycast Avoidance so Chase/Cinematic cameras never clip through walls or tunnel roofs!
	var world_3d := get_world_3d()
	if world_3d != null and world_3d.direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(pivot, desired_cam_pos)
		query.exclude = [target_vehicle.get_rid()]
		var hit := world_3d.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_normal: Vector3 = hit["normal"]
			var to_cam := desired_cam_pos - pivot
			if to_cam.length_squared() > 0.01:
				var safe_dist := maxf(2.05, pivot.distance_to(hit_pos) - 0.45)
				desired_cam_pos = pivot + to_cam.normalized() * safe_dist + hit_normal * 0.24

	var look_ahead_dist := float(cfg["look_ahead"]) + clampf(target_vehicle.forward_speed_mps * 0.15, -1.2, 3.0)
	var desired_look := v_pos + horiz_fwd * look_ahead_dist + Vector3(0.0, 1.12 + maxf(0.0, _smoothed_pitch_boost) * 2.6, 0.0)

	var pos_rate := 10.5 if safe_idx == 1 else 7.8
	_smoothed_pos = _smoothed_pos.lerp(desired_cam_pos, 1.0 - exp(-pos_rate * delta))
	_smoothed_look = _smoothed_look.lerp(desired_look, 1.0 - exp(-9.8 * delta))

	# Safety clamp so exterior camera never drifts closer than 1.85m to vehicle center
	var diff_v := _smoothed_pos - pivot
	if diff_v.length_squared() < 1.85 * 1.85 and diff_v.length_squared() > 0.0001:
		_smoothed_pos = pivot + diff_v.normalized() * 1.85

	var final_pos := _smoothed_pos + shake_local
	var safe_basis := _safe_look_basis(final_pos, _smoothed_look, Vector3.UP)
	var roll_shake := sin(_shake_time * 2.1) * 0.03 * shake_mag
	if absf(roll_shake) > 0.0001:
		safe_basis = safe_basis * Basis(Vector3.FORWARD, roll_shake)
	global_transform = Transform3D(safe_basis.orthonormalized(), final_pos)
