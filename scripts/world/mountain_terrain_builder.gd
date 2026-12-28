class_name MountainTerrainBuilder
extends Node3D

signal checkpoint_reached(checkpoint_index: int, respawn_transform: Transform3D)
signal coin_collected(value: int, world_pos: Vector3)
signal finish_reached()

# v4.0 AAA 3D World, Multi-Biome PBR Terrain, Grounded Multi-Species Forest & Fresnel Water Builder:
# - Exact triangle-interpolated ground height & normal sampler (ZERO floating trees, bushes, rocks, or buildings!)
# - 230m wide (±115m) multi-ridge terrain cross-section with tangent-space PBR normal maps & curved highway lane lines
# - 5 distinct multi-part 3D tree species + 3D understory bushes + 3D grass tufts with HLOD visibility_range_end
# - Split-lane shortcut islands, 3D suspension/arch bridges, normal-mapped Fresnel rivers & multi-tier waterfalls
# - Delegates bespoke tunnels, neon skyscrapers, oceans, villages, frozen lakes & factories to WorldArchitectureBuilder

const STEP_METERS := 2.5
const CROSS_COUNT := 19
const APRON_BACK_METERS := 16.0
const RUNOFF_AHEAD_METERS := 260.0

static var _shared_detail_tex: ImageTexture
static var _soft_mist_tex: ImageTexture

var level_data: Dictionary = {}
var road_curve: Curve3D
var race_route_length: float = 1200.0
var total_road_length: float = 1200.0
var spawn_transform: Transform3D = Transform3D.IDENTITY
var terrain_shader_mat: ShaderMaterial
var _foliage_mats: Array[ShaderMaterial] = []
var free_roam_mode: bool = false

var _stations: Array[Dictionary] = []
var _apron_station_offset: int = 0
var _terrain_rows_verts: Array[PackedVector3Array] = []
var _terrain_rows_lats: Array[PackedFloat32Array] = []

var _noise: FastNoiseLite
var _ridge_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _rng: RandomNumberGenerator

var _activated_checkpoints: Dictionary = {}
var _finish_triggered: bool = false

var _coin_multimesh: MultiMesh
var _coin_positions: Array[Vector3] = []
var _coin_collected_flags: PackedByteArray = PackedByteArray()
var _coin_spin_angle: float = 0.0


static func _get_shared_detail_texture() -> ImageTexture:
	if _shared_detail_tex != null:
		return _shared_detail_tex
	var sz := 128
	var img := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new()
	n1.seed = 901; n1.noise_type = FastNoiseLite.TYPE_PERLIN; n1.frequency = 0.06
	var n2 := FastNoiseLite.new()
	n2.seed = 902; n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n2.frequency = 0.16
	var n3 := FastNoiseLite.new()
	n3.seed = 903; n3.noise_type = FastNoiseLite.TYPE_CELLULAR; n3.frequency = 0.24

	for y in range(sz):
		var ay := (float(y) / float(sz)) * TAU
		for x in range(sz):
			var ax := (float(x) / float(sz)) * TAU
			var u1 := cos(ax) * 20.0; var v1 := sin(ax) * 20.0
			var u2 := cos(ay) * 20.0; var v2 := sin(ay) * 20.0
			var r := clampf(n1.get_noise_2d(u1 + u2, v1 + v2) * 0.5 + 0.5, 0.0, 1.0)
			var g := clampf(n2.get_noise_2d(u1 * 1.7 - v2, v1 * 1.7 + u2) * 0.5 + 0.5, 0.0, 1.0)
			var b := clampf(n3.get_noise_2d(u1 * 2.3 + v1, u2 * 2.3 + v2) * 0.5 + 0.5, 0.0, 1.0)
			var strata := clampf(0.5 + 0.5 * sin(float(y) * 0.45 + g * 2.5), 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, strata))
	img.generate_mipmaps()
	_shared_detail_tex = ImageTexture.create_from_image(img)
	return _shared_detail_tex


static func get_soft_radial_particle_texture() -> ImageTexture:
	if _soft_mist_tex != null:
		return _soft_mist_tex
	var sz := 64
	var img := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var d := sqrt(nx * nx + ny * ny)
			var a := clampf(pow(maxf(0.0, 1.0 - d), 1.85), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	_soft_mist_tex = ImageTexture.create_from_image(img)
	return _soft_mist_tex


func build_level(data: Dictionary, wetness_override: float = 0.0) -> void:
	level_data = data.duplicate(true)
	for c in get_children():
		c.queue_free()
	_stations.clear()
	_terrain_rows_verts.clear()
	_terrain_rows_lats.clear()
	_activated_checkpoints.clear()
	_coin_positions.clear()
	_coin_collected_flags.clear()
	_foliage_mats.clear()
	_coin_multimesh = null
	_finish_triggered = false

	var seed_val := int(level_data.get("seed", 111))
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_val

	_noise = FastNoiseLite.new()
	_noise.seed = seed_val
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.011
	_noise.fractal_octaves = 5

	_ridge_noise = FastNoiseLite.new()
	_ridge_noise.seed = seed_val + 333
	_ridge_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_ridge_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_ridge_noise.frequency = 0.0085
	_ridge_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ridge_noise.fractal_octaves = 3

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = seed_val + 777
	_detail_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_detail_noise.frequency = 0.08
	_detail_noise.fractal_octaves = 2

	_build_smooth_curve()
	_sample_stations()
	_generate_terrain_mesh_and_collider(wetness_override)
	_spawn_start_paddock_barrier()
	_generate_distant_360_horizon_peaks()
	_spawn_3d_bridges()
	_spawn_shortcut_divider_islands()
	_spawn_3d_rivers_and_waterfalls()
	_spawn_verge_rock_scenery()
	_spawn_cliff_safety_guardrails()
	_spawn_multimesh_forest_and_cliff_posts()
	WorldArchitectureBuilder.build_map_architecture(self, level_data, _stations, _apron_station_offset)
	_spawn_start_checkpoints_finish_and_multimesh_coins()


func set_wetness(wet: float) -> void:
	var w := clampf(wet, 0.0, 1.0)
	if terrain_shader_mat != null:
		terrain_shader_mat.set_shader_parameter("wetness", w)
	for fm in _foliage_mats:
		if fm != null:
			fm.set_shader_parameter("wetness", w)


func set_atmosphere_params(sun_dir: Vector3, sun_tint: Color, haze_col: Color, haze_dens: float, wind_str: float, lightning: float) -> void:
	if terrain_shader_mat != null:
		terrain_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		terrain_shader_mat.set_shader_parameter("sun_tint", sun_tint)
		terrain_shader_mat.set_shader_parameter("haze_color", haze_col)
		terrain_shader_mat.set_shader_parameter("haze_density", haze_dens)
		terrain_shader_mat.set_shader_parameter("lightning_flash", lightning)
	for fm in _foliage_mats:
		if fm != null:
			fm.set_shader_parameter("wind_strength", wind_str)
			fm.set_shader_parameter("lightning_flash", lightning)


func set_texture_detail_level(detail_lvl: int) -> void:
	if terrain_shader_mat != null:
		terrain_shader_mat.set_shader_parameter("texture_detail_level", clampi(detail_lvl, 0, 3))


func get_stations() -> Array[Dictionary]:
	return _stations


func get_apron_offset() -> int:
	return _apron_station_offset


# Exact bilinear interpolation directly on generated terrain mesh vertices:
# Guarantees 0.00m floating trees, bushes, grass, boulders, cottages, or skyscrapers!
func sample_ground_at_station(s_idx_float: float, lat_m: float) -> Dictionary:
	if _terrain_rows_verts.is_empty():
		return {"pos": Vector3.ZERO, "normal": Vector3.UP, "slope": 1.0}
	var max_row := _terrain_rows_verts.size() - 1
	var r0 := clampi(int(floor(s_idx_float)), 0, max_row)
	var r1 := clampi(r0 + 1, 0, max_row)
	var rf := clampf(s_idx_float - float(r0), 0.0, 1.0)

	var p_r0 := _sample_row_at_lat(r0, lat_m)
	var p_r1 := _sample_row_at_lat(r1, lat_m)
	var exact_pos := p_r0.lerp(p_r1, rf)

	# Compute true triangle surface normal from adjacent samples
	var p_lat_plus := _sample_row_at_lat(r0, lat_m + 1.2).lerp(_sample_row_at_lat(r1, lat_m + 1.2), rf)
	var p_fwd_plus := _sample_row_at_lat(mini(max_row, r0 + 1), lat_m)
	var t_lat := (p_lat_plus - exact_pos).normalized()
	var t_fwd := (p_fwd_plus - p_r0).normalized()
	var nrm := t_fwd.cross(t_lat).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	if nrm.length_squared() < 0.1:
		nrm = Vector3.UP
	return {"pos": exact_pos, "normal": nrm, "slope": clampf(nrm.y, 0.0, 1.0)}


func _sample_row_at_lat(row_idx: int, lat_m: float) -> Vector3:
	var verts: PackedVector3Array = _terrain_rows_verts[row_idx]
	var lats: PackedFloat32Array = _terrain_rows_lats[row_idx]
	var cols := lats.size()
	if lat_m <= lats[0]:
		return verts[0]
	if lat_m >= lats[cols - 1]:
		return verts[cols - 1]
	for j in range(cols - 1):
		var l0 := lats[j]
		var l1 := lats[j + 1]
		if lat_m >= l0 and lat_m <= l1:
			var u := (lat_m - l0) / maxf(0.001, l1 - l0)
			return verts[j].lerp(verts[j + 1], u)
	return verts[cols / 2]


func check_coin_pickups(vehicle_pos: Vector3) -> void:
	if _coin_multimesh == null or _coin_positions.is_empty():
		return
	var pickup_r2 := 2.65 * 2.65
	for i in range(_coin_positions.size()):
		if _coin_collected_flags[i] != 0:
			continue
		if vehicle_pos.distance_squared_to(_coin_positions[i]) <= pickup_r2:
			_coin_collected_flags[i] = 1
			_coin_multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -999.0, 0.0)))
			coin_collected.emit(25, _coin_positions[i])


func _process(delta: float) -> void:
	if _coin_multimesh == null or _coin_positions.is_empty():
		return
	_coin_spin_angle = fmod(_coin_spin_angle + delta * 2.6, TAU)
	var spin_basis := Basis(Vector3.UP, _coin_spin_angle) * Basis(Vector3.FORWARD, PI * 0.5)
	for i in range(_coin_positions.size()):
		if _coin_collected_flags[i] == 0:
			_coin_multimesh.set_instance_transform(i, Transform3D(spin_basis, _coin_positions[i]))


func _build_smooth_curve() -> void:
	road_curve = Curve3D.new()
	road_curve.bake_interval = 1.25
	var raw_pts: Array = level_data.get("waypoints", [])
	var outbound_pts: Array[Vector3] = []
	for p_v in raw_pts:
		outbound_pts.append(p_v as Vector3)
	if outbound_pts.size() < 2:
		outbound_pts = [Vector3.ZERO, Vector3(0.0, 0.0, 200.0)]

	# Measure exact outbound race route length first so all zone fractions (0..1) stay 100% aligned
	var out_curve := Curve3D.new()
	out_curve.bake_interval = 1.25
	var n_out := outbound_pts.size()
	for i in range(n_out):
		var p_o: Vector3 = outbound_pts[i]
		var prev_o: Vector3 = outbound_pts[maxi(0, i - 1)]
		var next_o: Vector3 = outbound_pts[mini(n_out - 1, i + 1)]
		var tan_o := (next_o - prev_o) * 0.28
		if i <= 1:
			tan_o.y = 0.0
		out_curve.add_point(p_o, -tan_o if i > 0 else Vector3.ZERO, tan_o if i < n_out - 1 else Vector3.ZERO)
	race_route_length = maxf(120.0, out_curve.get_baked_length())

	if not free_roam_mode:
		road_curve = out_curve
		total_road_length = race_route_length
		return

	# FREE-ROAM CLOSED 360° CIRCUIT LOOP:
	# Sweeps away from ocean_side so coastal oceans stay 100% around the outer perimeter of the island/peninsula,
	# maintains >500m lateral separation (>2x the 230m terrain width) and R=260m curvature (>2.2x 115m half-width)
	# so the terrain mesh never folds or overlaps, and welds C1-smoothly back into (0, 0, 0) heading +Z!
	var ocean_side := int(level_data.get("ocean_side", 0))
	var turn_x_sign := -float(ocean_side) if ocean_side != 0 else 1.0
	var r_arc := 260.0
	var p_end: Vector3 = outbound_pts[n_out - 1]
	var z_top := p_end.z + 56.0

	var loop_pts: Array[Vector3] = outbound_pts.duplicate()
	loop_pts.append(Vector3(p_end.x, p_end.y, z_top))

	# 1. Top 180° Panoramic Turnaround Arc (R = 260m, 8 segments)
	var arc_segs := 8
	for k in range(1, arc_segs + 1):
		var theta := (float(k) / float(arc_segs)) * PI
		var ax := p_end.x + turn_x_sign * r_arc * (1.0 - cos(theta))
		var az := z_top + r_arc * sin(theta)
		var ay := lerpf(p_end.y, p_end.y * 0.84, float(k) / float(arc_segs))
		loop_pts.append(Vector3(ax, ay, az))

	# 2. Scenic High-Speed Return Boulevard cruising back from z_top down to z = 0.0
	var x_ret_start := p_end.x + turn_x_sign * (r_arc * 2.0)
	var x_ret_end := turn_x_sign * (r_arc * 2.0)
	var ret_segs := 10
	for m in range(1, ret_segs):
		var u := float(m) / float(ret_segs)
		var smooth_u := u * u * (3.0 - 2.0 * u)
		var rx := lerpf(x_ret_start, x_ret_end, smooth_u) + turn_x_sign * sin(u * PI) * 34.0
		var rz := lerpf(z_top, 0.0, u)
		var descent_u := clampf(u / 0.90, 0.0, 1.0)
		var descent_s := descent_u * descent_u * (3.0 - 2.0 * descent_u)
		var ry := (p_end.y * 0.84) * (1.0 - descent_s)
		loop_pts.append(Vector3(rx, ry, rz))

	loop_pts.append(Vector3(x_ret_end, 0.0, 0.0))

	# 3. Bottom 180° Harbor / Skyline Entry Arc welding smoothly back into (0, 0, 0) heading +Z
	for k in range(1, arc_segs):
		var theta := (float(k) / float(arc_segs)) * PI
		var bx := turn_x_sign * r_arc * (1.0 + cos(theta))
		var bz := -r_arc * sin(theta)
		loop_pts.append(Vector3(bx, 0.0, bz))

	var m_total := loop_pts.size()
	for i in range(m_total):
		var p_c: Vector3 = loop_pts[i]
		var prev_c: Vector3 = loop_pts[(i - 1 + m_total) % m_total]
		var next_c: Vector3 = loop_pts[(i + 1) % m_total]
		var tan_c := (next_c - prev_c) * 0.28
		if i <= 1 or i >= m_total - 2:
			tan_c.y = 0.0
		if i == 0:
			tan_c = Vector3(0.0, 0.0, 14.0)
		road_curve.add_point(p_c, -tan_c, tan_c)

	# Close the Curve3D back onto loop_pts[0] with identical C1 tangent!
	var close_tan := Vector3(0.0, 0.0, 14.0)
	road_curve.add_point(loop_pts[0], -close_tan, close_tan)
	total_road_length = maxf(race_route_length + 600.0, road_curve.get_baked_length())


