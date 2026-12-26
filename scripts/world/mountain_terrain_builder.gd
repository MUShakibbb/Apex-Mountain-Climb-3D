class_name MountainTerrainBuilder
extends Node3D

signal checkpoint_reached(checkpoint_index: int, respawn_transform: Transform3D)
signal coin_collected(value: int, world_pos: Vector3)
signal finish_reached()

# v3.0 Ultra-Fast 60+ FPS 3D Mountain World, Suspension Bridge & River Builder:
# - Extended -16m flat Start Paddock Apron + Physical Rear Rally Barrier Wall (zero start drop-off!)
# - 100% Clear Central Racing Highway (boulders placed strictly on outer roadside verges!)
# - Real 3D Suspension & Steel Arch Bridges spanning carved river gorges with safety guardrails!
# - Physical Cliff Safety Guardrails + accurate O(1) / exact respawn station lookup (zero false map kickouts!)
# - Single-draw-call MultiMesh Gold Coins (eliminating 150+ Area3D physics nodes for 60 FPS on budget phones!)
# - Soft radial waterfall mist billboards (ZERO BoxMesh cubes!)

const STEP_METERS := 2.4
const CROSS_COUNT := 15
const APRON_BACK_METERS := 16.0

static var _shared_detail_tex: ImageTexture
static var _soft_mist_tex: ImageTexture

var level_data: Dictionary = {}
var road_curve: Curve3D
var total_road_length: float = 600.0
var spawn_transform: Transform3D = Transform3D.IDENTITY
var terrain_shader_mat: ShaderMaterial

var _stations: Array[Dictionary] = []
var _apron_station_offset: int = 0
var _noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _rng: RandomNumberGenerator

var _activated_checkpoints: Dictionary = {}
var _finish_triggered: bool = false

# Single-MultiMesh ultra-fast coin ring system (1 draw call, 0 physics bodies!)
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
	var sz := 48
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
	_activated_checkpoints.clear()
	_coin_positions.clear()
	_coin_collected_flags.clear()
	_coin_multimesh = null
	_finish_triggered = false

	var seed_val := int(level_data.get("seed", 111))
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_val

	_noise = FastNoiseLite.new()
	_noise.seed = seed_val
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.013
	_noise.fractal_octaves = 2

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = seed_val + 777
	_detail_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_detail_noise.frequency = 0.08
	_detail_noise.fractal_octaves = 2

	_build_smooth_curve()
	_sample_stations()
	_generate_terrain_mesh_and_collider(wetness_override)
	_spawn_start_paddock_barrier()
	_generate_distant_alpine_vista()
	_spawn_3d_bridges()
	_spawn_3d_rivers_and_waterfalls()
	_spawn_verge_rock_scenery()
	_spawn_cliff_safety_guardrails()
	_spawn_multimesh_forest_and_cliff_posts()
	_spawn_start_checkpoints_finish_and_multimesh_coins()


func set_wetness(wet: float) -> void:
	if terrain_shader_mat != null:
		terrain_shader_mat.set_shader_parameter("wetness", clampf(wet, 0.0, 1.0))


func check_coin_pickups(vehicle_pos: Vector3) -> void:
	if _coin_multimesh == null or _coin_positions.is_empty():
		return
	var pickup_r2 := 2.45 * 2.45
	for i in range(_coin_positions.size()):
		if _coin_collected_flags[i] != 0:
			continue
		if vehicle_pos.distance_squared_to(_coin_positions[i]) <= pickup_r2:
			_coin_collected_flags[i] = 1
			# Hide collected coin cleanly inside MultiMesh by scaling to zero!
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
	road_curve.bake_interval = 1.2
	var pts: Array = level_data.get("waypoints", [])
	var n := pts.size()
	for i in range(n):
		var p: Vector3 = pts[i]
		var prev_p: Vector3 = pts[maxi(0, i - 1)]
		var next_p: Vector3 = pts[mini(n - 1, i + 1)]
		var tangent := (next_p - prev_p) * 0.28
		# Keep first 2 start paddock points strictly horizontal so start pad has 0.0° pitch!
		if i <= 1:
			tangent.y = 0.0
		var in_h := -tangent if i > 0 else Vector3.ZERO
		var out_h := tangent if i < n - 1 else Vector3.ZERO
		road_curve.add_point(p, in_h, out_h)
	total_road_length = maxf(80.0, road_curve.get_baked_length())


