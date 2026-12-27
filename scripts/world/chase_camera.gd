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
	{"id": "chase", "name": "Third-Person Chase", "dist": 6.65, "height": 1.96, "look_ahead": 3.4, "look_up": 1.04, "fov": 66.0},
	{"id": "close_chase", "name": "Close Chase", "dist": 4.90, "height": 1.56, "look_ahead": 3.8, "look_up": 0.98, "fov": 70.0},
	{"id": "hood", "name": "Hood Camera", "dist": 0.0, "height": 1.0, "look_ahead": 26.0, "look_up": 0.0, "fov": 73.0},
	{"id": "cockpit", "name": "First-Person Cockpit", "dist": 0.0, "height": 1.19, "look_ahead": 24.0, "look_up": 0.0, "fov": 73.0},
	{"id": "cinematic", "name": "Cinematic Camera", "dist": 8.35, "height": 2.52, "look_ahead": 4.2, "look_up": 1.08, "fov": 62.0},
]

var target_vehicle: OffroadVehicle
var cockpit_node: CockpitInterior3D
var preset_index: int = 0
var zoom_offset: float = 0.0

var _smoothed_pos: Vector3 = Vector3.ZERO
var _smoothed_look: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _smoothed_pitch_boost: float = 0.0
var _smoothed_bank_roll: float = 0.0
var _cockpit_g_offset: Vector3 = Vector3.ZERO
var _cinematic_orbit_time: float = 0.0
var _transition_blend: float = 0.0
var _initialized: bool = false

var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	near = 0.08
	far = 1400.0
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
	_smoothed_bank_roll = 0.0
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
	if target_vehicle != null and is_instance_valid(target_vehicle):
		var ext_body := target_vehicle.get_node_or_null("VehicleBodyVisual") as Node3D
		if ext_body != null:
			ext_body.visible = (preset_index != 3)
			var roof_bar := ext_body.get_node_or_null("RoofLightBarMesh") as Node3D
			if roof_bar != null:
				roof_bar.visible = (preset_index != 2 and preset_index != 3)


# Exact per-vehicle Hood (Bonnet) Camera mount strictly IN FRONT OF windshield & roof on all 12 vehicles!
static func _get_hood_mount_for_spec(spec: Dictionary) -> Vector3:
	var style := String(spec.get("body_style", spec.get("id", "sakib")))
	var csize: Vector3 = spec.get("chassis_size", Vector3(2.0, 0.72, 4.4))
	match style:
		"lamborghini", "mclaren", "bugatti":
			return Vector3(0.0, 0.75, csize.z * 0.325)
		"porsche", "bmw":
			return Vector3(0.0, 0.90, csize.z * 0.295)
		"rolls_royce", "g63":
			return Vector3(0.0, 1.05, csize.z * 0.245)
		"pickup":
			return Vector3(0.0, 1.04, csize.z * 0.315)
		"jeep":
			return Vector3(0.0, 1.00, csize.z * 0.265)
		_: # god_sakib, god_nasrullah, god_mahir
			return Vector3(0.0, 1.03, csize.z * 0.305)


