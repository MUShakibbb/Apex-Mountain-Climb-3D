class_name ChaseCamera3D
extends Camera3D

# Smooth third-person off-road follow camera with uphill slope look-ahead,
# terrain collision avoidance raycasting, trauma-based impact shake, and distance presets.

const PRESETS := [
	{"name": "Close Chase", "dist": 5.3, "height": 2.25, "look_ahead": 3.4, "fov": 68.0},
	{"name": "Standard Chase", "dist": 7.1, "height": 3.05, "look_ahead": 4.2, "fov": 65.0},
	{"name": "Mountain Panorama", "dist": 10.2, "height": 4.55, "look_ahead": 5.2, "fov": 68.0},
	{"name": "Hood Trail Cam", "dist": -0.35, "height": 1.38, "look_ahead": 9.5, "fov": 72.0},
]

var target_vehicle: OffroadVehicle
var preset_index: int = 1
var zoom_offset: float = 0.0

var _smoothed_pos: Vector3 = Vector3.ZERO
var _smoothed_look: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _smoothed_pitch_boost: float = 0.0
var _initialized: bool = false

# Trauma camera shake (0..1)
var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	near = 0.15
	far = 900.0
	if GameState != null:
		preset_index = clampi(int(GameState.settings.get("camera_distance_preset", 1)), 0, PRESETS.size() - 1)
		zoom_offset = float(GameState.settings.get("camera_zoom_offset", 0.0))


func attach_to_vehicle(vehicle: OffroadVehicle) -> void:
	target_vehicle = vehicle
	_initialized = false
	if target_vehicle != null:
		if not target_vehicle.landing_impact.is_connected(_on_vehicle_impact):
			target_vehicle.landing_impact.connect(_on_vehicle_impact)
		snap_immediately()


func cycle_preset() -> String:
	preset_index = (preset_index + 1) % PRESETS.size()
	if GameState != null:
		GameState.update_setting("camera_distance_preset", preset_index)
	return String(PRESETS[preset_index]["name"])


func adjust_distance(delta_zoom: float) -> void:
	zoom_offset = clampf(zoom_offset + delta_zoom, -2.2, 4.0)
	if GameState != null:
		GameState.update_setting("camera_zoom_offset", zoom_offset)


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _on_vehicle_impact(intensity: float, _pos: Vector3) -> void:
	add_trauma(0.28 + intensity * 0.68)


func snap_immediately() -> void:
	if target_vehicle == null:
		return
	var fwd := target_vehicle.global_transform.basis.z.normalized()
	_smoothed_yaw = atan2(fwd.x, fwd.z)
	var cfg: Dictionary = PRESETS[preset_index]
	var dist := maxf(2.5, float(cfg["dist"]) + zoom_offset)
	_smoothed_pos = target_vehicle.global_position - fwd * dist + Vector3(0.0, float(cfg["height"]), 0.0)
	_smoothed_look = target_vehicle.global_position + fwd * float(cfg["look_ahead"]) + Vector3(0.0, 1.0, 0.0)
	fov = float(cfg["fov"])
	look_at_from_position(_smoothed_pos, _smoothed_look, Vector3.UP)
	_initialized = true