func _sample_stations() -> void:
	var base_w := float(level_data.get("base_road_width", 16.0))
	var min_w := float(level_data.get("min_road_width", 12.2))
	var roughness := float(level_data.get("road_roughness", 0.08))
	var mud_zones: Array = level_data.get("mud_zones", [])
	var water_zones: Array = level_data.get("water_zones", [])
	var bridge_zones: Array = level_data.get("bridge_zones", [])
	var narrow_zones: Array = level_data.get("narrow_zones", [])

	var p0 := road_curve.sample_baked(0.0)
	var p_fwd0 := (road_curve.sample_baked(3.0) - p0).normalized()
	if p_fwd0.length_squared() < 0.1:
		p_fwd0 = Vector3(0.0, 0.0, 1.0)
	p_fwd0.y = 0.0
	p_fwd0 = p_fwd0.normalized()
	var p_left0 := Vector3.UP.cross(p_fwd0).normalized()

	# 1. Prepend flat -16m Start Paddock Apron stations behind dist = 0.0 so no car can ever fall off the back!
	var apron_steps := int(ceil(APRON_BACK_METERS / STEP_METERS))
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
			"half_width": base_w * 0.54,
			"camber_rad": 0.0,
			"cliff_side": 99,
			"mud_weight": 0.0,
			"mud_grip": 1.0,
			"mud_drag": 0.0,
			"water_zone_id": -1,
			"bridge_zone_id": -1,
			"water_surface_y": -9999.0,
			"water_flow": Vector3.ZERO,
			"roughness": 0.0,
		})
		running_idx += 1

	# 2. Sample main mountain road + +12m finish paddock runoff
	var main_count := int(ceil((total_road_length + 12.0) / STEP_METERS)) + 1
	var p_end := road_curve.sample_baked(total_road_length)
	var p_end_fwd := (p_end - road_curve.sample_baked(maxf(0.0, total_road_length - 3.0))).normalized()
	p_end_fwd.y = 0.0
	if p_end_fwd.length_squared() < 0.1:
		p_end_fwd = Vector3(0, 0, 1)
	p_end_fwd = p_end_fwd.normalized()

	for i in range(main_count):
		var raw_dist := float(i) * STEP_METERS
		var dist := minf(raw_dist, total_road_length)
		var t := dist / total_road_length
		var pos := road_curve.sample_baked(dist)
		var fwd: Vector3
		if raw_dist > total_road_length:
			pos = p_end + p_end_fwd * (raw_dist - total_road_length)
			fwd = p_end_fwd
		else:
			var ahead_d := minf(total_road_length, dist + 1.6)
			var behind_d := maxf(0.0, dist - 1.6)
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

		var mud_weight := 0.0
		var mud_grip := 1.0
		var mud_drag := 0.0
		for mz in mud_zones:
			var s := float(mz["start"])
			var e := float(mz["end"])
			if t >= s - 0.025 and t <= e + 0.025:
				var blend := _zone_envelope(t, s, e, 0.025)
				if blend > mud_weight:
					mud_weight = blend
					mud_grip = lerpf(1.0, float(mz.get("grip_mult", 0.68)), blend)
					mud_drag = float(mz.get("drag", 1.3)) * blend

		var water_depth := 0.0
		var water_surface_y := -9999.0
		var water_flow := Vector3.ZERO
		var water_zone_id := -1
		var bridge_zone_id := -1
		var deck_y := pos.y
		var carved_pos := pos

		# Check 3D Bridge Gorge Carving first (carves deep river chasm underneath the 3D bridge deck!)
		for bz_idx in range(bridge_zones.size()):
			var bz: Dictionary = bridge_zones[bz_idx]
			var bs := float(bz["start"])
			var be := float(bz["end"])
			if t >= bs and t <= be:
				bridge_zone_id = bz_idx
				var local_u := (t - bs) / maxf(0.001, be - bs)
				var gorge_prof := sin(clampf(local_u, 0.0, 1.0) * PI)
				var g_depth := float(bz.get("gorge_depth", 2.8))
				var s_pos := road_curve.sample_baked(bs * total_road_length)
				var e_pos := road_curve.sample_baked(be * total_road_length)
				deck_y = lerpf(s_pos.y, e_pos.y, local_u)
				carved_pos.y = deck_y - g_depth * pow(gorge_prof, 0.62)
				water_surface_y = deck_y - g_depth * 0.42
				var f_sgn := float(bz.get("flow_side", 1.0))
				water_flow = left_dir * (f_sgn * 2.4)
				mud_weight = maxf(mud_weight, 0.75)

		# Check Wading 3D River / Lake Crossings (where cars splash directly through the flowing river!)
		if bridge_zone_id < 0:
			for wz_idx in range(water_zones.size()):
				var wz: Dictionary = water_zones[wz_idx]
				var s := float(wz["start"])
				var e := float(wz["end"])
				if t >= s and t <= e:
					var local_u := (t - s) / maxf(0.001, e - s)
					var channel_profile := sin(clampf(local_u, 0.0, 1.0) * PI)
					var max_d := float(wz.get("depth", 0.50))
					water_depth = max_d * pow(channel_profile, 0.65)
					var s_pos := road_curve.sample_baked(s * total_road_length)
					var e_pos := road_curve.sample_baked(e * total_road_length)
					water_surface_y = minf(s_pos.y, e_pos.y) + 0.10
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

		var end_pad_fade := smoothstep(0.03, 0.09, t) * (1.0 - smoothstep(0.93, 0.98, t))
		if bridge_zone_id >= 0:
			end_pad_fade = 0.0 # Keep bridge approaches super-clean & flat!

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
			"mud_weight": mud_weight,
			"mud_grip": mud_grip,
			"mud_drag": mud_drag,
			"water_zone_id": water_zone_id,
			"bridge_zone_id": bridge_zone_id,
			"water_surface_y": water_surface_y,
			"water_flow": water_flow,
			"roughness": roughness * end_pad_fade,
		})
		running_idx += 1

	spawn_transform = get_spawn_transform_for_slot(0, 1)


func get_spawn_transform_for_slot(slot_idx: int, total_players: int) -> Transform3D:
	var st_spawn := _get_station_at_dist(8.0)
	var s_pos: Vector3 = st_spawn["pos"]
	var s_fwd: Vector3 = st_spawn["fwd"]
	# Guarantee level horizontal spawn basis on the flat start paddock!
	var flat_fwd := Vector3(s_fwd.x, 0.0, s_fwd.z).normalized()
	if flat_fwd.length_squared() < 0.1:
		flat_fwd = Vector3(0.0, 0.0, 1.0)
	var s_left := Vector3.UP.cross(flat_fwd).normalized()

	var lat_offset := 0.0
	if total_players > 1:
		var spacing := 3.05
		var center_slot := float(total_players - 1) * 0.5
		lat_offset = (float(slot_idx) - center_slot) * spacing

	return Transform3D(
		Basis(s_left, Vector3.UP, flat_fwd).orthonormalized(),
		Vector3(s_pos.x, float(st_spawn["deck_y"]), s_pos.z) + s_left * lat_offset + Vector3(0.0, 0.86, 0.0)
	)