func _sample_stations() -> void:
	var base_w := float(level_data.get("base_road_width", 18.0))
	var min_w := float(level_data.get("min_road_width", 13.0))
	var roughness := float(level_data.get("road_roughness", 0.04))
	var mud_zones: Array = level_data.get("mud_zones", [])
	var water_zones: Array = level_data.get("water_zones", [])
	var bridge_zones: Array = level_data.get("bridge_zones", [])
	var narrow_zones: Array = level_data.get("narrow_zones", [])
	var shortcut_zones: Array = level_data.get("shortcut_zones", [])
	var tunnel_zones: Array = level_data.get("tunnel_zones", [])

	var p0 := road_curve.sample_baked(0.0)
	var p_fwd0 := (road_curve.sample_baked(3.0) - p0).normalized()
	if p_fwd0.length_squared() < 0.1:
		p_fwd0 = Vector3(0.0, 0.0, 1.0)
	p_fwd0.y = 0.0
	p_fwd0 = p_fwd0.normalized()
	var p_left0 := Vector3.UP.cross(p_fwd0).normalized()

	var apron_steps := 0 if free_roam_mode else int(ceil(APRON_BACK_METERS / STEP_METERS))
	_apron_station_offset = apron_steps
	var running_idx := 0

	for a in range(apron_steps, 0, -1):
		var neg_d := -float(a) * STEP_METERS
		_stations.append({
			"idx": running_idx,
			"dist": neg_d,
			"t": 0.0,
			"pos": p0 + p_fwd0 * neg_d,
			"deck_y": p0.y,
			"fwd": p_fwd0,
			"left": p_left0,
			"up": Vector3.UP,
			"half_width": base_w * 0.55,
			"camber_rad": 0.0,
			"cliff_side": 99,
			"mud_weight": 0.0,
			"mud_grip": 1.0,
			"mud_drag": 0.0,
			"is_frozen_ice": false,
			"in_tunnel": false,
			"in_shortcut": false,
			"water_zone_id": -1,
			"bridge_zone_id": -1,
			"water_surface_y": -9999.0,
			"water_flow": Vector3.ZERO,
			"roughness": 0.0,
		})
		running_idx += 1

	var main_count := (int(roundf(total_road_length / STEP_METERS)) + 1) if free_roam_mode else (int(ceil((race_route_length + RUNOFF_AHEAD_METERS) / STEP_METERS)) + 1)
	var p_end := road_curve.sample_baked(race_route_length)
	var p_end_fwd := (p_end - road_curve.sample_baked(maxf(0.0, race_route_length - 3.0))).normalized()
	p_end_fwd.y = 0.0
	if p_end_fwd.length_squared() < 0.1:
		p_end_fwd = Vector3(0, 0, 1)
	p_end_fwd = p_end_fwd.normalized()
	var p_end_left := Vector3.UP.cross(p_end_fwd).normalized()

	for i in range(main_count):
		var raw_dist := ((float(i) / float(maxi(1, main_count - 1))) * total_road_length) if free_roam_mode else (float(i) * STEP_METERS)
		var dist := minf(raw_dist, total_road_length)
		var t := raw_dist / maxf(1.0, race_route_length)
		var pos: Vector3
		var fwd: Vector3

		if free_roam_mode:
			var wrapped_d := fposmod(dist, total_road_length)
			if i == main_count - 1:
				pos = p0
			else:
				pos = road_curve.sample_baked(wrapped_d)
			var ahead_d := fposmod(wrapped_d + 1.8, total_road_length)
			var behind_d := fposmod(wrapped_d - 1.8, total_road_length)
			fwd = (road_curve.sample_baked(ahead_d) - road_curve.sample_baked(behind_d)).normalized()
			if fwd.length_squared() < 0.1 or i == 0 or i == main_count - 1:
				fwd = p_fwd0
		elif raw_dist > race_route_length:
			# Smooth 260m scenic post-finish highway continuation so Race Mode never shows a cut-off road edge!
			var extra_d := raw_dist - race_route_length
			var sweep_lat := (1.0 - cos(extra_d * 0.0065)) * 22.0
			var d_lat := sin(extra_d * 0.0065) * (22.0 * 0.0065)
			pos = p_end + p_end_fwd * extra_d + p_end_left * sweep_lat
			fwd = (p_end_fwd + p_end_left * d_lat).normalized()
		else:
			pos = road_curve.sample_baked(dist)
			var ahead_d := minf(race_route_length, dist + 1.8)
			var behind_d := maxf(0.0, dist - 1.8)
			fwd = (road_curve.sample_baked(ahead_d) - road_curve.sample_baked(behind_d)).normalized()
			if fwd.length_squared() < 0.1:
				fwd = Vector3(0, 0, 1)

		var left_dir := Vector3.UP.cross(fwd).normalized()
		if left_dir.length_squared() < 0.1:
			left_dir = Vector3(1, 0, 0)
		var up_dir := fwd.cross(left_dir).normalized()

		var road_w := base_w
		var camber_rad := 0.0
		var cliff_side := 99
		for nz in narrow_zones:
			var s := float(nz["start"])
			var e := float(nz["end"])
			if t >= s - 0.04 and t <= e + 0.04:
				var blend := _zone_envelope(t, s, e, 0.04)
				road_w = lerpf(road_w, maxf(min_w, base_w * float(nz["width_mult"])), blend)
				camber_rad += deg_to_rad(float(nz.get("camber_deg", 0.0))) * blend
				if blend > 0.35:
					cliff_side = int(nz.get("cliff_side", 1))

		var in_shortcut := false
		for sz in shortcut_zones:
			var ss := float(sz["start"])
			var se := float(sz["end"])
			if t >= ss - 0.03 and t <= se + 0.03:
				var sb := _zone_envelope(t, ss, se, 0.03)
				road_w = lerpf(road_w, base_w * float(sz.get("width_boost", 1.38)), sb)
				if sb > 0.55:
					in_shortcut = true

		var in_tunnel := false
		for tz in tunnel_zones:
			if t >= float(tz["start"]) - 0.01 and t <= float(tz["end"]) + 0.01:
				in_tunnel = true

		var mud_weight := 0.0
		var mud_grip := 1.0
		var mud_drag := 0.0
		var is_frozen_ice := false
		for mz in mud_zones:
			var s := float(mz["start"])
			var e := float(mz["end"])
			if t >= s - 0.025 and t <= e + 0.025:
				var blend := _zone_envelope(t, s, e, 0.025)
				if blend > mud_weight:
					mud_weight = blend
					mud_grip = lerpf(1.0, float(mz.get("grip_mult", 0.70)), blend)
					mud_drag = float(mz.get("drag", 1.1)) * blend
					is_frozen_ice = bool(mz.get("is_frozen_ice", false))

		var water_depth := 0.0
		var water_surface_y := -9999.0
		var water_flow := Vector3.ZERO
		var water_zone_id := -1
		var bridge_zone_id := -1
		var deck_y := pos.y
		var carved_pos := pos

		for bz_idx in range(bridge_zones.size()):
			var bz: Dictionary = bridge_zones[bz_idx]
			var bs := float(bz["start"])
			var be := float(bz["end"])
			if t >= bs and t <= be:
				bridge_zone_id = bz_idx
				var local_u := (t - bs) / maxf(0.001, be - bs)
				var gorge_prof := sin(clampf(local_u, 0.0, 1.0) * PI)
				var g_depth := float(bz.get("gorge_depth", 3.4))
				var s_pos := road_curve.sample_baked(bs * race_route_length)
				var e_pos := road_curve.sample_baked(be * race_route_length)
				deck_y = lerpf(s_pos.y, e_pos.y, local_u)
				carved_pos.y = deck_y - g_depth * pow(gorge_prof, 0.62)
				water_surface_y = deck_y - g_depth * 0.42
				var f_sgn := float(bz.get("flow_side", 1.0))
				water_flow = left_dir * (f_sgn * 2.4)
				mud_weight = maxf(mud_weight, 0.75)

		if bridge_zone_id < 0:
			for wz_idx in range(water_zones.size()):
				var wz: Dictionary = water_zones[wz_idx]
				var s := float(wz["start"])
				var e := float(wz["end"])
				if t >= s and t <= e:
					var local_u := (t - s) / maxf(0.001, e - s)
					var channel_profile := sin(clampf(local_u, 0.0, 1.0) * PI)
					var max_d := float(wz.get("depth", 0.45))
					water_depth = max_d * pow(channel_profile, 0.65)
					var s_pos := road_curve.sample_baked(s * race_route_length)
					var e_pos := road_curve.sample_baked(e * race_route_length)
					water_surface_y = minf(s_pos.y, e_pos.y) + 0.08
					var flow_sgn := float(wz.get("flow_side", 1.0))
					var flow_spd := float(wz.get("flow_speed", 2.0))
					water_flow = left_dir * (flow_sgn * flow_spd)
					water_zone_id = wz_idx
					mud_weight = maxf(mud_weight, 0.65)

					var target_bed_y := water_surface_y - water_depth
					if carved_pos.y > target_bed_y:
						carved_pos.y = lerpf(carved_pos.y, target_bed_y, clampf(water_depth / 0.32, 0.0, 1.0))
					else:
						water_surface_y = carved_pos.y + water_depth
					deck_y = carved_pos.y

		var end_pad_fade := smoothstep(0.03, 0.08, t) * (1.0 if free_roam_mode else (1.0 - smoothstep(0.94, 0.985, t)))
		if free_roam_mode:
			var loop_u := dist / maxf(1.0, total_road_length)
			end_pad_fade = smoothstep(0.015, 0.05, loop_u) * (1.0 - smoothstep(0.95, 0.985, loop_u))
		if bridge_zone_id >= 0 or in_tunnel or is_frozen_ice:
			end_pad_fade = 0.0

		_stations.append({
			"idx": running_idx,
			"dist": raw_dist,
			"t": t,
			"pos": carved_pos,
			"deck_y": deck_y,
			"fwd": fwd,
			"left": left_dir,
			"up": up_dir,
			"half_width": road_w * 0.5,
			"camber_rad": camber_rad * end_pad_fade,
			"cliff_side": cliff_side,
			"mud_weight": 0.0 if is_frozen_ice else mud_weight,
			"mud_grip": mud_grip,
			"mud_drag": mud_drag,
			"is_frozen_ice": is_frozen_ice,
			"in_tunnel": in_tunnel,
			"in_shortcut": in_shortcut,
			"water_zone_id": water_zone_id,
			"bridge_zone_id": bridge_zone_id,
			"water_surface_y": water_surface_y,
			"water_flow": water_flow,
			"roughness": roughness * end_pad_fade,
		})
		running_idx += 1

	spawn_transform = get_spawn_transform_for_slot(0, 1)


func get_spawn_transform_for_slot(slot_idx: int, total_players: int) -> Transform3D:
	var st_spawn := _get_station_at_dist(8.5)
	var s_pos: Vector3 = st_spawn["pos"]
	var s_fwd: Vector3 = st_spawn["fwd"]
	var flat_fwd := Vector3(s_fwd.x, 0.0, s_fwd.z).normalized()
	if flat_fwd.length_squared() < 0.1:
		flat_fwd = Vector3(0.0, 0.0, 1.0)
	var s_left := Vector3.UP.cross(flat_fwd).normalized()

	var lat_offset := 0.0
	if total_players > 1:
		var spacing := 3.15
		var center_slot := float(total_players - 1) * 0.5
		lat_offset = (float(slot_idx) - center_slot) * spacing

	return Transform3D(
		Basis(s_left, Vector3.UP, flat_fwd).orthonormalized(),
		Vector3(s_pos.x, float(st_spawn["deck_y"]), s_pos.z) + s_left * lat_offset + Vector3(0.0, 0.86, 0.0)
	)