func _physics_process(delta: float) -> void:
	if target_vehicle == null or not is_instance_valid(target_vehicle):
		return
	if not _initialized:
		snap_immediately()
		return

	var cfg: Dictionary = PRESETS[preset_index]
	var nitro_fov_kick := 9.5 if target_vehicle.is_nitro_active else 0.0
	fov = lerpf(fov, float(cfg["fov"]) + clampf(target_vehicle.speed_kmh * 0.08, 0.0, 7.5) + nitro_fov_kick, 1.0 - exp(-6.5 * delta))

	if target_vehicle.is_nitro_active:
		_trauma = maxf(_trauma, 0.16)
	elif target_vehicle.max_wheel_slip > 0.45 and target_vehicle.grounded_wheel_count > 0:
		_trauma = maxf(_trauma, target_vehicle.max_wheel_slip * 0.14)

	_trauma = maxf(0.0, _trauma - delta * 1.65)
	_shake_time += delta * 28.0
	var shake_mag := _trauma * _trauma
	var shake_offset := Vector3(
		sin(_shake_time * 1.3) * 0.22 * shake_mag,
		cos(_shake_time * 1.7) * 0.20 * shake_mag,
		sin(_shake_time * 0.9) * 0.12 * shake_mag
	)

	var v_pos := target_vehicle.global_position
	var v_fwd := target_vehicle.global_transform.basis.z.normalized()
	var v_up := target_vehicle.global_transform.basis.y.normalized()

	# Hood camera mode (preset 3)
	if preset_index == 3:
		var hood_pos := v_pos + v_up * float(cfg["height"]) + v_fwd * 0.45 + shake_offset * 0.45
		var hood_look := v_pos + v_fwd * float(cfg["look_ahead"]) + v_up * 1.15
		_smoothed_pos = _smoothed_pos.lerp(hood_pos, 1.0 - exp(-18.0 * delta))
		_smoothed_look = _smoothed_look.lerp(hood_look, 1.0 - exp(-16.0 * delta))
		if _smoothed_pos.distance_squared_to(_smoothed_look) > 0.05:
			look_at_from_position(_smoothed_pos, _smoothed_look, Vector3.UP)
		return

	# Third-person chase camera: align smoothly behind vehicle heading & velocity
	var horiz_fwd := Vector3(v_fwd.x, 0.0, v_fwd.z)
	if target_vehicle.forward_speed_mps > 2.5:
		var vel_h := Vector3(target_vehicle.linear_velocity.x, 0.0, target_vehicle.linear_velocity.z)
		if vel_h.length_squared() > 1.0:
			horiz_fwd = horiz_fwd.lerp(vel_h.normalized(), 0.35)
	if horiz_fwd.length_squared() < 0.01:
		horiz_fwd = Vector3(0.0, 0.0, 1.0)
	horiz_fwd = horiz_fwd.normalized()

	var desired_yaw := atan2(horiz_fwd.x, horiz_fwd.z)
	_smoothed_yaw = lerp_angle(_smoothed_yaw, desired_yaw, 1.0 - exp(-4.8 * delta))
	var cam_back_dir := Vector3(sin(_smoothed_yaw), 0.0, cos(_smoothed_yaw))

	# Adapt height & look-ahead elevation to steep mountain slope so we always see the road ahead!
	var climb_y := clampf(v_fwd.y, -0.65, 0.75)
	_smoothed_pitch_boost = lerpf(_smoothed_pitch_boost, climb_y, 1.0 - exp(-4.2 * delta))

	var eff_dist := maxf(3.2, float(cfg["dist"]) + zoom_offset)
	var eff_height := float(cfg["height"]) + zoom_offset * 0.32 - _smoothed_pitch_boost * 1.15
	eff_height = maxf(1.35, eff_height)

	var pivot := v_pos + Vector3(0.0, 1.15, 0.0)
	var desired_cam_pos := v_pos - cam_back_dir * eff_dist + Vector3(0.0, eff_height, 0.0)

	# Terrain raycast collision check so camera never clips through mountain cliffs or ground
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(pivot, desired_cam_pos)
		query.exclude = [target_vehicle.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_normal: Vector3 = hit["normal"]
			var safe_dist := maxf(1.8, pivot.distance_to(hit_pos) - 0.42)
			desired_cam_pos = pivot + (desired_cam_pos - pivot).normalized() * safe_dist + hit_normal * 0.25

	var look_ahead_dist := float(cfg["look_ahead"]) + clampf(target_vehicle.forward_speed_mps * 0.16, -1.5, 3.2)
	var desired_look := v_pos + horiz_fwd * look_ahead_dist + Vector3(0.0, 1.15 + maxf(0.0, _smoothed_pitch_boost) * 2.8, 0.0)

	_smoothed_pos = _smoothed_pos.lerp(desired_cam_pos, 1.0 - exp(-7.5 * delta))
	_smoothed_look = _smoothed_look.lerp(desired_look, 1.0 - exp(-9.5 * delta))

	var final_pos := _smoothed_pos + shake_offset
	if final_pos.distance_squared_to(_smoothed_look) > 0.05:
		look_at_from_position(final_pos, _smoothed_look, Vector3.UP)
		rotation.z += sin(_shake_time * 2.1) * 0.035 * shake_mag