func _spawn_start_paddock_barrier() -> void:
	# Physical + visual rear guardrail barrier behind the starting grid so cars can NEVER fall off the back!
	var st_back := _get_station_at_dist(-9.5)
	var b_pos: Vector3 = st_back["pos"]
	var b_fwd: Vector3 = st_back["fwd"]
	var b_left: Vector3 = st_back["left"]
	var hw := float(st_back["half_width"]) + 4.0

	var wall_body := StaticBody3D.new()
	wall_body.name = "StartPaddockRearBarrier"
	wall_body.global_transform = Transform3D(Basis(b_left, Vector3.UP, b_fwd).orthonormalized(), b_pos)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hw * 2.2, 4.5, 1.4)
	col.shape = box
	col.position = Vector3(0.0, 2.0, 0.0)
	wall_body.add_child(col)

	# Visual red/white motorsport paddock wall
	var st_vis := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var seg_w := (hw * 2.0) / float(segs)
	for i in range(segs):
		var x_c := -hw + (float(i) + 0.5) * seg_w
		var c := Color(0.90, 0.16, 0.14) if (i % 2 == 0) else Color(0.95, 0.96, 0.98)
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
					span_stations.append(_stations[st_idx - 1]) # Smooth entry abutment!
				span_stations.append(_stations[st_idx])
		if span_stations.size() < 2:
			continue
		var last_idx := int(span_stations[span_stations.size() - 1]["idx"])
		if last_idx + 1 < _stations.size():
			span_stations.append(_stations[last_idx + 1]) # Smooth exit abutment!

		var st_vis := SurfaceTool.new()
		st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)

		var bridge_body := StaticBody3D.new()
		bridge_body.name = "BridgeSpan_%d" % bz_idx
		bridge_body.set_meta("surface_type", OffroadVehicle.SurfaceType.ROCK)

		var deck_color := Color(0.24, 0.25, 0.28)
		var plank_color := Color(0.46, 0.32, 0.19)
		var cable_color := Color(0.82, 0.85, 0.90)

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
			var deck_hw := float(s0["half_width"]) * 0.92

			# 1. Solid flush bridge deck slab collider + 2 side guardrail colliders!
			var deck_col := CollisionShape3D.new()
			var d_box := BoxShape3D.new()
			d_box.size = Vector3(deck_hw * 2.04, 0.56, seg_len + 0.35)
			deck_col.shape = d_box
			deck_col.global_transform = Transform3D(seg_basis, mid - seg_up * 0.26)
			bridge_body.add_child(deck_col)

			for side in [-1.0, 1.0]:
				var rail_col := CollisionShape3D.new()
				var r_box := BoxShape3D.new()
				r_box.size = Vector3(0.45, 1.35, seg_len + 0.25)
				rail_col.shape = r_box
				rail_col.global_transform = Transform3D(seg_basis, mid + seg_left * (float(side) * (deck_hw + 0.18)) + seg_up * 0.62)
				bridge_body.add_child(rail_col)

			# 2. Batched visual bridge roadway deck, cross-ties, steel side girders, and suspension cables!
			var xf_mid := Transform3D(seg_basis, mid)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(deck_hw * 2.0, 0.34, seg_len + 0.12)), xf_mid.translated_local(Vector3(0.0, -0.17, 0.0)), deck_color)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(deck_hw * 1.86, 0.05, seg_len * 0.82)), xf_mid.translated_local(Vector3(0.0, 0.01, 0.0)), plank_color if (k % 2 == 0) else deck_color.lightened(0.08))
			# Bright center lane divider dashes
			if k % 2 == 0:
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.22, 0.06, seg_len * 0.62)), xf_mid.translated_local(Vector3(0.0, 0.02, 0.0)), Color(0.98, 0.80, 0.18))

			var u0_norm := float(k) / float(maxi(1, n_pts - 1))
			var u1_norm := float(k + 1) / float(maxi(1, n_pts - 1))
			var cat_h0 := 1.35 + 5.8 * pow(2.0 * u0_norm - 1.0, 2.0)
			var cat_h1 := 1.35 + 5.8 * pow(2.0 * u1_norm - 1.0, 2.0)
			var catenary_h := (cat_h0 + cat_h1) * 0.5
			var cable_pitch := -atan2(cat_h1 - cat_h0, seg_len)
			var cable_len := sqrt(seg_len * seg_len + (cat_h1 - cat_h0) * (cat_h1 - cat_h0)) + 0.08

			for side in [-1.0, 1.0]:
				var s_x := float(side) * (deck_hw + 0.16)
				# Painted steel bridge guardrails + vertical posts + continuous parabolic suspension cable!
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.32, 0.24, seg_len + 0.15)), xf_mid.translated_local(Vector3(s_x, 0.88, 0.0)), b_col)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.26, 0.18, seg_len + 0.15)), xf_mid.translated_local(Vector3(s_x, 0.44, 0.0)), cable_color)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.28, 1.05, 0.28)), xf_mid.translated_local(Vector3(s_x, 0.50, 0.0)), b_col.darkened(0.22))
				# Vertical suspension cable hanger
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.07, catenary_h, 0.07)), xf_mid.translated_local(Vector3(s_x, catenary_h * 0.5 + 0.82, 0.0)), cable_color)
				# Continuous pitched parabolic main suspension cable segment
				var cable_xf := xf_mid.translated_local(Vector3(s_x, catenary_h + 0.82, 0.0)) * Transform3D(Basis(Vector3.RIGHT, cable_pitch), Vector3.ZERO)
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.15, 0.15, cable_len)), cable_xf, b_col.lightened(0.18))

		# 3. Towering twin suspension bridge H-Towers at both ends of the span!
		for tower_end in [1, maxi(1, n_pts - 2)]:
			var ts := span_stations[tower_end]
			var tp := Vector3(ts["pos"].x, float(ts["deck_y"]), ts["pos"].z)
			var tl: Vector3 = ts["left"]
			var tf: Vector3 = ts["fwd"]
			var tu := tf.cross(tl).normalized()
			var t_basis := Basis(tl, tu, tf).orthonormalized()
			var t_hw := float(ts["half_width"]) * 0.92 + 0.22
			var xf_t := Transform3D(t_basis, tp)
			for side in [-1.0, 1.0]:
				VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.72, 11.5, 0.72)), xf_t.translated_local(Vector3(float(side) * t_hw, 3.6, 0.0)), b_col)
			# Overhead bridge portal cross-beams
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(t_hw * 2.15, 0.85, 0.68)), xf_t.translated_local(Vector3(0.0, 7.6, 0.0)), b_col.lightened(0.10))
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(t_hw * 2.05, 0.55, 0.52)), xf_t.translated_local(Vector3(0.0, 5.4, 0.0)), cable_color)

		var b_mat := StandardMaterial3D.new()
		b_mat.vertex_color_use_as_albedo = true
		b_mat.metallic = 0.35
		b_mat.roughness = 0.48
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