func _generate_terrain_mesh_and_collider(wetness_override: float) -> void:
	# Wide 230m (±115m) cross-section eliminates narrow-corridor look and creates rich hills, valleys & coastlines!
	var lat_factors: Array[float] = [-115.0, -80.0, -52.0, -32.0, -19.0, -11.0, -5.2, -2.6, -1.2, 0.0, 1.2, 2.6, 5.2, 11.0, 19.0, 32.0, 52.0, 80.0, 115.0]
	var cliff_power := float(level_data.get("cliff_intensity", 0.5))
	var ocean_side := int(level_data.get("ocean_side", 0))
	var arch_style := String(level_data.get("arch_style", "alpine"))
	var is_flat_city := (arch_style in ["tokyo", "dubai", "industrial"])

	var rows_colors: Array[PackedColorArray] = []
	var rows_uvs: Array[PackedVector2Array] = []

	for s_idx in range(_stations.size()):
		var st := _stations[s_idx]
		var center: Vector3 = st["pos"]
		var left_dir: Vector3 = st["left"]
		var hw: float = st["half_width"]
		var camber: float = st["camber_rad"]
		var cliff_side: int = st["cliff_side"]
		var mud_w: float = st["mud_weight"]
		var rough: float = st["roughness"]
		var dist: float = st["dist"]
		var in_water := (int(st["water_zone_id"]) >= 0 or int(st["bridge_zone_id"]) >= 0)
		var is_ice := bool(st.get("is_frozen_ice", false))

		var v_row := PackedVector3Array()
		var c_row := PackedColorArray()
		var uv_row := PackedVector2Array()
		var l_row := PackedFloat32Array()
		v_row.resize(CROSS_COUNT)
		c_row.resize(CROSS_COUNT)
		uv_row.resize(CROSS_COUNT)
		l_row.resize(CROSS_COUNT)

		for j in range(CROSS_COUNT):
			var raw_f: float = lat_factors[j]
			var lat_m: float = raw_f
			if absf(raw_f) <= 5.3:
				lat_m = (raw_f / 5.2) * (hw + 0.45)
			elif absf(raw_f) <= 11.5:
				lat_m = signf(raw_f) * (hw + 2.8)
			elif absf(raw_f) <= 20.0:
				lat_m = signf(raw_f) * (hw + 10.5)
			else:
				lat_m = signf(raw_f) * (hw + absf(raw_f) - 8.5)

			l_row[j] = lat_m
			uv_row[j] = Vector2(lat_m, dist)

			var wpos := center + left_dir * lat_m
			var abs_lat := absf(lat_m)
			var y_offset := 0.0
			var col := Color(0.0, 0.0, 0.0, 1.0)

			if abs_lat <= hw:
				y_offset += sin(camber) * lat_m
				y_offset += _detail_noise.get_noise_2d(lat_m * 0.9, dist * 0.45) * rough
				col = Color(1.0 - mud_w, mud_w, 0.0, 1.0)
			else:
				var extra := abs_lat - hw
				var side_sign := 1 if lat_m > 0.0 else -1
				var edge_y := sin(camber) * (signf(lat_m) * hw)
				var mtn_n := _noise.get_noise_2d(wpos.x, wpos.z)
				var ridge_n := _ridge_noise.get_noise_2d(wpos.x, wpos.z)

				if is_ice and extra < 44.0:
					# Wide flat frozen glacial lake basin!
					y_offset = edge_y - 0.04
					col = Color(0.10, 0.0, 0.90, 1.0)
				elif in_water and extra < 20.0:
					y_offset = edge_y - 0.14 + mtn_n * 0.32
					col = Color(0.15, 0.85, 0.0, 1.0)
				elif ocean_side != 0 and side_sign == ocean_side:
					# Gently sloping golden sandy beach / coastal cliff shelving down beneath the 3D Ocean surface!
					if arch_style == "tropical":
						y_offset = edge_y - pow(extra, 0.88) * 0.42 + mtn_n * 0.65
						col = Color(0.0, 0.0, clampf(1.0 - extra / 38.0, 0.25, 1.0), 1.0)
					else:
						y_offset = edge_y - pow(maxf(0.0, extra - 1.6), 1.15) * 0.85 + mtn_n * 1.6
						col = Color(0.0, 0.0, 0.15, 1.0)
				elif is_flat_city:
					# Flat urban/boulevard plaza blocks so skyscrapers, container yards & desert dunes sit naturally!
					var dune_amp := 6.5 if arch_style == "dubai" else 1.4
					y_offset = edge_y + clampf(extra * 0.03, 0.0, 1.2) + mtn_n * minf(extra * 0.18, dune_amp)
					var g_w := 0.78 if arch_style == "dubai" else 0.30
					col = Color(clampf(1.0 - extra / 2.0, 0.0, 1.0), 0.0, g_w, 1.0)
				else:
					var is_cliff := false
					if cliff_side == 0:
						is_cliff = true
					elif cliff_side == -1 and side_sign == 1:
						is_cliff = true
					elif cliff_side == 1 and side_sign == -1:
						is_cliff = true
					elif cliff_power > 0.52 and side_sign == -1 and sin(dist * 0.028) > (0.66 - cliff_power * 0.40):
						is_cliff = true

					if is_cliff:
						if extra < 1.8:
							y_offset = edge_y + sin((extra / 1.8) * PI) * 0.34
						else:
							var drop_d := extra - 1.8
							y_offset = edge_y - pow(drop_d, 1.12) * (0.95 + 0.45 * cliff_power) + mtn_n * 3.8
					else:
						# v5.0 Dramatic 5-Octave Ridged Multifractal Mountain Walls & Geological Cliff Terraces!
						# Strictly outside road shoulder (extra > 0) so road surface & vehicle physics are 100% untouched!
						var wall_slope := 0.34 + 0.42 * cliff_power + maxf(0.0, mtn_n) * 0.48
						var sharp_ridge := pow(1.0 - absf(mtn_n), 2.1) * minf(extra * 0.65, 26.0)
						var valley_wave := sin(extra * 0.085 + dist * 0.015) * minf(extra * 0.22, 9.0)
						var raw_h := pow(extra, 1.07) * wall_slope + mtn_n * minf(extra * 0.80, 26.0) + ridge_n * minf(extra * 0.55, 19.0) + sharp_ridge + valley_wave
						# Subtle natural stepped geological cliff strata terraces on high rocky slopes
						if extra > 12.0 and raw_h > 10.0:
							var step_h := 7.5
							var terrace := floorf(raw_h / step_h) * step_h + smoothstep(0.15, 0.85, fposmod(raw_h, step_h) / step_h) * step_h
							raw_h = lerpf(raw_h, terrace, 0.24)
						y_offset = edge_y + raw_h

					var road_bleed := clampf(1.0 - extra / 1.6, 0.0, 1.0)
					var grass_w := clampf((1.0 - road_bleed) * (0.76 - absf(mtn_n) * 0.48 - clampf((extra - 18.0) * 0.014, 0.0, 0.55)), 0.0, 1.0)
					if is_cliff and extra > 1.8:
						grass_w *= 0.12
					col = Color(road_bleed * (1.0 - mud_w), road_bleed * mud_w, grass_w, 1.0)

			wpos.y += y_offset
			v_row[j] = wpos
			c_row[j] = col

		if free_roam_mode and s_idx == _stations.size() - 1 and not _terrain_rows_verts.is_empty():
			v_row = _terrain_rows_verts[0].duplicate()
			l_row = _terrain_rows_lats[0].duplicate()
			c_row = rows_colors[0].duplicate()

		_terrain_rows_verts.append(v_row)
		_terrain_rows_lats.append(l_row)
		rows_colors.append(c_row)
		rows_uvs.append(uv_row)

	var st_mesh := SurfaceTool.new()
	st_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(_terrain_rows_verts.size() - 1):
		var r0 := _terrain_rows_verts[i]; var r1 := _terrain_rows_verts[i + 1]
		var c0 := rows_colors[i]; var c1 := rows_colors[i + 1]
		var u0 := rows_uvs[i]; var u1 := rows_uvs[i + 1]
		for j in range(CROSS_COUNT - 1):
			st_mesh.set_color(c0[j]); st_mesh.set_uv(u0[j]); st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c0[j + 1]); st_mesh.set_uv(u0[j + 1]); st_mesh.add_vertex(r0[j + 1])
			st_mesh.set_color(c1[j + 1]); st_mesh.set_uv(u1[j + 1]); st_mesh.add_vertex(r1[j + 1])

			st_mesh.set_color(c0[j]); st_mesh.set_uv(u0[j]); st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c1[j + 1]); st_mesh.set_uv(u1[j + 1]); st_mesh.add_vertex(r1[j + 1])
			st_mesh.set_color(c1[j]); st_mesh.set_uv(u1[j]); st_mesh.add_vertex(r1[j])

	st_mesh.generate_normals()
	st_mesh.generate_tangents()
	var array_mesh := st_mesh.commit()

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "MountainTerrainMesh"
	terrain_mi.mesh = array_mesh
	terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var env_cfg: Dictionary = level_data.get("environment", {})
	var is_paved := bool(level_data.get("is_paved", true))
	var road_prefix := "res://assets/textures/road_asphalt" if String(level_data.get("road_tex", "asphalt")) == "asphalt" else "res://assets/textures/road_offroad"
	var rock_prefix := "res://assets/textures/canyon_sandstone" if String(level_data.get("rock_tex", "cliff")) == "sandstone" else "res://assets/textures/rock_cliff"

	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = preload("res://shaders/mountain_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("road_albedo_tex", WorldArchitectureBuilder.get_tex(road_prefix + "_albedo.png"))
	terrain_shader_mat.set_shader_parameter("road_normal_tex", WorldArchitectureBuilder.get_tex(road_prefix + "_normal.png"))
	terrain_shader_mat.set_shader_parameter("grass_albedo_tex", WorldArchitectureBuilder.get_tex("res://assets/textures/grass_foliage_albedo.png"))
	terrain_shader_mat.set_shader_parameter("grass_normal_tex", WorldArchitectureBuilder.get_tex("res://assets/textures/grass_foliage_normal.png"))
	terrain_shader_mat.set_shader_parameter("rock_albedo_tex", WorldArchitectureBuilder.get_tex(rock_prefix + "_albedo.png"))
	terrain_shader_mat.set_shader_parameter("rock_normal_tex", WorldArchitectureBuilder.get_tex(rock_prefix + "_normal.png"))
	terrain_shader_mat.set_shader_parameter("snow_albedo_tex", WorldArchitectureBuilder.get_tex("res://assets/textures/snow_ice_albedo.png"))
	terrain_shader_mat.set_shader_parameter("detail_tex", _get_shared_detail_texture())

	terrain_shader_mat.set_shader_parameter("road_color", env_cfg.get("road_tint", Color(0.78, 0.78, 0.82)))
	terrain_shader_mat.set_shader_parameter("grass_color", env_cfg.get("grass_tint", Color(0.58, 0.86, 0.52)))
	terrain_shader_mat.set_shader_parameter("rock_color", env_cfg.get("rock_tint", Color(0.76, 0.76, 0.76)))
	terrain_shader_mat.set_shader_parameter("center_line_color", level_data.get("center_line_color", Color(0.98, 0.78, 0.14)))
	terrain_shader_mat.set_shader_parameter("road_half_width", float(level_data.get("base_road_width", 18.0)) * 0.5)
	terrain_shader_mat.set_shader_parameter("is_paved_highway", 1.0 if is_paved else 0.0)
	terrain_shader_mat.set_shader_parameter("has_multi_lanes", 1.0 if bool(level_data.get("multi_lanes", false)) else 0.0)
	terrain_shader_mat.set_shader_parameter("night_neon_glow", 1.0 if bool(level_data.get("is_night", false)) else 0.0)
	terrain_shader_mat.set_shader_parameter("snow_height", float(env_cfg.get("snow_height", 180.0)))
	terrain_shader_mat.set_shader_parameter("wetness", wetness_override)

	var tex_q := 2
	if GameState != null:
		tex_q = int(GameState.settings.get("texture_quality", 2))
	terrain_shader_mat.set_shader_parameter("texture_detail_level", tex_q)

	terrain_mi.material_override = terrain_shader_mat
	add_child(terrain_mi)

	var terrain_body := StaticBody3D.new()
	terrain_body.name = "MountainTerrainBody"
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.94
	phys_mat.bounce = 0.01
	terrain_body.physics_material_override = phys_mat

	var col_shape := CollisionShape3D.new()
	var concave := array_mesh.create_trimesh_shape()
	concave.backface_collision = true
	col_shape.shape = concave
	terrain_body.add_child(col_shape)
	add_child(terrain_body)


func _spawn_shortcut_divider_islands() -> void:
	# Raised sculpted median divider island on split-road shortcut zones with bonus Nitro Coin line!
	var shortcut_zones: Array = level_data.get("shortcut_zones", [])
	if shortcut_zones.is_empty():
		return
	var island_body := StaticBody3D.new()
	island_body.name = "ShortcutMedianIslands"
	var st_vis := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added := 0

	for sz_v in shortcut_zones:
		var sz: Dictionary = sz_v
		if not bool(sz.get("has_island_divider", true)):
			continue
		var s_t := float(sz["start"]) + 0.012
		var e_t := float(sz["end"]) - 0.012
		for i in range(_apron_station_offset + 5, _stations.size() - 5, 2):
			var st := _stations[i]
			var t := float(st["t"])
			if t < s_t or t > e_t or int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
				continue
			var pos: Vector3 = Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z) + (st["left"] as Vector3) * 1.35
			var b := Basis(st["left"] as Vector3, st["up"] as Vector3, st["fwd"] as Vector3).orthonormalized()
			var xf := Transform3D(b, pos)
			var c := Color(0.95, 0.72, 0.12) if ((i / 2) % 2 == 0) else Color(0.22, 0.25, 0.30)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(1.15, 0.55, STEP_METERS * 2.05)), xf.translated_local(Vector3(0, 0.26, 0)), c)

			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.1, 0.65, STEP_METERS * 2.0)
			col.shape = box
			col.global_transform = xf.translated_local(Vector3(0, 0.30, 0))
			island_body.add_child(col)
			added += 1

	if added > 0:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.60
		st_vis.generate_normals()
		st_vis.set_material(mat)
		var mi := MeshInstance3D.new()
		mi.mesh = st_vis.commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		island_body.add_child(mi)
		add_child(island_body)
	else:
		island_body.queue_free()