static func _get_exterior_vehicle_height_offset(spec: Dictionary) -> float:
	var style := String(spec.get("body_style", spec.get("id", "sakib")))
	match style:
		"rolls_royce", "g63":
			return 0.24
		"pickup", "jeep", "god_sakib", "god_nasrullah", "god_mahir":
			return 0.16
		_:
			return 0.0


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
	_smoothed_pitch_boost = clampf(fwd.y, -0.65, 0.75)

	var cfg: Dictionary = PRESETS[clampi(preset_index, 0, PRESETS.size() - 1)]
	fov = float(cfg["fov"])

	if preset_index == 3:
		# Left-Hand-Drive Cockpit driver eye mount with wide-open highway sightline & full wheel+cluster frame
		var eye_pos := v_pos + v_basis * CockpitInterior3D.DRIVER_EYE_LOCAL
		var look_pt := eye_pos + v_basis.z * 24.0 - v_basis.y * 1.65 - v_basis.x * 0.14
		_smoothed_pos = eye_pos
		_smoothed_look = look_pt
		global_transform = Transform3D(_safe_look_basis(eye_pos, look_pt, v_basis.y), eye_pos)
	elif preset_index == 2:
		# Per-vehicle forward Hood mount (strictly ahead of windshield & roof!)
		var hood_local := _get_hood_mount_for_spec(target_vehicle.spec)
		var h_pos := v_pos + v_basis * hood_local
		var h_look := h_pos + v_basis.z * 26.0 - v_basis.y * 0.24
		_smoothed_pos = h_pos
		_smoothed_look = h_look
		global_transform = Transform3D(_safe_look_basis(h_pos, h_look, v_basis.y), h_pos)
	else:
		var h_off := _get_exterior_vehicle_height_offset(target_vehicle.spec)
		var dist := maxf(3.0, float(cfg["dist"]) + zoom_offset)
		var horiz := Vector3(fwd.x, 0.0, fwd.z)
		if horiz.length_squared() < 0.01:
			horiz = Vector3(0.0, 0.0, 1.0)
		horiz = horiz.normalized()
		var l_ahead := float(cfg["look_ahead"])
		_smoothed_pos = v_pos - horiz * dist + Vector3(0.0, float(cfg["height"]) + h_off - _smoothed_pitch_boost * 1.15, 0.0)
		_smoothed_look = v_pos + horiz * l_ahead + Vector3(0.0, float(cfg["look_up"]) + h_off * 0.55 + _smoothed_pitch_boost * l_ahead * 0.88, 0.0)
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
	var nitro_fov_kick := (3.8 if is_interior else 9.0) if target_vehicle.is_nitro_active else 0.0
	var speed_fov_kick := clampf(target_vehicle.speed_kmh * (0.032 if is_interior else 0.075), 0.0, 3.6 if is_interior else 7.4)
	var transition_fov_dip := -2.2 * sin(_transition_blend * PI)
	var target_fov := clampf(float(cfg["fov"]) + speed_fov_kick + nitro_fov_kick + transition_fov_dip, 48.0, 92.0)
	fov = lerpf(fov, target_fov, 1.0 - exp(-8.0 * delta))

	if target_vehicle.is_nitro_active:
		_trauma = maxf(_trauma, 0.12)
	elif target_vehicle.max_wheel_slip > 0.48 and target_vehicle.grounded_wheel_count > 0:
		_trauma = maxf(_trauma, target_vehicle.max_wheel_slip * 0.10)

	_trauma = maxf(0.0, _trauma - delta * 1.85)
	_shake_time += delta * 28.0
	var shake_mag := _trauma * _trauma
	var shake_local := Vector3(
		sin(_shake_time * 1.3) * 0.16 * shake_mag,
		cos(_shake_time * 1.7) * 0.14 * shake_mag,
		sin(_shake_time * 0.9) * 0.08 * shake_mag
	)

	var v_xf := target_vehicle.global_transform
	if not v_xf.origin.is_finite():
		return
	var v_pos := v_xf.origin
	var v_basis := v_xf.basis.orthonormalized()
	var v_fwd := v_basis.z
	var v_up := v_basis.y

	# MODE 3: First-Person Cockpit Camera (Left-Hand-Drive, wide-open road sightline + live 3D steering & gauges!)
	if safe_idx == 3:
		var target_g := Vector3(
			clampf(target_vehicle.smoothed_steer * 0.022, -0.028, 0.028),
			clampf(-target_vehicle.linear_velocity.y * 0.0035, -0.022, 0.022),
			clampf(-target_vehicle.smoothed_throttle * 0.020 + (0.016 if target_vehicle.brake_input > 0.3 else 0.0), -0.032, 0.026)
		)
		_cockpit_g_offset = _cockpit_g_offset.lerp(target_g, 1.0 - exp(-12.0 * delta))
		var eye_local := CockpitInterior3D.DRIVER_EYE_LOCAL + _cockpit_g_offset + shake_local * 0.12
		var eye_world := v_pos + v_basis * eye_local
		var look_world := eye_world + v_fwd * 24.0 - v_up * 1.65 - v_basis.x * (0.14 - target_vehicle.smoothed_steer * 1.25)
		_smoothed_pos = eye_world
		_smoothed_look = look_world
		global_transform = Transform3D(_safe_look_basis(eye_world, look_world, v_up), eye_world)
		return

	# MODE 2: Hood Camera (strictly in front of windshield & roof —sleek front 20% hood crest + 80% open highway!)
	if safe_idx == 2:
		var hood_local := _get_hood_mount_for_spec(target_vehicle.spec) + shake_local * 0.22
		var hood_world := v_pos + v_basis * hood_local
		var hood_look := hood_world + v_fwd * 26.0 - v_up * 0.24 + v_basis.x * (target_vehicle.smoothed_steer * 1.1)
		_smoothed_pos = hood_world
		_smoothed_look = hood_look
		global_transform = Transform3D(_safe_look_basis(hood_world, hood_look, v_up), hood_world)
		return

	# MODES 0, 1, 4: Heroic Asphalt-9 Exterior Chase, Close Chase & Dynamic Cinematic Camera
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
		# Smooth drivable Cinematic 3/4 showcase sweep (±14°)
		_cinematic_orbit_time += delta * 0.34
		desired_yaw += sin(_cinematic_orbit_time) * 0.25

	var yaw_speed := 3.8 if safe_idx == 4 else (7.4 if safe_idx == 1 else 5.6)
	_smoothed_yaw = lerp_angle(_smoothed_yaw, desired_yaw, 1.0 - exp(-yaw_speed * delta))
	var cam_back_dir := Vector3(sin(_smoothed_yaw), 0.0, cos(_smoothed_yaw))

	# Full Bidirectional Slope Pitch Tracking (follows road UP mountain climbs AND DOWN over hill crests!)
	var climb_y := clampf(v_fwd.y, -0.65, 0.75)
	if target_vehicle.forward_speed_mps > 3.0 and target_vehicle.grounded_wheel_count >= 2:
		var vel_norm := target_vehicle.linear_velocity.normalized()
		climb_y = clampf(lerpf(climb_y, vel_norm.y, 0.35), -0.65, 0.75)
	_smoothed_pitch_boost = lerpf(_smoothed_pitch_boost, climb_y, 1.0 - exp(-5.2 * delta))

	var h_off := _get_exterior_vehicle_height_offset(target_vehicle.spec)
	var eff_dist := maxf(3.0, float(cfg["dist"]) + zoom_offset)
	var eff_height := maxf(1.18, float(cfg["height"]) + h_off + zoom_offset * 0.26 - _smoothed_pitch_boost * 1.35)
	if safe_idx == 4:
		eff_height += sin(_cinematic_orbit_time * 0.65) * 0.32

	var pivot := v_pos + Vector3(0.0, 1.08 + h_off * 0.5, 0.0)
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
				var safe_dist := maxf(2.15, pivot.distance_to(hit_pos) - 0.45)
				desired_cam_pos = pivot + to_cam.normalized() * safe_dist + hit_normal * 0.24

	var look_ahead_dist := float(cfg["look_ahead"]) + clampf(target_vehicle.forward_speed_mps * 0.14, -1.0, 2.8)
	var look_y := float(cfg["look_up"]) + h_off * 0.55 + _smoothed_pitch_boost * (look_ahead_dist * 0.90)
	var desired_look := v_pos + horiz_fwd * look_ahead_dist + Vector3(0.0, look_y, 0.0)

	var pos_rate := 11.2 if safe_idx == 1 else 8.4
	_smoothed_pos = _smoothed_pos.lerp(desired_cam_pos, 1.0 - exp(-pos_rate * delta))
	_smoothed_look = _smoothed_look.lerp(desired_look, 1.0 - exp(-10.5 * delta))

	# Safety clamp so exterior camera never drifts closer than 1.95m to vehicle center
	var diff_v := _smoothed_pos - pivot
	if diff_v.length_squared() < 1.95 * 1.95 and diff_v.length_squared() > 0.0001:
		_smoothed_pos = pivot + diff_v.normalized() * 1.95

	var final_pos := _smoothed_pos + shake_local
	var safe_basis := _safe_look_basis(final_pos, _smoothed_look, Vector3.UP)

	var target_bank := (-target_vehicle.smoothed_steer * clampf(target_vehicle.speed_kmh / 140.0, 0.0, 1.0) * (0.042 if safe_idx == 4 else 0.018))
	_smoothed_bank_roll = lerpf(_smoothed_bank_roll, target_bank, 1.0 - exp(-6.0 * delta))
	var roll_total := _smoothed_bank_roll + sin(_shake_time * 2.1) * 0.028 * shake_mag
	if absf(roll_total) > 0.0001:
		safe_basis = safe_basis * Basis(Vector3.FORWARD, roll_total)
	global_transform = Transform3D(safe_basis.orthonormalized(), final_pos)