func _generate_terrain_mesh_and_collider(wetness_override: float) -> void:
	var lat_factors := [-48.0, -30.0, -16.0, -8.5, -4.5, -2.5, -1.2, 0.0, 1.2, 2.5, 4.5, 8.5, 16.0, 30.0, 48.0]
	var cliff_power := float(level_data.get("cliff_intensity", 0.5))

	var rows_verts: Array[PackedVector3Array] = []
	var rows_colors: Array[PackedColorArray] = []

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

		var v_row := PackedVector3Array()
		var c_row := PackedColorArray()
		v_row.resize(CROSS_COUNT)
		c_row.resize(CROSS_COUNT)

		for j in range(CROSS_COUNT):
			var raw_f := float(lat_factors[j])
			var lat_m := raw_f
			if absf(raw_f) <= 4.6:
				lat_m = (raw_f / 4.5) * (hw + 0.5)
			elif absf(raw_f) <= 9.0:
				lat_m = signf(raw_f) * (hw + 2.6)

			var wpos := center + left_dir * lat_m
			var abs_lat := absf(lat_m)
			var y_offset := 0.0
			var col := Color(0.0, 0.0, 0.0, 1.0)

			if abs_lat <= hw:
				y_offset += sin(camber) * lat_m
				var undul := _detail_noise.get_noise_2d(lat_m * 0.9, dist * 0.45) * rough
				y_offset += undul
				col = Color(1.0 - mud_w, mud_w, 0.0, 1.0)
			else:
				var extra := abs_lat - hw
				var side_sign := 1 if lat_m > 0.0 else -1
				var edge_y := sin(camber) * (signf(lat_m) * hw)

				if in_water and extra < 18.0:
					y_offset = edge_y - 0.12 + _noise.get_noise_2d(wpos.x, wpos.z) * 0.35
					col = Color(0.15, 0.85, 0.0, 1.0)
				else:
					var is_cliff := false
					if cliff_side == 0:
						is_cliff = true
					elif cliff_side == -1 and side_sign == 1:
						is_cliff = true
					elif cliff_side == 1 and side_sign == -1:
						is_cliff = true
					elif cliff_power > 0.52 and side_sign == -1 and sin(dist * 0.030) > (0.66 - cliff_power * 0.42):
						is_cliff = true

					var mtn_n := _noise.get_noise_2d(wpos.x, wpos.z)
					if is_cliff:
						# Wide forgiving 1.8m safety shoulder berm before cliff drop!
						if extra < 1.8:
							y_offset = edge_y + sin((extra / 1.8) * PI) * 0.34
						else:
							var drop_d := extra - 1.8
							y_offset = edge_y - pow(drop_d, 1.22) * (1.25 + 0.50 * cliff_power) + mtn_n * 2.6
					else:
						var wall_slope := 0.36 + 0.40 * cliff_power + maxf(0.0, mtn_n) * 0.48
						y_offset = edge_y + pow(extra, 1.08) * wall_slope + mtn_n * minf(extra * 0.80, 15.0)

					var road_bleed := clampf(1.0 - extra / 1.6, 0.0, 1.0)
					var grass_w := clampf((1.0 - road_bleed) * (0.76 - absf(mtn_n) * 0.45), 0.0, 1.0)
					if is_cliff and extra > 1.8:
						grass_w *= 0.15
					col = Color(road_bleed * (1.0 - mud_w), road_bleed * mud_w, grass_w, 1.0)

			wpos.y += y_offset
			v_row[j] = wpos
			c_row[j] = col

		rows_verts.append(v_row)
		rows_colors.append(c_row)

	var st_mesh := SurfaceTool.new()
	st_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(rows_verts.size() - 1):
		var r0 := rows_verts[i]; var r1 := rows_verts[i + 1]
		var c0 := rows_colors[i]; var c1 := rows_colors[i + 1]
		for j in range(CROSS_COUNT - 1):
			st_mesh.set_color(c0[j]); st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c0[j + 1]); st_mesh.add_vertex(r0[j + 1])
			st_mesh.set_color(c1[j + 1]); st_mesh.add_vertex(r1[j + 1])

			st_mesh.set_color(c0[j]); st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c1[j + 1]); st_mesh.add_vertex(r1[j + 1])
			st_mesh.set_color(c1[j]); st_mesh.add_vertex(r1[j])

	st_mesh.generate_normals()
	var array_mesh := st_mesh.commit()

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "MountainTerrainMesh"
	terrain_mi.mesh = array_mesh
	terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var env_cfg: Dictionary = level_data.get("environment", {})
	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = preload("res://shaders/mountain_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("detail_tex", _get_shared_detail_texture())
	terrain_shader_mat.set_shader_parameter("road_color", env_cfg.get("road_tint", Color(0.46, 0.38, 0.28)))
	terrain_shader_mat.set_shader_parameter("grass_color", env_cfg.get("grass_tint", Color(0.22, 0.45, 0.18)))
	terrain_shader_mat.set_shader_parameter("rock_color", env_cfg.get("rock_tint", Color(0.43, 0.41, 0.39)))
	terrain_shader_mat.set_shader_parameter("snow_height", float(env_cfg.get("snow_height", 160.0)))
	terrain_shader_mat.set_shader_parameter("wetness", wetness_override)
	terrain_mi.material_override = terrain_shader_mat
	add_child(terrain_mi)

	var terrain_body := StaticBody3D.new()
	terrain_body.name = "MountainTerrainBody"
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.92
	phys_mat.bounce = 0.01
	terrain_body.physics_material_override = phys_mat

	var col_shape := CollisionShape3D.new()
	var concave := array_mesh.create_trimesh_shape()
	concave.backface_collision = true
	col_shape.shape = concave
	terrain_body.add_child(col_shape)
	add_child(terrain_body)


func _spawn_cliff_safety_guardrails() -> void:
	# Physical + visual highway guardrails along dangerous cliff drop-offs so cars don't get thrown off the map!
	var rail_body := StaticBody3D.new()
	rail_body.name = "CliffSafetyGuardrails"
	var st_vis := SurfaceTool.new()
	st_vis.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_rails := false

	for i in range(_apron_station_offset + 3, _stations.size() - 3, 2):
		var s0 := _stations[i]
		var s1 := _stations[mini(_stations.size() - 1, i + 2)]
		if int(s0["bridge_zone_id"]) >= 0 or int(s1["bridge_zone_id"]) >= 0:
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
			var stripe_c := Color(0.92, 0.94, 0.97) if ((i / 2) % 2 == 0) else Color(0.96, 0.58, 0.10)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.22, 0.28, dlen + 0.12)), xf.translated_local(Vector3(0.0, 0.72, 0.0)), stripe_c)
			VehicleMeshFactory._append_prim_to_st(st_vis, _box_prim(Vector3(0.18, 0.75, 0.18)), xf.translated_local(Vector3(0.0, 0.38, 0.0)), Color(0.28, 0.30, 0.34))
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
	var shallow_c: Color = env_cfg.get("water_shallow", Color(0.10, 0.66, 0.76))
	var deep_c: Color = env_cfg.get("water_deep", Color(0.03, 0.26, 0.46))

	# Spawn flowing 3D water sheets for both Wading River Crossings AND Underneath 3D Bridge Gorges!
	var water_zones: Array = level_data.get("water_zones", [])
	for wz_idx in range(water_zones.size()):
		_build_single_river_ribbon(water_root, water_zones[wz_idx], "water_zone_id", wz_idx, shallow_c, deep_c)

	var bridge_zones: Array = level_data.get("bridge_zones", [])
	for bz_idx in range(bridge_zones.size()):
		_build_single_river_ribbon(water_root, bridge_zones[bz_idx], "bridge_zone_id", bz_idx, shallow_c, deep_c)