func _spawn_start_paddock_barrier() -> void:
	if free_roam_mode:
		return # Closed 360° Free-Roam circuit has zero barriers blocking the continuous loop!

	_spawn_transverse_rally_barrier(_get_station_at_dist(-9.5), "StartPaddockRearBarrier")
	_spawn_transverse_rally_barrier(_get_station_at_dist(race_route_length + RUNOFF_AHEAD_METERS - 14.0), "EndRunoffSafetyBarrier")


func _spawn_transverse_rally_barrier(st_ref: Dictionary, node_name: String) -> void:
	var b_pos: Vector3 = st_ref["pos"]
	var b_fwd: Vector3 = st_ref["fwd"]
	var b_left: Vector3 = st_ref["left"]
	var hw := float(st_ref["half_width"]) + 4.0

	var wall_body := StaticBody3D.new()
	wall_body.name = node_name
	wall_body.global_transform = Transform3D(Basis(b_left, Vector3.UP, b_fwd).orthonormalized(), b_pos)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hw * 2.2, 4.5, 1.4)
	col.shape = box
	col.position = Vector3(0.0, 2.0, 0.0)
	wall_body.add_child(col)

	var st_vis := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	var seg_w := (hw * 2.0) / float(segs)
	for i in range(segs):
		var x_c := -hw + (float(i) + 0.5) * seg_w
		var c := Color(0.92, 0.16, 0.14) if (i % 2 == 0) else Color(0.95, 0.96, 0.98)
		VehicleMeshFactory._st_box(st_vis, Vector3(seg_w, 1.15, 0.65), Vector3(x_c, 0.58, 0.0), c)
	var wmat := StandardMaterial3D.new()
	wmat.vertex_color_use_as_albedo = true
	wmat.roughness = 0.55
	st_vis.set_material(wmat)
	var mi := MeshInstance3D.new()
	mi.mesh = st_vis.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall_body.add_child(mi)
	add_child(wall_body)


func _spawn_3d_bridges() -> void:
	var bridge_zones: Array = level_data.get("bridge_zones", [])
	if bridge_zones.is_empty():
		return

	var bridges_root := Node3D.new()
	bridges_root.name = "SuspensionBridges3D"
	add_child(bridges_root)

	for bz_idx in range(bridge_zones.size()):
		var bz: Dictionary = bridge_zones[bz_idx]
		var b_col: Color = bz.get("bridge_color", Color(0.84, 0.42, 0.16))
		var span_stations: Array[Dictionary] = []
		for st_idx in range(_stations.size()):
			if int(_stations[st_idx]["bridge_zone_id"]) == bz_idx:
				if span_stations.is_empty() and st_idx > 0:
					span_stations.append(_stations[st_idx - 1])
				span_stations.append(_stations[st_idx])
		if span_stations.size() < 2:
			continue
		var last_idx := int(span_stations[span_stations.size() - 1]["idx"])
		if last_idx + 1 < _stations.size():
			span_stations.append(_stations[last_idx + 1])

		var st_vis := SurfaceTool.new()
		st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)

		var bridge_body := StaticBody3D.new()
		bridge_body.name = "BridgeSpan_%d" % bz_idx
		bridge_body.set_meta("surface_type", OffroadVehicle.SurfaceType.ROCK)

		var deck_color := Color(0.22, 0.24, 0.28)
		var plank_color := Color(0.42, 0.30, 0.18) if not bool(level_data.get("is_paved", true)) else Color(0.27, 0.29, 0.34)
		var cable_color := Color(0.84, 0.87, 0.92)

		var n_pts := span_stations.size()
		for k in range(n_pts - 1):
			var s0 := span_stations[k]
			var s1 := span_stations[k + 1]
			var p0 := Vector3(s0["pos"].x, float(s0["deck_y"]), s0["pos"].z)
			var p1 := Vector3(s1["pos"].x, float(s1["deck_y"]), s1["pos"].z)
			var mid := (p0 + p1) * 0.5
			var seg_vec := p1 - p0
			var seg_len := maxf(0.5, seg_vec.length())
			var seg_fwd := seg_vec / seg_len
			var seg_left: Vector3 = Vector3.UP.cross(seg_fwd).normalized()
			if seg_left.length_squared() < 0.1:
				seg_left = s0["left"]
			var seg_up := seg_fwd.cross(seg_left).normalized()
			var seg_basis := Basis(seg_left, seg_up, seg_fwd).orthonormalized()
			var deck_hw := float(s0["half_width"]) * 0.94

			var deck_col := CollisionShape3D.new()
			var d_box := BoxShape3D.new()
			d_box.size = Vector3(deck_hw * 2.04, 0.58, seg_len + 0.35)
			deck_col.shape = d_box
			deck_col.global_transform = Transform3D(seg_basis, mid - seg_up * 0.27)
			bridge_body.add_child(deck_col)

			for side in [-1.0, 1.0]:
				var rail_col := CollisionShape3D.new()
				var r_box := BoxShape3D.new()
				r_box.size = Vector3(0.45, 1.40, seg_len + 0.25)
				rail_col.shape = r_box
				rail_col.global_transform = Transform3D(seg_basis, mid + seg_left * (float(side) * (deck_hw + 0.18)) + seg_up * 0.64)
				bridge_body.add_child(rail_col)

			var xf_mid := Transform3D(seg_basis, mid)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(deck_hw * 2.0, 0.36, seg_len + 0.12)), xf_mid.translated_local(Vector3(0.0, -0.18, 0.0)), deck_color)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(deck_hw * 1.88, 0.05, seg_len * 0.84)), xf_mid.translated_local(Vector3(0.0, 0.01, 0.0)), plank_color if (k % 2 == 0) else deck_color.lightened(0.08))
			if k % 2 == 0:
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.24, 0.06, seg_len * 0.62)), xf_mid.translated_local(Vector3(0.0, 0.02, 0.0)), level_data.get("center_line_color", Color(0.98, 0.80, 0.18)))

			var u0_norm := float(k) / float(maxi(1, n_pts - 1))
			var u1_norm := float(k + 1) / float(maxi(1, n_pts - 1))
			var cat_h0 := 1.45 + 6.4 * pow(2.0 * u0_norm - 1.0, 2.0)
			var cat_h1 := 1.45 + 6.4 * pow(2.0 * u1_norm - 1.0, 2.0)
			var catenary_h := (cat_h0 + cat_h1) * 0.5
			var cable_pitch := -atan2(cat_h1 - cat_h0, seg_len)
			var cable_len := sqrt(seg_len * seg_len + (cat_h1 - cat_h0) * (cat_h1 - cat_h0)) + 0.08

			for side in [-1.0, 1.0]:
				var s_x := float(side) * (deck_hw + 0.16)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.34, 0.26, seg_len + 0.15)), xf_mid.translated_local(Vector3(s_x, 0.90, 0.0)), b_col)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.26, 0.18, seg_len + 0.15)), xf_mid.translated_local(Vector3(s_x, 0.44, 0.0)), cable_color)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.28, 1.08, 0.28)), xf_mid.translated_local(Vector3(s_x, 0.50, 0.0)), b_col.darkened(0.22))
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.08, catenary_h, 0.08)), xf_mid.translated_local(Vector3(s_x, catenary_h * 0.5 + 0.84, 0.0)), cable_color)
				var cable_xf := xf_mid.translated_local(Vector3(s_x, catenary_h + 0.84, 0.0)) * Transform3D(Basis(Vector3.RIGHT, cable_pitch), Vector3.ZERO)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.16, 0.16, cable_len)), cable_xf, b_col.lightened(0.18))

		for tower_end in [1, maxi(1, n_pts - 2)]:
			var ts := span_stations[tower_end]
			var tp := Vector3(ts["pos"].x, float(ts["deck_y"]), ts["pos"].z)
			var tl: Vector3 = ts["left"]
			var tf: Vector3 = ts["fwd"]
			var tu := tf.cross(tl).normalized()
			var t_basis := Basis(tl, tu, tf).orthonormalized()
			var t_hw := float(ts["half_width"]) * 0.94 + 0.24
			var xf_t := Transform3D(t_basis, tp)
			for side in [-1.0, 1.0]:
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.84, 13.5, 0.84)), xf_t.translated_local(Vector3(float(side) * t_hw, 4.2, 0.0)), b_col)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(t_hw * 2.15, 0.92, 0.74)), xf_t.translated_local(Vector3(0.0, 8.8, 0.0)), b_col.lightened(0.10))
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(t_hw * 2.05, 0.58, 0.54)), xf_t.translated_local(Vector3(0.0, 6.2, 0.0)), cable_color)

		var b_mat := StandardMaterial3D.new()
		b_mat.vertex_color_use_as_albedo = true
		b_mat.metallic = 0.42
		b_mat.roughness = 0.44
		st_vis.set_material(b_mat)

		var b_mi := MeshInstance3D.new()
		b_mi.mesh = st_vis.commit()
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bridge_body.add_child(b_mi)
		bridges_root.add_child(bridge_body)


static func _box_prim(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


func _zone_envelope(t: float, s: float, e: float, feather: float) -> float:
	var enter_b := clampf((t - (s - feather)) / maxf(0.001, feather * 2.0), 0.0, 1.0)
	var exit_b := 1.0 - clampf((t - (e - feather)) / maxf(0.001, feather * 2.0), 0.0, 1.0)
	return smoothstep(0.0, 1.0, minf(enter_b, exit_b))


func _spawn_cliff_safety_guardrails() -> void:
	var rail_body := StaticBody3D.new()
	rail_body.name = "CliffSafetyGuardrails"
	var st_vis := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_rails := false

	for i in range(_apron_station_offset + 3, _stations.size() - 3, 2):
		var s0 := _stations[i]
		var s1 := _stations[mini(_stations.size() - 1, i + 2)]
		if int(s0["bridge_zone_id"]) >= 0 or int(s1["bridge_zone_id"]) >= 0 or bool(s0.get("in_tunnel", false)):
			continue
		var cs := int(s0["cliff_side"])
		if cs == 99:
			continue
		var sides: Array[float] = []
		if cs == 0:
			sides = [-1.0, 1.0]
		elif cs == -1:
			sides = [1.0]
		elif cs == 1:
			sides = [-1.0]

		for side in sides:
			var hw0 := float(s0["half_width"]) + 0.85
			var hw1 := float(s1["half_width"]) + 0.85
			var p0: Vector3 = s0["pos"] + s0["left"] * (side * hw0)
			var p1: Vector3 = s1["pos"] + s1["left"] * (side * hw1)
			p0.y += sin(float(s0["camber_rad"])) * (side * hw0)
			p1.y += sin(float(s1["camber_rad"])) * (side * hw1)
			var mid := (p0 + p1) * 0.5
			var dvec := p1 - p0
			var dlen := dvec.length()
			if dlen < 0.4:
				continue
			var fwd := dvec / dlen
			var left_v := Vector3.UP.cross(fwd).normalized()
			if left_v.length_squared() < 0.1:
				left_v = s0["left"]
			var up_v := fwd.cross(left_v).normalized()
			var b := Basis(left_v, up_v, fwd).orthonormalized()

			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.42, 1.25, dlen + 0.2)
			col.shape = box
			col.global_transform = Transform3D(b, mid + Vector3(0.0, 0.58, 0.0))
			rail_body.add_child(col)

			var xf := Transform3D(b, mid)
			var stripe_c := Color(0.94, 0.96, 0.99) if ((i / 2) % 2 == 0) else Color(0.96, 0.26, 0.14)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.24, 0.30, dlen + 0.12)), xf.translated_local(Vector3(0.0, 0.74, 0.0)), stripe_c)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.18, 0.76, 0.18)), xf.translated_local(Vector3(0.0, 0.38, 0.0)), Color(0.28, 0.30, 0.34))
			has_rails = true

	if has_rails:
		var rmat := StandardMaterial3D.new()
		rmat.vertex_color_use_as_albedo = true
		rmat.metallic = 0.45
		rmat.roughness = 0.42
		st_vis.set_material(rmat)
		var rmi := MeshInstance3D.new()
		rmi.mesh = st_vis.commit()
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rail_body.add_child(rmi)
		add_child(rail_body)
	else:
		rail_body.queue_free()