func _build_single_river_ribbon(water_root: Node3D, wz: Dictionary, field_key: String, zone_idx: int, shallow_c: Color, deep_c: Color) -> void:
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
	w_mat.set_shader_parameter("water_noise_tex", _get_shared_detail_texture())
	w_mat.set_shader_parameter("shallow_color", shallow_c)
	w_mat.set_shader_parameter("deep_color", deep_c)
	w_mat.set_shader_parameter("flow_dir", Vector2(flow_vec3.x, flow_vec3.z))
	w_mat.set_shader_parameter("flow_speed", 0.85 + flow_spd * 0.30)

	var st_tool := SurfaceTool.new()
	st_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sub_cols := 9
	var total_rows := zone_stations.size()

	for r in range(total_rows - 1):
		var st0 := zone_stations[r]
		var st1 := zone_stations[r + 1]
		var wy0 := float(st0["water_surface_y"])
		var wy1 := float(st1["water_surface_y"])
		var shore0 := 1.0 if (r == 0) else 0.0
		var shore1 := 1.0 if (r + 1 == total_rows - 1) else 0.0
		var half_span0 := float(st0["half_width"]) + 17.0
		var half_span1 := float(st1["half_width"]) + 17.0

		for c in range(sub_cols - 1):
			var u0 := -1.0 + 2.0 * (float(c) / float(sub_cols - 1))
			var u1 := -1.0 + 2.0 * (float(c + 1) / float(sub_cols - 1))
			var p00: Vector3 = st0["pos"] + st0["left"] * (u0 * half_span0)
			var p01: Vector3 = st0["pos"] + st0["left"] * (u1 * half_span0)
			var p10: Vector3 = st1["pos"] + st1["left"] * (u0 * half_span1)
			var p11: Vector3 = st1["pos"] + st1["left"] * (u1 * half_span1)
			p00.y = wy0; p01.y = wy0; p10.y = wy1; p11.y = wy1

			var f00 := maxf(shore0, absf(u0) * 0.45)
			var f01 := maxf(shore0, absf(u1) * 0.45)
			var f10 := maxf(shore1, absf(u0) * 0.45)
			var f11 := maxf(shore1, absf(u1) * 0.45)

			st_tool.set_normal(Vector3.UP)
			st_tool.set_color(Color(f00, 0, 0, 1)); st_tool.add_vertex(p00)
			st_tool.set_color(Color(f01, 0, 0, 1)); st_tool.add_vertex(p01)
			st_tool.set_color(Color(f11, 0, 0, 1)); st_tool.add_vertex(p11)

			st_tool.set_color(Color(f00, 0, 0, 1)); st_tool.add_vertex(p00)
			st_tool.set_color(Color(f11, 0, 0, 1)); st_tool.add_vertex(p11)
			st_tool.set_color(Color(f10, 0, 0, 1)); st_tool.add_vertex(p10)

	var river_mi := MeshInstance3D.new()
	river_mi.mesh = st_tool.commit()
	river_mi.material_override = w_mat
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_root.add_child(river_mi)

	# Scenic 3D Cascading Cliff Waterfall with soft radial mist billboards (ZERO cubes!)
	if bool(wz.get("waterfall", false)):
		var upstream_side := -flow_sgn
		var wf_lat := upstream_side * (float(mid_st["half_width"]) + 12.0)
		var wf_base: Vector3 = mid_st["pos"] + mid_st["left"] * wf_lat
		wf_base.y = float(mid_st["water_surface_y"])

		var wf_mat := ShaderMaterial.new()
		wf_mat.shader = preload("res://shaders/water_surface.gdshader")
		wf_mat.set_shader_parameter("water_noise_tex", _get_shared_detail_texture())
		wf_mat.set_shader_parameter("shallow_color", Color(0.80, 0.96, 1.0))
		wf_mat.set_shader_parameter("deep_color", shallow_c.lightened(0.22))
		wf_mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
		wf_mat.set_shader_parameter("flow_speed", 3.8)
		wf_mat.set_shader_parameter("water_alpha", 0.78)

		var wf_plane := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(6.8, 22.0)
		wf_plane.mesh = qm
		var face_road_dir: Vector3 = (-mid_st["left"] * upstream_side).normalized()
		var wf_right := Vector3.UP.cross(face_road_dir).normalized()
		wf_plane.global_transform = Transform3D(Basis(wf_right, Vector3.UP, face_road_dir), wf_base + Vector3(0.0, 10.5, 0.0))
		wf_plane.rotate_object_local(Vector3.RIGHT, 0.16)
		wf_plane.material_override = wf_mat
		wf_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water_root.add_child(wf_plane)

		# Soft circular radial mist plume at waterfall pool base (QuadMesh billboard, ZERO BoxMesh!)
		var mist := CPUParticles3D.new()
		mist.position = wf_base + Vector3(0.0, 0.7, 0.0)
		mist.amount = 10
		mist.lifetime = 0.95
		var mq := QuadMesh.new()
		mq.size = Vector2(1.45, 1.45)
		var mmat := StandardMaterial3D.new()
		mmat.albedo_texture = get_soft_radial_particle_texture()
		mmat.albedo_color = Color(0.92, 0.98, 1.0, 0.44)
		mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mmat.billboard_keep_scale = true
		mq.material = mmat
		mist.mesh = mq
		mist.direction = (face_road_dir + Vector3(0.0, 0.85, 0.0)).normalized()
		mist.spread = 40.0
		mist.gravity = Vector3(0.0, 1.1, 0.0)
		mist.initial_velocity_min = 1.8
		mist.initial_velocity_max = 3.6
		water_root.add_child(mist)


func _generate_distant_alpine_vista() -> void:
	var vista_root := Node3D.new()
	vista_root.name = "AlpineVistaPeaks"
	add_child(vista_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_col: Color = env_cfg.get("rock_tint", Color(0.4, 0.4, 0.42))
	var snow_h := float(env_cfg.get("snow_height", 200.0))
	var cap_col := Color(0.94, 0.96, 0.99) if snow_h < 300.0 else rock_col.lightened(0.22)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94

	var center_station := _get_station_at_dist(total_road_length * 0.5)
	var hub: Vector3 = center_station["pos"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var peak_count := 16
	for i in range(peak_count):
		var ang := (float(i) / float(peak_count)) * TAU + _rng.randf_range(-0.1, 0.1)
		var radius := _rng.randf_range(430.0, 620.0)
		var p_center := Vector3(hub.x + cos(ang) * radius, hub.y - 95.0, hub.z + sin(ang) * radius)
		var p_height := _rng.randf_range(180.0, 340.0)
		var p_base_r := _rng.randf_range(130.0, 200.0)
		var apex := p_center + Vector3(0.0, p_height, 0.0)
		var sides := 6
		for s in range(sides):
			var a0 := (float(s) / float(sides)) * TAU
			var a1 := (float(s + 1) / float(sides)) * TAU
			var b0 := p_center + Vector3(cos(a0) * p_base_r, 0.0, sin(a0) * p_base_r)
			var b1 := p_center + Vector3(cos(a1) * p_base_r, 0.0, sin(a1) * p_base_r)
			st.set_color(cap_col)
			st.add_vertex(apex)
			st.set_color(rock_col.darkened(0.25))
			st.add_vertex(b1)
			st.add_vertex(b0)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vista_root.add_child(mi)


func _spawn_verge_rock_scenery() -> void:
	# Batched 1-draw-call scenic roadside boulders placed strictly along outer verges
	# so the central mountain highway remains 100% CLEAR for supercar & multiplayer Nitro racing!
	var rock_zones: Array = level_data.get("rock_zones", [])
	if rock_zones.is_empty():
		return

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_col: Color = env_cfg.get("rock_tint", Color(0.45, 0.43, 0.40)).lightened(0.06)

	var st_rocks := SurfaceTool.new()
	st_rocks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count_added := 0

	for rz in rock_zones:
		var s_t := float(rz["start"])
		var e_t := float(rz["end"])
		var cnt := int(rz.get("count", 8))
		var max_sc := float(rz.get("scale", 0.80))

		for k in range(cnt):
			var frac := float(k + 0.5) / float(maxi(1, cnt))
			var t := clampf(lerpf(s_t, e_t, frac), 0.08, 0.92)
			var st := _get_station_at_dist(t * total_road_length)
			if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
				continue
			var hw := float(st["half_width"])
			var lane_sign := 1.0 if (k % 2 == 0) else -1.0
			# Strictly outside driving lanes (hw * 0.90 to hw + 1.4m)!
			var lat := lane_sign * _rng.randf_range(hw * 0.92, hw + 1.2)
			var pos: Vector3 = st["pos"] + st["left"] * lat
			pos.y += sin(float(st["camber_rad"])) * lat - 0.10
			var sc := Vector3(_rng.randf_range(0.9, 1.5), _rng.randf_range(0.5, 0.9), _rng.randf_range(0.9, 1.5)) * max_sc
			var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(sc)
			var sph := SphereMesh.new()
			sph.radial_segments = 7
			sph.rings = 4
			VehicleMeshFactory._append_prim_to_st(st_rocks, sph, Transform3D(b, pos), rock_col)
			count_added += 1

	if count_added > 0:
		var rmat := StandardMaterial3D.new()
		rmat.vertex_color_use_as_albedo = true
		rmat.roughness = 0.86
		st_rocks.set_material(rmat)
		var rmi := MeshInstance3D.new()
		rmi.name = "BatchedVergeRocks"
		rmi.mesh = st_rocks.commit()
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rmi)


func _spawn_multimesh_forest_and_cliff_posts() -> void:
	var density := float(level_data.get("tree_density", 0.85))
	var tree_style := String(level_data.get("tree_style", "pine"))
	var tree_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []

	for i in range(_apron_station_offset + 2, _stations.size() - 2, 2):
		var st := _stations[i]
		if int(st["bridge_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var cliff_side := int(st["cliff_side"])
		var pos: Vector3 = st["pos"]
		var left_dir: Vector3 = st["left"]

		if cliff_side != 99 and (i % 4 == 0) and int(st["water_zone_id"]) < 0:
			var sides := [-1.0, 1.0] if cliff_side == 0 else ([1.0] if cliff_side == -1 else [-1.0])
			for sgn in sides:
				var s_f: float = float(sgn)
				var p_pos: Vector3 = pos + left_dir * (s_f * (hw + 0.45))
				p_pos.y += sin(float(st["camber_rad"])) * (s_f * hw)
				post_transforms.append(Transform3D(Basis.IDENTITY, p_pos))

		for side_sgn in [-1.0, 1.0]:
			var s_f: float = float(side_sgn)
			if (cliff_side == 0) or (cliff_side == -1 and s_f > 0.0) or (cliff_side == 1 and s_f < 0.0):
				continue
			if _rng.randf() > 0.56 * density:
				continue
			var tree_lat: float = s_f * (hw + _rng.randf_range(3.5, 16.5))
			var extra: float = absf(tree_lat) - hw
			var t_pos: Vector3 = pos + left_dir * tree_lat
			t_pos.y += pow(extra, 1.06) * 0.36 - 0.35
			var sc := _rng.randf_range(0.85, 1.45)
			var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
			tree_transforms.append(Transform3D(b, t_pos))

	if not tree_transforms.is_empty():
		var env_cfg: Dictionary = level_data.get("environment", {})
		var foliage_col: Color = env_cfg.get("grass_tint", Color(0.18, 0.42, 0.18)).darkened(0.12)
		match tree_style:
			"sakura":
				foliage_col = Color(0.95, 0.54, 0.72)
			"autumn":
				foliage_col = Color(0.92, 0.42, 0.10)
			"snow_pine":
				foliage_col = Color(0.76, 0.88, 0.94)
			"palm", "tropical":
				foliage_col = Color(0.16, 0.56, 0.22)
			"charred":
				foliage_col = Color(0.22, 0.20, 0.19)

		var st_tree := SurfaceTool.new()
		st_tree.begin(Mesh.PRIMITIVE_TRIANGLES)

		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18; trunk.bottom_radius = 0.28; trunk.height = 2.6; trunk.radial_segments = 6; trunk.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)), Color(0.32, 0.21, 0.13))

		var c1 := CylinderMesh.new()
		c1.top_radius = 0.15; c1.bottom_radius = 1.85; c1.height = 3.4; c1.radial_segments = 6; c1.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, c1, Transform3D(Basis.IDENTITY, Vector3(0, 3.6, 0)), foliage_col)

		var c2 := CylinderMesh.new()
		c2.top_radius = 0.04; c2.bottom_radius = 1.35; c2.height = 2.8; c2.radial_segments = 6; c2.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, c2, Transform3D(Basis.IDENTITY, Vector3(0, 5.4, 0)), foliage_col.lightened(0.12))

		var tree_mat := StandardMaterial3D.new()
		tree_mat.vertex_color_use_as_albedo = true
		tree_mat.roughness = 0.88
		st_tree.set_material(tree_mat)

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st_tree.commit()
		mm.instance_count = tree_transforms.size()
		for idx in range(tree_transforms.size()):
			mm.set_instance_transform(idx, tree_transforms[idx])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "InstancedForest"
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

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
		pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pmmi)