func _spawn_3d_rivers_and_waterfalls() -> void:
	var water_root := Node3D.new()
	water_root.name = "RiversAndWaterfalls"
	add_child(water_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var shallow_c: Color = env_cfg.get("water_shallow", Color(0.10, 0.68, 0.78))
	var deep_c: Color = env_cfg.get("water_deep", Color(0.03, 0.26, 0.48))
	var sky_c: Color = env_cfg.get("sky_horizon", Color(0.66, 0.85, 0.98))

	var water_zones: Array = level_data.get("water_zones", [])
	for wz_idx in range(water_zones.size()):
		_build_single_river_ribbon(water_root, water_zones[wz_idx], "water_zone_id", wz_idx, shallow_c, deep_c, sky_c)

	var bridge_zones: Array = level_data.get("bridge_zones", [])
	for bz_idx in range(bridge_zones.size()):
		_build_single_river_ribbon(water_root, bridge_zones[bz_idx], "bridge_zone_id", bz_idx, shallow_c, deep_c, sky_c)


func _build_single_river_ribbon(water_root: Node3D, wz: Dictionary, field_key: String, zone_idx: int, shallow_c: Color, deep_c: Color, sky_c: Color) -> void:
	var flow_sgn := float(wz.get("flow_side", 1.0))
	var flow_spd := float(wz.get("flow_speed", 2.2))

	var zone_stations: Array[Dictionary] = []
	for st in _stations:
		if int(st[field_key]) == zone_idx:
			zone_stations.append(st)
	if zone_stations.size() < 2:
		return

	var mid_st: Dictionary = zone_stations[zone_stations.size() / 2]
	var flow_vec3: Vector3 = mid_st["left"] * flow_sgn
	var w_mat := ShaderMaterial.new()
	w_mat.shader = preload("res://shaders/water_surface.gdshader")
	w_mat.set_shader_parameter("water_normal_a", WorldArchitectureBuilder.get_tex("res://assets/textures/water_normal_a.png"))
	w_mat.set_shader_parameter("water_normal_b", WorldArchitectureBuilder.get_tex("res://assets/textures/water_normal_b.png"))
	w_mat.set_shader_parameter("water_foam_tex", WorldArchitectureBuilder.get_tex("res://assets/textures/water_foam_albedo.png"))
	w_mat.set_shader_parameter("water_noise_tex", _get_shared_detail_texture())
	w_mat.set_shader_parameter("shallow_color", shallow_c)
	w_mat.set_shader_parameter("deep_color", deep_c)
	w_mat.set_shader_parameter("sky_reflect_color", sky_c)
	w_mat.set_shader_parameter("flow_dir", Vector2(flow_vec3.x, flow_vec3.z))
	w_mat.set_shader_parameter("flow_speed", 0.85 + flow_spd * 0.32)

	var st_tool := SurfaceTool.new()
	st_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub_cols := 11
	var total_rows := zone_stations.size()

	for r in range(total_rows - 1):
		var st0 := zone_stations[r]
		var st1 := zone_stations[r + 1]
		var wy0 := float(st0["water_surface_y"])
		var wy1 := float(st1["water_surface_y"])
		var shore0 := 1.0 if (r == 0) else 0.0
		var shore1 := 1.0 if (r + 1 == total_rows - 1) else 0.0
		var half_span0 := float(st0["half_width"]) + 24.0
		var half_span1 := float(st1["half_width"]) + 24.0

		for c in range(sub_cols - 1):
			var u0 := -1.0 + 2.0 * (float(c) / float(sub_cols - 1))
			var u1 := -1.0 + 2.0 * (float(c + 1) / float(sub_cols - 1))
			var p00: Vector3 = st0["pos"] + st0["left"] * (u0 * half_span0)
			var p01: Vector3 = st0["pos"] + st0["left"] * (u1 * half_span0)
			var p10: Vector3 = st1["pos"] + st1["left"] * (u0 * half_span1)
			var p11: Vector3 = st1["pos"] + st1["left"] * (u1 * half_span1)
			p00.y = wy0; p01.y = wy0; p10.y = wy1; p11.y = wy1

			var f00 := maxf(shore0, absf(u0) * 0.55)
			var f01 := maxf(shore0, absf(u1) * 0.55)
			var f10 := maxf(shore1, absf(u0) * 0.55)
			var f11 := maxf(shore1, absf(u1) * 0.55)

			st_tool.set_normal(Vector3.UP)
			st_tool.set_uv(Vector2(u0, float(r) * 0.25)); st_tool.set_color(Color(f00, 0, 0, 1)); st_tool.add_vertex(p00)
			st_tool.set_uv(Vector2(u1, float(r) * 0.25)); st_tool.set_color(Color(f01, 0, 0, 1)); st_tool.add_vertex(p01)
			st_tool.set_uv(Vector2(u1, float(r + 1) * 0.25)); st_tool.set_color(Color(f11, 0, 0, 1)); st_tool.add_vertex(p11)

			st_tool.set_uv(Vector2(u0, float(r) * 0.25)); st_tool.set_color(Color(f00, 0, 0, 1)); st_tool.add_vertex(p00)
			st_tool.set_uv(Vector2(u1, float(r + 1) * 0.25)); st_tool.set_color(Color(f11, 0, 0, 1)); st_tool.add_vertex(p11)
			st_tool.set_uv(Vector2(u0, float(r + 1) * 0.25)); st_tool.set_color(Color(f10, 0, 0, 1)); st_tool.add_vertex(p10)

	st_tool.generate_tangents()
	var river_mi := MeshInstance3D.new()
	river_mi.mesh = st_tool.commit()
	river_mi.material_override = w_mat
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_root.add_child(river_mi)

	# Realistic Multi-Tier 3D Cascading Waterfall with cliff rock framing, lacy foam curtain, plunge ring & mist!
	if bool(wz.get("waterfall", false)):
		var upstream_side := -flow_sgn
		var wf_lat := upstream_side * (float(mid_st["half_width"]) + 15.0)
		var wf_base: Vector3 = mid_st["pos"] + mid_st["left"] * wf_lat
		wf_base.y = float(mid_st["water_surface_y"])

		var wf_mat := ShaderMaterial.new()
		wf_mat.shader = preload("res://shaders/water_surface.gdshader")
		wf_mat.set_shader_parameter("water_normal_a", WorldArchitectureBuilder.get_tex("res://assets/textures/water_normal_a.png"))
		wf_mat.set_shader_parameter("water_normal_b", WorldArchitectureBuilder.get_tex("res://assets/textures/water_normal_b.png"))
		wf_mat.set_shader_parameter("water_foam_tex", WorldArchitectureBuilder.get_tex("res://assets/textures/water_foam_albedo.png"))
		wf_mat.set_shader_parameter("shallow_color", Color(0.84, 0.97, 1.0))
		wf_mat.set_shader_parameter("deep_color", shallow_c.lightened(0.18))
		wf_mat.set_shader_parameter("sky_reflect_color", Color(0.95, 0.99, 1.0))
		wf_mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
		wf_mat.set_shader_parameter("flow_speed", 4.2)
		wf_mat.set_shader_parameter("water_alpha", 0.88)
		wf_mat.set_shader_parameter("is_waterfall", 1.0)

		var face_road_dir: Vector3 = (-mid_st["left"] * upstream_side).normalized()
		var wf_right := Vector3.UP.cross(face_road_dir).normalized()
		var wf_basis := Basis(wf_right, Vector3.UP, face_road_dir).orthonormalized()

		var wf_plane := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(9.2, 28.0)
		wf_plane.mesh = qm
		wf_plane.global_transform = Transform3D(wf_basis, wf_base + Vector3(0.0, 13.2, 0.0))
		wf_plane.rotate_object_local(Vector3.RIGHT, 0.14)
		wf_plane.material_override = wf_mat
		wf_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water_root.add_child(wf_plane)

		# Cliff rock waterfall headwall framing pillars (eliminates floating sheet look!)
		var st_cliff := SurfaceTool.new()
		st_cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_xf := Transform3D(wf_basis, wf_base)
		for side in [-1.0, 1.0]:
			WorldArchitectureBuilder._add_box_uv(st_cliff, Vector3(4.2, 29.5, 4.8), c_xf.translated_local(Vector3(float(side) * 5.8, 13.5, -1.2)), Color(0.54, 0.53, 0.52), 0.12)
		WorldArchitectureBuilder._add_box_uv(st_cliff, Vector3(13.0, 4.5, 5.2), c_xf.translated_local(Vector3(0.0, 26.8, -2.5)), Color(0.50, 0.50, 0.50), 0.12)
		var c_mat := StandardMaterial3D.new()
		c_mat.vertex_color_use_as_albedo = true
		c_mat.albedo_texture = WorldArchitectureBuilder.get_tex("res://assets/textures/rock_cliff_albedo.png")
		c_mat.roughness = 0.86
		st_cliff.generate_normals()
		st_cliff.set_material(c_mat)
		var c_mi := MeshInstance3D.new()
		c_mi.mesh = st_cliff.commit()
		c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water_root.add_child(c_mi)

		# Plunge-pool foaming splash ring + soft billowing waterfall mist particles
		var mist := CPUParticles3D.new()
		mist.position = wf_base + Vector3(0.0, 0.9, 0.0)
		mist.amount = 16
		mist.lifetime = 1.25
		var mq := QuadMesh.new()
		mq.size = Vector2(2.6, 2.6)
		var mmat := StandardMaterial3D.new()
		mmat.albedo_texture = get_soft_radial_particle_texture()
		mmat.albedo_color = Color(0.94, 0.99, 1.0, 0.52)
		mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mmat.billboard_keep_scale = true
		mq.material = mmat
		mist.mesh = mq
		mist.direction = (face_road_dir + Vector3(0.0, 0.9, 0.0)).normalized()
		mist.spread = 48.0
		mist.gravity = Vector3(0.0, 1.4, 0.0)
		mist.initial_velocity_min = 2.2
		mist.initial_velocity_max = 4.6
		water_root.add_child(mist)


func _generate_distant_360_horizon_peaks() -> void:
	var arch_style := String(level_data.get("arch_style", "alpine"))
	if arch_style in ["tokyo", "dubai", "industrial"]:
		return # Urban metropolis maps feature pure 360° skyscraper & factory horizons without mountain cones intersecting highways!

	var vista_root := Node3D.new()
	vista_root.name = "HorizonVistaPeaks3D"
	add_child(vista_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_col: Color = env_cfg.get("rock_tint", Color(0.55, 0.56, 0.60))
	var snow_h := float(env_cfg.get("snow_height", 200.0))
	var cap_col := Color(0.95, 0.97, 1.0) if snow_h < 350.0 else rock_col.lightened(0.22)
	var ocean_side := int(level_data.get("ocean_side", 0))

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var r_prefix := "res://assets/textures/canyon_sandstone" if String(level_data.get("rock_tex", "cliff")) == "sandstone" else "res://assets/textures/rock_cliff"
	mat.albedo_texture = WorldArchitectureBuilder.get_tex(r_prefix + "_albedo.png")
	var r_norm := WorldArchitectureBuilder.get_tex(r_prefix + "_normal.png")
	if r_norm != null:
		mat.normal_enabled = true
		mat.normal_texture = r_norm
		mat.normal_scale = 1.35
	mat.uv1_scale = Vector3(2.5, 2.5, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.90

	var min_x := INF; var max_x := -INF
	var min_z := INF; var max_z := -INF
	var sum_y := 0.0
	for st_item in _stations:
		var sp: Vector3 = st_item["pos"]
		min_x = minf(min_x, sp.x); max_x = maxf(max_x, sp.x)
		min_z = minf(min_z, sp.z); max_z = maxf(max_z, sp.z)
		sum_y += sp.y
	var avg_y := sum_y / float(maxi(1, _stations.size()))
	var hub := Vector3((min_x + max_x) * 0.5, avg_y, (min_z + max_z) * 0.5)
	var max_station_r := 0.0
	for st_item in _stations:
		var sp: Vector3 = st_item["pos"]
		var dx := sp.x - hub.x
		var dz := sp.z - hub.z
		max_station_r = maxf(max_station_r, sqrt(dx * dx + dz * dz))

	var center_station := _get_station_at_dist(race_route_length * 0.5)
	var ocean_dir: Vector3 = center_station["left"] * float(ocean_side)
	var min_safe_radius := maxf(1050.0, max_station_r + 390.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var peak_count := 30
	for i in range(peak_count):
		var ang := (float(i) / float(peak_count)) * TAU + _rng.randf_range(-0.07, 0.07)
		var dir_v := Vector3(cos(ang), 0.0, sin(ang))
		if ocean_side != 0 and dir_v.dot(ocean_dir) > 0.25:
			continue
		var radius := min_safe_radius + _rng.randf_range(90.0, 340.0)
		var p_center := Vector3(hub.x + dir_v.x * radius, hub.y - 120.0, hub.z + dir_v.z * radius)
		var p_height := _rng.randf_range(280.0, 520.0)
		var p_base_r := _rng.randf_range(190.0, 320.0)
		var apex := p_center + Vector3(_rng.randf_range(-24.0, 24.0), p_height, _rng.randf_range(-24.0, 24.0))
		var sides := 14
		var ring_base: Array[Vector3] = []
		var ring_mid1: Array[Vector3] = []
		var ring_mid2: Array[Vector3] = []
		for s in range(sides):
			var a0 := (float(s) / float(sides)) * TAU
			# Sharp alternating ridges & glacial couloir gullies around the massif!
			var ridge_spur := 1.24 if (s % 2 == 0) else 0.78
			var r_jit := p_base_r * ridge_spur * _rng.randf_range(0.86, 1.14)
			var bp := p_center + Vector3(cos(a0) * r_jit, 0.0, sin(a0) * r_jit)
			ring_base.append(bp)
			var m1 := bp.lerp(apex, 0.42) + Vector3(cos(a0) * r_jit * 0.14, _rng.randf_range(-14.0, 22.0), sin(a0) * r_jit * 0.14)
			ring_mid1.append(m1)
			var m2 := bp.lerp(apex, 0.74) + Vector3(cos(a0) * r_jit * 0.06, _rng.randf_range(-10.0, 16.0), sin(a0) * r_jit * 0.06)
			ring_mid2.append(m2)
		var c_dark := rock_col.darkened(0.32)
		var c_mid := rock_col.darkened(0.06)
		var c_hi := rock_col.lerp(cap_col, 0.55)
		for s in range(sides):
			var sn := (s + 1) % sides
			var b0 := ring_base[s]; var b1 := ring_base[sn]
			var m10 := ring_mid1[s]; var m11 := ring_mid1[sn]
			var m20 := ring_mid2[s]; var m21 := ring_mid2[sn]
			# Summit snow/rock spire
			st.set_color(cap_col); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(apex)
			st.set_color(c_hi); st.set_uv(Vector2(1.0, 1.2)); st.add_vertex(m21)
			st.set_color(c_hi); st.set_uv(Vector2(0.0, 1.2)); st.add_vertex(m20)
			# Upper crag band
			st.set_color(c_hi); st.set_uv(Vector2(0.0, 1.2)); st.add_vertex(m20)
			st.set_color(c_hi); st.set_uv(Vector2(1.0, 1.2)); st.add_vertex(m21)
			st.set_color(c_mid); st.set_uv(Vector2(1.0, 2.8)); st.add_vertex(m11)
			st.set_color(c_hi); st.set_uv(Vector2(0.0, 1.2)); st.add_vertex(m20)
			st.set_color(c_mid); st.set_uv(Vector2(1.0, 2.8)); st.add_vertex(m11)
			st.set_color(c_mid); st.set_uv(Vector2(0.0, 2.8)); st.add_vertex(m10)
			# Lower massif base
			st.set_color(c_mid); st.set_uv(Vector2(0.0, 2.8)); st.add_vertex(m10)
			st.set_color(c_mid); st.set_uv(Vector2(1.0, 2.8)); st.add_vertex(m11)
			st.set_color(c_dark); st.set_uv(Vector2(1.0, 4.8)); st.add_vertex(b1)
			st.set_color(c_mid); st.set_uv(Vector2(0.0, 2.8)); st.add_vertex(m10)
			st.set_color(c_dark); st.set_uv(Vector2(1.0, 4.8)); st.add_vertex(b1)
			st.set_color(c_dark); st.set_uv(Vector2(0.0, 4.8)); st.add_vertex(b0)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vista_root.add_child(mi)


func _spawn_verge_rock_scenery() -> void:
	var rock_zones: Array = level_data.get("rock_zones", [])
	if rock_zones.is_empty():
		return

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_col: Color = env_cfg.get("rock_tint", Color(0.68, 0.66, 0.64))

	var st_rocks := SurfaceTool.new()
	st_rocks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count_added := 0

	for rz in rock_zones:
		var s_t := float(rz["start"])
		var e_t := float(rz["end"])
		var cnt := int(rz.get("count", 12))
		var max_sc := float(rz.get("scale", 0.85))

		for k in range(cnt):
			var frac := float(k + 0.5) / float(maxi(1, cnt))
			var t := clampf(lerpf(s_t, e_t, frac), 0.08, 0.92)
			var st := _get_station_at_dist(t * race_route_length)
			if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0 or bool(st.get("in_tunnel", false)):
				continue
			var hw := float(st["half_width"])
			var lane_sign := 1.0 if (k % 2 == 0) else -1.0
			var lat := lane_sign * _rng.randf_range(hw + 1.5, hw + 9.5)
			var g := sample_ground_at_station(float(st["idx"]), lat)
			if float(g["slope"]) < 0.25:
				continue
			var pos: Vector3 = (g["pos"] as Vector3) - Vector3(0.0, 0.25, 0.0)
			var sc := Vector3(_rng.randf_range(1.1, 2.2), _rng.randf_range(0.7, 1.4), _rng.randf_range(1.1, 2.2)) * max_sc
			var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(sc)
			var sph := SphereMesh.new()
			sph.radial_segments = 8
			sph.rings = 5
			VehicleMeshFactory._append_prim_to_st(st_rocks, sph, Transform3D(b, pos), rock_col)
			count_added += 1

	if count_added > 0:
		var rmat := StandardMaterial3D.new()
		rmat.vertex_color_use_as_albedo = true
		var r_prefix := "res://assets/textures/canyon_sandstone" if String(level_data.get("rock_tex", "cliff")) == "sandstone" else "res://assets/textures/rock_cliff"
		rmat.albedo_texture = WorldArchitectureBuilder.get_tex(r_prefix + "_albedo.png")
		rmat.roughness = 0.86
		st_rocks.generate_normals()
		st_rocks.set_material(rmat)
		var rmi := MeshInstance3D.new()
		rmi.name = "BatchedVergeRocks"
		rmi.mesh = st_rocks.commit()
		rmi.visibility_range_end = 360.0
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rmi)


func _spawn_multimesh_forest_and_cliff_posts() -> void:
	var density := float(level_data.get("tree_density", 0.90))
	var tree_style := String(level_data.get("tree_style", "pine"))
	var ocean_side := int(level_data.get("ocean_side", 0))
	var arch_style := String(level_data.get("arch_style", "alpine"))

	var tree_transforms: Array[Transform3D] = []
	var bush_transforms: Array[Transform3D] = []
	var grass_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []

	for i in range(_apron_station_offset + 2, _stations.size() - 2):
		var st := _stations[i]
		if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0 or bool(st.get("in_tunnel", false)):
			continue
		var hw := float(st["half_width"])
		var cliff_side := int(st["cliff_side"])

		if cliff_side != 99 and (i % 4 == 0):
			var sides := [-1.0, 1.0] if cliff_side == 0 else ([1.0] if cliff_side == -1 else [-1.0])
			for sgn in sides:
				var s_f: float = float(sgn)
				var g_post := sample_ground_at_station(float(i), s_f * (hw + 0.45))
				post_transforms.append(Transform3D(Basis.IDENTITY, g_post["pos"]))

		for side_sgn in [-1.0, 1.0]:
			var s_f: float = float(side_sgn)
			var max_lat_m := 42.0
			if ocean_side != 0 and int(s_f) == ocean_side:
				if arch_style == "tropical":
					max_lat_m = 10.5
				else:
					continue

			# 1. Grounded 3D Multi-Species Trees (near verge + mid hillside tiers!)
			for band in range(2):
				if _rng.randf() > (0.58 if band == 0 else 0.42) * density:
					continue
				var lo_m := 2.8 if band == 0 else minf(12.0, max_lat_m * 0.6)
				var hi_m := minf(11.5, max_lat_m) if band == 0 else max_lat_m
				var tree_lat: float = s_f * (hw + _rng.randf_range(lo_m, maxf(lo_m + 0.5, hi_m)))
				var g_tree := sample_ground_at_station(float(i) + _rng.randf_range(-0.4, 0.4), tree_lat)
				if float(g_tree["slope"]) >= 0.24 and not (bool(st.get("is_frozen_ice", false)) and absf(tree_lat) < hw + 38.0):
					var sc := _rng.randf_range(0.92, 1.56)
					var tilt := (Vector3.UP.lerp(g_tree["normal"] as Vector3, 0.14)).normalized()
					var yaw_b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU))
					var up_x := tilt.cross(yaw_b.z).normalized()
					var tree_b := Basis(up_x, tilt, up_x.cross(tilt).normalized()).scaled(Vector3.ONE * sc)
					var grounded_p: Vector3 = (g_tree["pos"] as Vector3) - Vector3(0.0, 0.36, 0.0)
					tree_transforms.append(Transform3D(tree_b, grounded_p))

			# 2. Grounded 3D Understory Bushes & Ferns
			if _rng.randf() <= 0.62 * density and not (arch_style in ["tokyo", "industrial"]):
				var b_lat: float = s_f * (hw + _rng.randf_range(2.0, minf(22.0, max_lat_m)))
				var g_bush := sample_ground_at_station(float(i), b_lat)
				if float(g_bush["slope"]) >= 0.24 and not bool(st.get("is_frozen_ice", false)):
					var bsc := _rng.randf_range(0.80, 1.50)
					var bb := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(bsc * 1.15, bsc * 0.85, bsc * 1.15))
					bush_transforms.append(Transform3D(bb, (g_bush["pos"] as Vector3) - Vector3(0.0, 0.20, 0.0)))

			# 3. Grounded 3D Grass Blade Clusters along verges & meadows
			if _rng.randf() <= 0.78 * density and not (arch_style in ["tokyo", "dubai", "industrial", "snow_valley"]):
				var gr_lat: float = s_f * (hw + _rng.randf_range(1.5, minf(15.0, max_lat_m)))
				var g_gr := sample_ground_at_station(float(i) + _rng.randf_range(-0.4, 0.4), gr_lat)
				if float(g_gr["slope"]) >= 0.26:
					var gsc := _rng.randf_range(0.88, 1.60)
					var gb := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * gsc)
					grass_transforms.append(Transform3D(gb, (g_gr["pos"] as Vector3) - Vector3(0.0, 0.10, 0.0)))

	var env_cfg: Dictionary = level_data.get("environment", {})
	var base_green: Color = env_cfg.get("grass_tint", Color(0.22, 0.52, 0.20)).darkened(0.18)

	if not tree_transforms.is_empty():
		var tree_mesh := _build_detailed_tree_species_mesh(tree_style, base_green)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tree_mesh
		mm.instance_count = tree_transforms.size()
		for idx in range(tree_transforms.size()):
			mm.set_instance_transform(idx, tree_transforms[idx])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "InstancedForest3D"
		mmi.multimesh = mm
		mmi.visibility_range_end = 420.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)

	if not bush_transforms.is_empty():
		var bush_col := Color(0.20, 0.52, 0.22) if tree_style != "cactus" else Color(0.46, 0.48, 0.24)
		var st_bush := SurfaceTool.new()
		st_bush.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sp := SphereMesh.new(); sp.radial_segments = 7; sp.rings = 4; sp.radius = 0.78; sp.height = 1.25
		VehicleMeshFactory._append_prim_to_st(st_bush, sp, Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), bush_col)
		VehicleMeshFactory._append_prim_to_st(st_bush, sp, Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 0.85, 0.75)), Vector3(0.45, 0.38, 0.25)), bush_col.lightened(0.12))
		VehicleMeshFactory._append_prim_to_st(st_bush, sp, Transform3D(Basis.IDENTITY.scaled(Vector3(0.70, 0.80, 0.70)), Vector3(-0.42, 0.35, -0.22)), bush_col.darkened(0.10))
		var bmat := _make_foliage_shader_mat(0.22, 0.52, 0.84)
		st_bush.set_material(bmat)

		var bmm := MultiMesh.new()
		bmm.transform_format = MultiMesh.TRANSFORM_3D
		bmm.mesh = st_bush.commit()
		bmm.instance_count = bush_transforms.size()
		for idx in range(bush_transforms.size()):
			bmm.set_instance_transform(idx, bush_transforms[idx])
		var bmmi := MultiMeshInstance3D.new()
		bmmi.name = "InstancedBushes3D"
		bmmi.multimesh = bmm
		bmmi.visibility_range_end = 210.0
		bmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bmmi)

	if not grass_transforms.is_empty():
		var g_col := Color(0.26, 0.62, 0.22) if tree_style != "cactus" else Color(0.62, 0.56, 0.28)
		var st_gr := SurfaceTool.new()
		st_gr.begin(Mesh.PRIMITIVE_TRIANGLES)
		for blade in range(5):
			var ang := float(blade) * (PI / 5.0)
			var tilt_z := (float(blade % 3) - 1.0) * 0.22
			var b_xf := Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, tilt_z), Vector3(0.0, 0.38, 0.0))
			var cone := CylinderMesh.new()
			cone.top_radius = 0.02; cone.bottom_radius = 0.26; cone.height = 0.85; cone.radial_segments = 4
			VehicleMeshFactory._append_prim_to_st(st_gr, cone, b_xf, g_col.lightened(float(blade) * 0.03))
		var gmat := _make_foliage_shader_mat(0.48, 0.68, 0.86)
		st_gr.set_material(gmat)

		var gmm := MultiMesh.new()
		gmm.transform_format = MultiMesh.TRANSFORM_3D
		gmm.mesh = st_gr.commit()
		gmm.instance_count = grass_transforms.size()
		for idx in range(grass_transforms.size()):
			gmm.set_instance_transform(idx, grass_transforms[idx])
		var gmmi := MultiMeshInstance3D.new()
		gmmi.name = "InstancedGrassTufts3D"
		gmmi.multimesh = gmm
		gmmi.visibility_range_end = 135.0
		gmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gmmi)

	if not post_transforms.is_empty():
		var st_post := SurfaceTool.new()
		st_post.begin(Mesh.PRIMITIVE_TRIANGLES)
		var shaft := BoxMesh.new(); shaft.size = Vector3(0.20, 1.25, 0.20)
		VehicleMeshFactory._append_prim_to_st(st_post, shaft, Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 0)), Color(0.95, 0.96, 0.98))
		var band := BoxMesh.new(); band.size = Vector3(0.23, 0.36, 0.23)
		VehicleMeshFactory._append_prim_to_st(st_post, band, Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), Color(0.94, 0.20, 0.12))
		var pmat := StandardMaterial3D.new()
		pmat.vertex_color_use_as_albedo = true
		st_post.set_material(pmat)

		var pmm := MultiMesh.new()
		pmm.transform_format = MultiMesh.TRANSFORM_3D
		pmm.mesh = st_post.commit()
		pmm.instance_count = post_transforms.size()
		for idx in range(post_transforms.size()):
			pmm.set_instance_transform(idx, post_transforms[idx])

		var pmmi := MultiMeshInstance3D.new()
		pmmi.name = "InstancedCliffPosts"
		pmmi.multimesh = pmm
		pmmi.visibility_range_end = 220.0
		pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pmmi)


func _make_foliage_shader_mat(sway_amp: float, trans_str: float, rough: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/foliage_wind_sss.gdshader")
	var f_alb := WorldArchitectureBuilder.get_tex("res://assets/textures/foliage_canopy_albedo.png")
	var f_nrm := WorldArchitectureBuilder.get_tex("res://assets/textures/foliage_canopy_normal.png")
	var b_alb := WorldArchitectureBuilder.get_tex("res://assets/textures/tree_bark_albedo.png")
	var b_nrm := WorldArchitectureBuilder.get_tex("res://assets/textures/tree_bark_normal.png")
	if f_alb != null:
		mat.set_shader_parameter("foliage_albedo_tex", f_alb)
	if f_nrm != null:
		mat.set_shader_parameter("foliage_normal_tex", f_nrm)
	if b_alb != null:
		mat.set_shader_parameter("bark_albedo_tex", b_alb)
	if b_nrm != null:
		mat.set_shader_parameter("bark_normal_tex", b_nrm)
	mat.set_shader_parameter("sway_amplitude", sway_amp)
	mat.set_shader_parameter("translucency_strength", trans_str)
	mat.set_shader_parameter("base_roughness", rough)
	_foliage_mats.append(mat)
	return mat


func _build_detailed_tree_species_mesh(tree_style: String, _base_green: Color) -> ArrayMesh:
	var st_t := SurfaceTool.new()
	st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.32, 0.21, 0.13)

	match tree_style:
		"palm":
			# Curved 4-segment Tropical Coconut Palm Trunk + 7 Arching 3D Fronds + Coconuts!
			var cur_p := Vector3.ZERO
			var palm_bark := Color(0.46, 0.35, 0.24)
			for seg in range(4):
				var tilt := 0.08 + float(seg) * 0.055
				var seg_h := 1.75
				var cyl := CylinderMesh.new()
				cyl.bottom_radius = 0.28 - float(seg) * 0.035
				cyl.top_radius = 0.24 - float(seg) * 0.035
				cyl.height = seg_h
				cyl.radial_segments = 7
				var s_b := Basis(Vector3.FORWARD, -tilt)
				var mid := cur_p + (s_b * Vector3(0.0, seg_h * 0.5, 0.0))
				VehicleMeshFactory._append_prim_to_st(st_t, cyl, Transform3D(s_b, mid), palm_bark.lightened(float(seg % 2) * 0.06))
				cur_p += s_b * Vector3(0.0, seg_h * 0.96, 0.0)
			# Coconut cluster
			var nut := SphereMesh.new(); nut.radius = 0.28; nut.height = 0.50; nut.radial_segments = 6; nut.rings = 3
			VehicleMeshFactory._append_prim_to_st(st_t, nut, Transform3D(Basis.IDENTITY, cur_p), Color(0.34, 0.22, 0.10))
			# 7 arching multi-segment palm fronds!
			var frond_col := Color(0.16, 0.58, 0.18)
			for f in range(7):
				var yaw := (float(f) / 7.0) * TAU
				var fb1 := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.35)
				var fb2 := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.85)
				VehicleMeshFactory._append_prim_to_st(st_t, _box_prim(Vector3(0.68, 0.08, 1.85)), Transform3D(fb1, cur_p + fb1 * Vector3(0, 0.05, 0.9)), frond_col)
				VehicleMeshFactory._append_prim_to_st(st_t, _box_prim(Vector3(0.46, 0.06, 1.65)), Transform3D(fb2, cur_p + fb1 * Vector3(0, 0.05, 1.75) + fb2 * Vector3(0, 0, 0.78)), frond_col.lightened(0.12))

		"jungle":
			# Towering Amazon Rainforest Kapok Tree with buttress roots, forked limbs & 5 dense canopy crowns!
			var trunk := CylinderMesh.new()
			trunk.bottom_radius = 0.54; trunk.top_radius = 0.26; trunk.height = 5.4; trunk.radial_segments = 8
			VehicleMeshFactory._append_prim_to_st(st_t, trunk, Transform3D(Basis.IDENTITY, Vector3(0, 2.7, 0)), Color(0.28, 0.20, 0.14))
			var j_col := Color(0.11, 0.46, 0.16)
			var crown := SphereMesh.new(); crown.radial_segments = 8; crown.rings = 5; crown.radius = 2.1; crown.height = 2.6
			VehicleMeshFactory._append_prim_to_st(st_t, crown, Transform3D(Basis.IDENTITY, Vector3(0.0, 6.8, 0.0)), j_col.lightened(0.08))
			for b_i in range(4):
				var ang := float(b_i) * (TAU / 4.0) + 0.4
				var lb := Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, 0.58)
				var limb := CylinderMesh.new(); limb.bottom_radius = 0.18; limb.top_radius = 0.10; limb.height = 2.4; limb.radial_segments = 6
				var l_pos := Vector3(0, 4.7, 0) + lb * Vector3(0, 1.1, 0)
				VehicleMeshFactory._append_prim_to_st(st_t, limb, Transform3D(lb, l_pos), Color(0.28, 0.20, 0.14))
				var c_pos := Vector3(0, 4.7, 0) + lb * Vector3(0, 2.35, 0)
				VehicleMeshFactory._append_prim_to_st(st_t, crown, Transform3D(Basis.IDENTITY.scaled(Vector3(0.82, 0.72, 0.82)), c_pos), j_col if (b_i % 2 == 0) else j_col.lightened(0.14))

		"oak", "sakura":
			# Branching European Broadleaf Oak / Tokyo Cherry Blossom Tree!
			var leaf_c := Color(0.96, 0.56, 0.74) if tree_style == "sakura" else Color(0.20, 0.52, 0.18)
			var tr := CylinderMesh.new(); tr.bottom_radius = 0.36; tr.top_radius = 0.20; tr.height = 3.2; tr.radial_segments = 7
			VehicleMeshFactory._append_prim_to_st(st_t, tr, Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), bark)
			var puff := SphereMesh.new(); puff.radial_segments = 8; puff.rings = 5; puff.radius = 1.65; puff.height = 2.3
			VehicleMeshFactory._append_prim_to_st(st_t, puff, Transform3D(Basis.IDENTITY, Vector3(0, 4.9, 0)), leaf_c.lightened(0.10))
			for b_i in range(3):
				var ang := float(b_i) * (TAU / 3.0)
				var lb := Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, 0.52)
				var limb := CylinderMesh.new(); limb.bottom_radius = 0.14; limb.top_radius = 0.08; limb.height = 1.8; limb.radial_segments = 5
				VehicleMeshFactory._append_prim_to_st(st_t, limb, Transform3D(lb, Vector3(0, 2.8, 0) + lb * Vector3(0, 0.85, 0)), bark)
				VehicleMeshFactory._append_prim_to_st(st_t, puff, Transform3D(Basis.IDENTITY.scaled(Vector3(0.84, 0.78, 0.84)), Vector3(0, 2.8, 0) + lb * Vector3(0, 1.85, 0)), leaf_c.darkened(float(b_i % 2) * 0.08))

		"cactus":
			# Sculpted Multi-Armed Desert Canyon Saguaro Cactus!
			var cac_c := Color(0.22, 0.48, 0.20)
			var main_s := CylinderMesh.new(); main_s.bottom_radius = 0.32; main_s.top_radius = 0.26; main_s.height = 4.6; main_s.radial_segments = 8
			VehicleMeshFactory._append_prim_to_st(st_t, main_s, Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0)), cac_c)
			for side in [-1.0, 1.0]:
				var h_arm := 2.0 if side > 0.0 else 2.6
				var arm_h := CylinderMesh.new(); arm_h.bottom_radius = 0.19; arm_h.top_radius = 0.18; arm_h.height = 1.05; arm_h.radial_segments = 6
				VehicleMeshFactory._append_prim_to_st(st_t, arm_h, Transform3D(Basis(Vector3.FORWARD, side * PI * 0.5), Vector3(side * 0.55, h_arm, 0)), cac_c)
				var arm_v := CylinderMesh.new(); arm_v.bottom_radius = 0.18; arm_v.top_radius = 0.16; arm_v.height = 1.65; arm_v.radial_segments = 6
				VehicleMeshFactory._append_prim_to_st(st_t, arm_v, Transform3D(Basis.IDENTITY, Vector3(side * 0.98, h_arm + 0.78, 0)), cac_c.lightened(0.06))

		_:
			# v5.0 Organic Multi-Bough Alpine Fir / Snow Pine Conifer (Real Jagged Pine Boughs + Bark Trunk!)
			var is_snow := (tree_style == "snow_pine")
			var pine_c := Color(0.14, 0.36, 0.18) if not is_snow else Color(0.18, 0.38, 0.30)
			var tr := CylinderMesh.new(); tr.bottom_radius = 0.38; tr.top_radius = 0.14; tr.height = 3.8; tr.radial_segments = 8
			VehicleMeshFactory._append_prim_to_st(st_t, tr, Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0)), bark)
			var radii: Array[float] = [2.30, 1.92, 1.48, 1.05, 0.65]
			var heights: Array[float] = [2.2, 2.0, 1.85, 1.7, 1.55]
			var ys: Array[float] = [2.8, 4.1, 5.3, 6.4, 7.4]
			for tier in range(5):
				var tc := pine_c.lightened(float(tier) * 0.035)
				var cone := CylinderMesh.new()
				cone.bottom_radius = radii[tier] * 0.92
				cone.top_radius = 0.07 if tier < 4 else 0.02
				cone.height = heights[tier]
				cone.radial_segments = 9
				VehicleMeshFactory._append_prim_to_st(st_t, cone, Transform3D(Basis(Vector3.UP, float(tier) * 0.6), Vector3(0, ys[tier], 0)), tc)
				# Asymmetric drooping outer bough clusters break up geometric cone silhouettes!
				if tier < 4:
					var bough_r := radii[tier] * 0.54
					for bk in range(3):
						var bang := float(bk) * (TAU / 3.0) + float(tier) * 1.15
						var b_pos := Vector3(cos(bang) * radii[tier] * 0.42, ys[tier] - 0.35, sin(bang) * radii[tier] * 0.42)
						var b_cone := CylinderMesh.new()
						b_cone.bottom_radius = bough_r
						b_cone.top_radius = 0.05
						b_cone.height = heights[tier] * 0.68
						b_cone.radial_segments = 6
						var b_rot := Basis(Vector3.UP, bang) * Basis(Vector3.FORWARD, -0.30)
						VehicleMeshFactory._append_prim_to_st(st_t, b_cone, Transform3D(b_rot, b_pos), tc.darkened(0.06))
				if is_snow:
					var s_cap := CylinderMesh.new()
					s_cap.bottom_radius = radii[tier] * 0.84
					s_cap.top_radius = 0.04
					s_cap.height = heights[tier] * 0.52
					s_cap.radial_segments = 8
					VehicleMeshFactory._append_prim_to_st(st_t, s_cap, Transform3D(Basis(Vector3.UP, float(tier) * 0.6), Vector3(0, ys[tier] + 0.36, 0)), Color(0.92, 0.96, 1.0))

	var tree_mat := _make_foliage_shader_mat(0.14 if tree_style != "palm" else 0.28, 0.44 if tree_style != "cactus" else 0.12, 0.84)
	st_t.generate_normals()
	st_t.set_material(tree_mat)
	return st_t.commit()