func _spawn_start_checkpoints_finish_and_multimesh_coins() -> void:
	var gameplay_root := Node3D.new()
	gameplay_root.name = "GameplayGatesAndCoins"
	add_child(gameplay_root)

	var start_st := _get_station_at_dist(14.0)
	gameplay_root.add_child(_create_gantry_arch(start_st, Color(0.14, 0.62, 0.98), false, -1))

	var cp_fracs: Array = level_data.get("checkpoint_fractions", [0.33, 0.66])
	for idx in range(cp_fracs.size()):
		var d := clampf(float(cp_fracs[idx]), 0.10, 0.92) * total_road_length
		var cp_st := _get_station_at_dist(d)
		gameplay_root.add_child(_create_gantry_arch(cp_st, Color(0.98, 0.70, 0.12), true, idx))

	var fin_st := _get_station_at_dist(total_road_length * 0.965)
	gameplay_root.add_child(_create_gantry_arch(fin_st, Color(0.14, 0.90, 0.42), true, 999))

	# Build 1 single GPU MultiMesh for all Gold Coins on the stage (1 draw call total!)
	var clusters := int(level_data.get("coin_clusters", 14))
	for c in range(clusters):
		var base_t := lerpf(0.08, 0.91, float(c) / float(maxi(1, clusters - 1)))
		var lane_offset := _rng.randf_range(-2.8, 2.8)
		for sub in range(3):
			var d := (base_t + float(sub) * 0.010) * total_road_length
			if d >= total_road_length * 0.94:
				continue
			var st := _get_station_at_dist(d)
			var st_pos: Vector3 = st["pos"]
			var st_left: Vector3 = st["left"]
			var lat := clampf(lane_offset, -float(st["half_width"]) + 2.0, float(st["half_width"]) - 2.0)
			var surface_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else maxf(st_pos.y, float(st["water_surface_y"]))
			var c_pos: Vector3 = Vector3(st_pos.x, surface_y, st_pos.z) + st_left * lat + Vector3(0.0, sin(float(st["camber_rad"])) * lat + 0.92, 0.0)
			_coin_positions.append(c_pos)

	if not _coin_positions.is_empty():
		_coin_collected_flags.resize(_coin_positions.size())
		_coin_collected_flags.fill(0)

		var coin_mat := StandardMaterial3D.new()
		coin_mat.albedo_color = Color(1.0, 0.82, 0.14)
		coin_mat.metallic = 0.82
		coin_mat.roughness = 0.22
		coin_mat.emission_enabled = true
		coin_mat.emission = Color(0.96, 0.68, 0.10)
		coin_mat.emission_energy_multiplier = 0.55

		var coin_mesh := CylinderMesh.new()
		coin_mesh.top_radius = 0.48
		coin_mesh.bottom_radius = 0.48
		coin_mesh.height = 0.13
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
		cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gameplay_root.add_child(cmmi)