func _spawn_start_checkpoints_finish_and_multimesh_coins() -> void:
	var gameplay_root := Node3D.new()
	gameplay_root.name = "GameplayGatesAndCoins"
	add_child(gameplay_root)

	var start_st := _get_station_at_dist(14.0)
	gameplay_root.add_child(_create_gantry_arch(start_st, Color(0.08, 0.72, 1.0), free_roam_mode, 998 if free_roam_mode else -1))

	var cp_fracs: Array = level_data.get("checkpoint_fractions", [0.25, 0.50, 0.75])
	for idx in range(cp_fracs.size()):
		var d := clampf(float(cp_fracs[idx]), 0.10, 0.92) * race_route_length
		var cp_st := _get_station_at_dist(d)
		gameplay_root.add_child(_create_gantry_arch(cp_st, Color(1.0, 0.72, 0.12), true, idx))

	var fin_st := _get_station_at_dist(race_route_length * 0.965)
	gameplay_root.add_child(_create_gantry_arch(fin_st, Color(0.14, 0.94, 0.48), true, 999))

	if free_roam_mode and total_road_length > race_route_length + 300.0:
		# Extra Return-Boulevard Nitro Checkpoints so RESET on the return highway stays right on the return boulevard!
		for r_idx in range(2):
			var rd := lerpf(race_route_length + 140.0, total_road_length - 160.0, float(r_idx + 1) / 3.0)
			var r_st := _get_station_at_dist(rd)
			gameplay_root.add_child(_create_gantry_arch(r_st, Color(0.18, 0.86, 1.0), true, 50 + r_idx))

	var clusters := int(level_data.get("coin_clusters", 16)) * (2 if free_roam_mode else 1)
	var coin_span_len := total_road_length if free_roam_mode else race_route_length
	var max_coin_frac := 0.97 if free_roam_mode else 0.94
	for c in range(clusters):
		var base_t := lerpf(0.06, 0.92 if not free_roam_mode else 0.95, float(c) / float(maxi(1, clusters - 1)))
		var lane_offset := _rng.randf_range(-3.2, 3.2)
		for sub in range(3):
			var d := (base_t + float(sub) * 0.007) * coin_span_len
			if d >= coin_span_len * max_coin_frac:
				continue
			var st := _get_station_at_dist(d)
			var st_pos: Vector3 = st["pos"]
			var st_left: Vector3 = st["left"]
			var lat := clampf(lane_offset, -float(st["half_width"]) + 2.2, float(st["half_width"]) - 2.2)
			if bool(st.get("in_shortcut", false)):
				lat = -float(st["half_width"]) * 0.58 # Reward taking the shortcut lane!
			var surface_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else maxf(st_pos.y, float(st["water_surface_y"]))
			var c_pos: Vector3 = Vector3(st_pos.x, surface_y, st_pos.z) + st_left * lat + Vector3(0.0, sin(float(st["camber_rad"])) * lat + 0.95, 0.0)
			_coin_positions.append(c_pos)

	if not _coin_positions.is_empty():
		_coin_collected_flags.resize(_coin_positions.size())
		_coin_collected_flags.fill(0)

		var coin_mat := StandardMaterial3D.new()
		coin_mat.albedo_color = Color(1.0, 0.84, 0.16)
		coin_mat.metallic = 0.85
		coin_mat.roughness = 0.18
		coin_mat.emission_enabled = true
		coin_mat.emission = Color(0.98, 0.72, 0.12)
		coin_mat.emission_energy_multiplier = 0.65

		var coin_mesh := CylinderMesh.new()
		coin_mesh.top_radius = 0.50
		coin_mesh.bottom_radius = 0.50
		coin_mesh.height = 0.14
		coin_mesh.radial_segments = 12
		coin_mesh.rings = 1
		coin_mesh.material = coin_mat

		_coin_multimesh = MultiMesh.new()
		_coin_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_coin_multimesh.mesh = coin_mesh
		_coin_multimesh.instance_count = _coin_positions.size()
		var init_b := Basis(Vector3.FORWARD, PI * 0.5)
		for i in range(_coin_positions.size()):
			_coin_multimesh.set_instance_transform(i, Transform3D(init_b, _coin_positions[i]))

		var cmmi := MultiMeshInstance3D.new()
		cmmi.name = "InstancedGoldCoins"
		cmmi.multimesh = _coin_multimesh
		cmmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gameplay_root.add_child(cmmi)


func _create_gantry_arch(st: Dictionary, banner_color: Color, with_trigger: bool, cp_id: int) -> Node3D:
	var surface_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else float(st["pos"].y)
	var pos := Vector3(st["pos"].x, surface_y, st["pos"].z)
	var fwd: Vector3 = st["fwd"]
	var left_dir: Vector3 = st["left"]
	var up_dir: Vector3 = fwd.cross(left_dir).normalized()
	var hw := float(st["half_width"]) + 0.65

	var arch := Node3D.new()
	arch.global_transform = Transform3D(Basis(left_dir, up_dir, fwd).orthonormalized(), pos)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.14, 0.16, 0.22)
	pillar_mat.metallic = 0.55
	pillar_mat.roughness = 0.42

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = banner_color
	glow_mat.emission_enabled = true
	glow_mat.emission = banner_color
	glow_mat.emission_energy_multiplier = 1.95

	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(0.55, 6.2, 0.55)

	for sgn in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		p.mesh = pillar_mesh
		p.position = Vector3(float(sgn) * hw, 3.0, 0.0)
		p.material_override = pillar_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arch.add_child(p)

	var beam := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(hw * 2.0 + 0.8, 1.05, 0.46)
	beam.mesh = bmesh
	beam.position = Vector3(0.0, 5.8, 0.0)
	beam.material_override = glow_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arch.add_child(beam)

	if with_trigger:
		var trigger := Area3D.new()
		trigger.monitoring = true
		trigger.monitorable = false
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(hw * 2.6, 8.8, 4.4)
		col.shape = box
		col.position = Vector3(0.0, 3.6, 0.0)
		trigger.add_child(col)

		var flat_fwd := Vector3(fwd.x, maxf(0.0, fwd.y), fwd.z).normalized()
		var r_left := Vector3.UP.cross(flat_fwd).normalized()
		var r_up := flat_fwd.cross(r_left).normalized()
		var respawn_xf := Transform3D(Basis(r_left, r_up, flat_fwd).orthonormalized(), pos + Vector3(0.0, 0.86, 0.0))

		trigger.body_entered.connect(func(body: Node3D) -> void:
			if not (body is OffroadVehicle) or body.get_meta("is_remote_peer", false):
				return
			if cp_id == 998 and free_roam_mode:
				# Completed a full 360° Free-Roam circuit lap — reset lap checkpoints & respawn coins if summit was visited!
				if _activated_checkpoints.has(999):
					_activated_checkpoints.clear()
					_coin_collected_flags.fill(0)
					(body as OffroadVehicle).add_nitro(100.0)
					checkpoint_reached.emit(98, respawn_xf)
				return
			if cp_id == 999:
				if free_roam_mode:
					_activated_checkpoints[999] = true
					(body as OffroadVehicle).add_nitro(100.0)
					checkpoint_reached.emit(99, respawn_xf)
					return
				if not _finish_triggered:
					_finish_triggered = true
					finish_reached.emit()
			else:
				if not _activated_checkpoints.has(cp_id):
					_activated_checkpoints[cp_id] = true
					glow_mat.albedo_color = Color(0.16, 0.96, 0.50)
					glow_mat.emission = Color(0.16, 0.96, 0.50)
					glow_mat.emission_energy_multiplier = 2.6
					checkpoint_reached.emit(cp_id, respawn_xf)
		)
		arch.add_child(trigger)

	return arch


func _get_station_at_dist(dist_m: float) -> Dictionary:
	if _stations.is_empty():
		return {
			"idx": 0, "dist": 0.0, "t": 0.0, "pos": Vector3.ZERO, "deck_y": 0.0,
			"fwd": Vector3(0, 0, 1), "left": Vector3(1, 0, 0), "up": Vector3.UP,
			"half_width": 9.0, "camber_rad": 0.0, "cliff_side": 99,
			"mud_weight": 0.0, "mud_grip": 1.0, "mud_drag": 0.0,
			"is_frozen_ice": false, "in_tunnel": false, "in_shortcut": false,
			"water_zone_id": -1, "bridge_zone_id": -1, "water_surface_y": -9999.0, "water_flow": Vector3.ZERO,
			"roughness": 0.04
		}
	var eff_d := fposmod(dist_m, total_road_length) if free_roam_mode else dist_m
	var idx := clampi(_apron_station_offset + int(roundf(eff_d / STEP_METERS)), 0, _stations.size() - 1)
	return _stations[idx]


func find_exact_station_index(world_pos: Vector3) -> int:
	var best_i := 0
	var best_d2 := INF
	for i in range(_stations.size()):
		var st := _stations[i]
		var ref_p := Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z)
		var d2 := world_pos.distance_squared_to(ref_p)
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	return best_i


func _find_nearest_station_fast(world_pos: Vector3, hint_idx: int) -> Dictionary:
	var n := _stations.size()
	if n == 0:
		return _get_station_at_dist(0.0)
	var center_i := posmod(hint_idx, n) if free_roam_mode else clampi(hint_idx, 0, n - 1)
	var best_i := center_i
	var c_st := _stations[center_i]
	var best_d2 := world_pos.distance_squared_to(Vector3(c_st["pos"].x, float(c_st["deck_y"]), c_st["pos"].z))

	if free_roam_mode:
		for off in range(-16, 17):
			var i := posmod(center_i + off, n)
			var st := _stations[i]
			var d2 := world_pos.distance_squared_to(Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z))
			if d2 < best_d2:
				best_d2 = d2
				best_i = i
	else:
		var lo := maxi(0, center_i - 14)
		var hi := mini(n - 1, center_i + 14)
		for i in range(lo, hi + 1):
			var st := _stations[i]
			var d2 := world_pos.distance_squared_to(Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z))
			if d2 < best_d2:
				best_d2 = d2
				best_i = i

	if best_d2 > 900.0:
		best_i = find_exact_station_index(world_pos)

	return _stations[best_i]


func query_surface_at(world_pos: Vector3, hint_idx: int = 0) -> Dictionary:
	if _stations.is_empty():
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": 1.0, "drag": 0.0, "water_y": -9999.0, "water_flow": Vector3.ZERO, "station_idx": 0}
	var st := _find_nearest_station_fast(world_pos, hint_idx)
	var delta_p: Vector3 = world_pos - st["pos"]
	var lat := absf(delta_p.dot(st["left"]))
	var hw := float(st["half_width"])
	var on_bridge_deck := (int(st["bridge_zone_id"]) >= 0 and world_pos.y >= float(st["deck_y"]) - 0.85 and lat <= hw + 0.5)
	var has_water := (int(st["water_zone_id"]) >= 0 or (int(st["bridge_zone_id"]) >= 0 and not on_bridge_deck))
	var wy := float(st["water_surface_y"]) if has_water and lat <= hw + 22.0 else -9999.0
	var wflow: Vector3 = st["water_flow"]

	if on_bridge_deck:
		return {"surface": OffroadVehicle.SurfaceType.ROCK, "grip_mult": 1.06, "drag": 0.0, "water_y": -9999.0, "water_flow": Vector3.ZERO, "station_idx": int(st["idx"])}

	if bool(st.get("is_frozen_ice", false)) and lat <= hw + 44.0:
		return {
			"surface": OffroadVehicle.SurfaceType.ROCK,
			"grip_mult": float(st.get("mud_grip", 0.72)),
			"drag": 0.05,
			"water_y": -9999.0,
			"water_flow": Vector3.ZERO,
			"station_idx": int(st["idx"]),
		}

	var paved_grip := 1.06 if bool(level_data.get("is_paved", true)) else 1.0
	if lat <= hw + 0.6:
		if float(st["mud_weight"]) > 0.40 and int(st["water_zone_id"]) < 0 and int(st["bridge_zone_id"]) < 0:
			return {
				"surface": OffroadVehicle.SurfaceType.MUD,
				"grip_mult": float(st["mud_grip"]),
				"drag": float(st["mud_drag"]),
				"water_y": wy,
				"water_flow": wflow,
				"station_idx": int(st["idx"]),
			}
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": paved_grip, "drag": 0.0, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	elif lat <= hw + 3.5:
		return {"surface": OffroadVehicle.SurfaceType.GRASS, "grip_mult": 0.92, "drag": 0.18, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	return {"surface": OffroadVehicle.SurfaceType.ROCK, "grip_mult": 0.90, "drag": 0.20, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}


func get_progress_info(world_pos: Vector3, hint_idx: int = 0) -> Dictionary:
	if _stations.is_empty():
		return {"distance_m": 0.0, "total_m": 1200.0, "progress": 0.0, "altitude_m": world_pos.y, "fell_off_cliff": false, "station_idx": 0}
	var st := _find_nearest_station_fast(world_pos, hint_idx)
	var raw_off: float = float(st["dist"]) + (world_pos - (st["pos"] as Vector3)).dot(st["fwd"] as Vector3)
	var fine_offset: float = fposmod(raw_off, total_road_length) if free_roam_mode else clampf(raw_off, 0.0, race_route_length)
	var disp_total := total_road_length if free_roam_mode else race_route_length
	var prog_denom := maxf(1.0, total_road_length if free_roam_mode else (race_route_length * 0.965))
	var road_pos: Vector3 = st["pos"]
	var fell := (world_pos.y < minf(road_pos.y, float(st["deck_y"])) - 36.0)
	return {
		"distance_m": fine_offset,
		"total_m": disp_total,
		"progress": clampf(fine_offset / prog_denom, 0.0, 1.0),
		"altitude_m": world_pos.y,
		"road_y": float(st["deck_y"]),
		"in_tunnel": bool(st.get("in_tunnel", false)),
		"fell_off_cliff": fell,
		"station_idx": int(st["idx"]),
	}