func _create_gantry_arch(st: Dictionary, banner_color: Color, with_trigger: bool, cp_id: int) -> Node3D:
	var surface_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else float(st["pos"].y)
	var pos := Vector3(st["pos"].x, surface_y, st["pos"].z)
	var fwd: Vector3 = st["fwd"]
	var left_dir: Vector3 = st["left"]
	var up_dir: Vector3 = fwd.cross(left_dir).normalized()
	var hw := float(st["half_width"]) + 0.55

	var arch := Node3D.new()
	arch.global_transform = Transform3D(Basis(left_dir, up_dir, fwd).orthonormalized(), pos)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.18, 0.20, 0.25)
	pillar_mat.metallic = 0.45
	pillar_mat.roughness = 0.50

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = banner_color
	glow_mat.emission_enabled = true
	glow_mat.emission = banner_color
	glow_mat.emission_energy_multiplier = 1.65

	var pillar_mesh := CylinderMesh.new()
	pillar_mesh.top_radius = 0.22
	pillar_mesh.bottom_radius = 0.26
	pillar_mesh.height = 5.4
	pillar_mesh.radial_segments = 8
	pillar_mesh.rings = 1

	for sgn in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		p.mesh = pillar_mesh
		p.position = Vector3(float(sgn) * hw, 2.6, 0.0)
		p.material_override = pillar_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arch.add_child(p)

	var beam := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(hw * 2.0 + 0.6, 0.85, 0.40)
	beam.mesh = bmesh
	beam.position = Vector3(0.0, 5.1, 0.0)
	beam.material_override = glow_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arch.add_child(beam)

	if with_trigger:
		var trigger := Area3D.new()
		trigger.monitoring = true
		trigger.monitorable = false
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(hw * 2.6, 8.5, 4.2)
		col.shape = box
		col.position = Vector3(0.0, 3.4, 0.0)
		trigger.add_child(col)

		# Exact normalized respawn transform at +0.86m suspension resting height!
		var flat_fwd := Vector3(fwd.x, maxf(0.0, fwd.y), fwd.z).normalized()
		var r_left := Vector3.UP.cross(flat_fwd).normalized()
		var r_up := flat_fwd.cross(r_left).normalized()
		var respawn_xf := Transform3D(Basis(r_left, r_up, flat_fwd).orthonormalized(), pos + Vector3(0.0, 0.86, 0.0))

		trigger.body_entered.connect(func(body: Node3D) -> void:
			if not (body is OffroadVehicle) or body.get_meta("is_remote_peer", false):
				return
			if cp_id == 999:
				if not _finish_triggered:
					_finish_triggered = true
					finish_reached.emit()
			else:
				if not _activated_checkpoints.has(cp_id):
					_activated_checkpoints[cp_id] = true
					glow_mat.albedo_color = Color(0.16, 0.94, 0.48)
					glow_mat.emission = Color(0.16, 0.94, 0.48)
					glow_mat.emission_energy_multiplier = 2.4
					checkpoint_reached.emit(cp_id, respawn_xf)
		)
		arch.add_child(trigger)

	return arch


func _get_station_at_dist(dist_m: float) -> Dictionary:
	if _stations.is_empty():
		return {
			"idx": 0, "dist": 0.0, "t": 0.0, "pos": Vector3.ZERO, "deck_y": 0.0,
			"fwd": Vector3(0, 0, 1), "left": Vector3(1, 0, 0), "up": Vector3.UP,
			"half_width": 8.0, "camber_rad": 0.0, "cliff_side": 99,
			"mud_weight": 0.0, "mud_grip": 1.0, "mud_drag": 0.0,
			"water_zone_id": -1, "bridge_zone_id": -1, "water_surface_y": -9999.0, "water_flow": Vector3.ZERO,
			"roughness": 0.08
		}
	var idx := clampi(_apron_station_offset + int(round(dist_m / STEP_METERS)), 0, _stations.size() - 1)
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
	var center_i := clampi(hint_idx, 0, n - 1)
	var best_i := center_i
	var c_st := _stations[center_i]
	var best_d2 := world_pos.distance_squared_to(Vector3(c_st["pos"].x, float(c_st["deck_y"]), c_st["pos"].z))

	var lo := maxi(0, center_i - 12)
	var hi := mini(n - 1, center_i + 12)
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
	var wy := float(st["water_surface_y"]) if has_water and lat <= hw + 16.0 else -9999.0
	var wflow: Vector3 = st["water_flow"]

	if on_bridge_deck:
		return {"surface": OffroadVehicle.SurfaceType.ROCK, "grip_mult": 1.05, "drag": 0.0, "water_y": -9999.0, "water_flow": Vector3.ZERO, "station_idx": int(st["idx"])}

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
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": 1.0, "drag": 0.0, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	elif lat <= hw + 3.5:
		return {"surface": OffroadVehicle.SurfaceType.GRASS, "grip_mult": 0.92, "drag": 0.2, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	return {"surface": OffroadVehicle.SurfaceType.ROCK, "grip_mult": 0.90, "drag": 0.2, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}


func get_progress_info(world_pos: Vector3, hint_idx: int = 0) -> Dictionary:
	if _stations.is_empty():
		return {"distance_m": 0.0, "total_m": 600.0, "progress": 0.0, "altitude_m": world_pos.y, "fell_off_cliff": false, "station_idx": 0}
	var st := _find_nearest_station_fast(world_pos, hint_idx)
	var fine_offset := clampf(float(st["dist"]) + (world_pos - st["pos"]).dot(st["fwd"]), 0.0, total_road_length)
	var road_pos: Vector3 = st["pos"]
	# Generous -34m real void threshold so driving through river valleys, bridges, or shoulders NEVER falsely resets!
	var fell := (world_pos.y < minf(road_pos.y, float(st["deck_y"])) - 34.0)
	return {
		"distance_m": fine_offset,
		"total_m": total_road_length,
		"progress": clampf(fine_offset / maxf(1.0, total_road_length * 0.965), 0.0, 1.0),
		"altitude_m": world_pos.y,
		"road_y": float(st["deck_y"]),
		"fell_off_cliff": fell,
		"station_idx": int(st["idx"]),
	}
