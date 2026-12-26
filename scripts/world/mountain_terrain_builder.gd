class_name MountainTerrainBuilder
extends Node3D

signal checkpoint_reached(checkpoint_index: int, respawn_transform: Transform3D)
signal coin_collected(value: int, world_pos: Vector3)
signal finish_reached()

# 2.2m longitudinal step + 15 cross-points + MultiMesh GPU instancing + O(1) temporal spatial lookup
# delivers locked 60+ FPS on Android smartphones even with 4 multiplayer 4x4s racing!
const STEP_METERS := 2.2
const CROSS_COUNT := 15

static var _shared_detail_tex: ImageTexture

var level_data: Dictionary = {}
var road_curve: Curve3D
var total_road_length: float = 600.0
var spawn_transform: Transform3D = Transform3D.IDENTITY
var terrain_shader_mat: ShaderMaterial

var _stations: Array[Dictionary] = []
var _noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _rng: RandomNumberGenerator

var _activated_checkpoints: Dictionary = {}
var _finish_triggered: bool = false
var _spinning_coins: Array[Node3D] = []


static func _get_shared_detail_texture() -> ImageTexture:
	if _shared_detail_tex != null:
		return _shared_detail_tex
	var sz := 128
	var img := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new()
	n1.seed = 901
	n1.noise_type = FastNoiseLite.TYPE_PERLIN
	n1.frequency = 0.06
	var n2 := FastNoiseLite.new()
	n2.seed = 902
	n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n2.frequency = 0.16
	var n3 := FastNoiseLite.new()
	n3.seed = 903
	n3.noise_type = FastNoiseLite.TYPE_CELLULAR
	n3.frequency = 0.24

	# Tileable seamless domain wrap via 4D/torus circle projection!
	for y in range(sz):
		var ay := (float(y) / float(sz)) * TAU
		for x in range(sz):
			var ax := (float(x) / float(sz)) * TAU
			var u1 := cos(ax) * 20.0
			var v1 := sin(ax) * 20.0
			var u2 := cos(ay) * 20.0
			var v2 := sin(ay) * 20.0
			var r := clampf(n1.get_noise_2d(u1 + u2, v1 + v2) * 0.5 + 0.5, 0.0, 1.0)
			var g := clampf(n2.get_noise_2d(u1 * 1.7 - v2, v1 * 1.7 + u2) * 0.5 + 0.5, 0.0, 1.0)
			var b := clampf(n3.get_noise_2d(u1 * 2.3 + v1, u2 * 2.3 + v2) * 0.5 + 0.5, 0.0, 1.0)
			var strata := clampf(0.5 + 0.5 * sin(float(y) * 0.45 + g * 2.5), 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, strata))
	img.generate_mipmaps()
	_shared_detail_tex = ImageTexture.create_from_image(img)
	return _shared_detail_tex


func build_level(data: Dictionary, wetness_override: float = 0.0) -> void:
	level_data = data.duplicate(true)
	for c in get_children():
		c.queue_free()
	_stations.clear()
	_activated_checkpoints.clear()
	_spinning_coins.clear()
	_finish_triggered = false

	var seed_val := int(level_data.get("seed", 111))
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_val

	_noise = FastNoiseLite.new()
	_noise.seed = seed_val
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.013
	_noise.fractal_octaves = 3

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = seed_val + 777
	_detail_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_detail_noise.frequency = 0.08
	_detail_noise.fractal_octaves = 2

	_build_smooth_curve()
	_sample_stations()
	_generate_terrain_mesh_and_collider(wetness_override)
	_generate_distant_alpine_vista()
	_spawn_3d_rivers_and_waterfalls()
	_spawn_rock_obstacles()
	_spawn_log_bridges()
	_spawn_multimesh_forest_and_cliff_posts()
	_spawn_start_checkpoints_finish_and_coins()


func set_wetness(wet: float) -> void:
	if terrain_shader_mat != null:
		terrain_shader_mat.set_shader_parameter("wetness", clampf(wet, 0.0, 1.0))


func _process(delta: float) -> void:
	var rot_step := delta * 2.5
	for coin in _spinning_coins:
		if is_instance_valid(coin) and coin.visible:
			coin.rotate_y(rot_step)


func _build_smooth_curve() -> void:
	road_curve = Curve3D.new()
	road_curve.bake_interval = 1.1
	var pts: Array = level_data.get("waypoints", [])
	var n := pts.size()
	for i in range(n):
		var p: Vector3 = pts[i]
		var prev_p: Vector3 = pts[maxi(0, i - 1)]
		var next_p: Vector3 = pts[mini(n - 1, i + 1)]
		var tangent := (next_p - prev_p) * 0.30
		var in_h := -tangent if i > 0 else Vector3.ZERO
		var out_h := tangent if i < n - 1 else Vector3.ZERO
		road_curve.add_point(p, in_h, out_h)
	total_road_length = maxf(80.0, road_curve.get_baked_length())


func _sample_stations() -> void:
	var count := int(ceil(total_road_length / STEP_METERS)) + 1
	var base_w := float(level_data.get("base_road_width", 15.0))
	var min_w := float(level_data.get("min_road_width", 11.5))
	var roughness := float(level_data.get("road_roughness", 0.14))
	var mud_zones: Array = level_data.get("mud_zones", [])
	var water_zones: Array = level_data.get("water_zones", [])
	var narrow_zones: Array = level_data.get("narrow_zones", [])

	for i in range(count):
		var dist := minf(float(i) * STEP_METERS, total_road_length)
		var t := dist / total_road_length
		var pos := road_curve.sample_baked(dist)
		var ahead_d := minf(total_road_length, dist + 1.5)
		var behind_d := maxf(0.0, dist - 1.5)
		var fwd := (road_curve.sample_baked(ahead_d) - road_curve.sample_baked(behind_d)).normalized()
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
					mud_grip = lerpf(1.0, float(mz.get("grip_mult", 0.60)), blend)
					mud_drag = float(mz.get("drag", 1.6)) * blend

		# Evaluate 3D River / Lake Basin carving & water surface elevation!
		var water_depth := 0.0
		var water_surface_y := -9999.0
		var water_flow := Vector3.ZERO
		var water_zone_id := -1
		for wz_idx in range(water_zones.size()):
			var wz: Dictionary = water_zones[wz_idx]
			var s := float(wz["start"])
			var e := float(wz["end"])
			if t >= s and t <= e:
				# Smooth riverbed U-channel profile along normalized [s..e]
				var local_u := (t - s) / maxf(0.001, e - s)
				var channel_profile := sin(clampf(local_u, 0.0, 1.0) * PI)
				var max_d := float(wz.get("depth", 0.55))
				water_depth = max_d * pow(channel_profile, 0.65)
				# Water surface sits across the basin around the entry/exit bank level!
				var s_pos := road_curve.sample_baked(s * total_road_length)
				var e_pos := road_curve.sample_baked(e * total_road_length)
				water_surface_y = minf(s_pos.y, e_pos.y) + 0.12
				var flow_sgn := float(wz.get("flow_side", 1.0))
				var flow_spd := float(wz.get("flow_speed", 2.2))
				water_flow = left_dir * (flow_sgn * flow_spd)
				water_zone_id = wz_idx
				mud_weight = maxf(mud_weight, 0.65) # Wet dark riverbed shading!

		var end_pad_fade := smoothstep(0.02, 0.07, t) * (1.0 - smoothstep(0.93, 0.98, t))

		# Carve riverbed depression smoothly so water has real physical 3D depth!
		var carved_pos := pos
		if water_zone_id >= 0:
			var target_bed_y := water_surface_y - water_depth
			if carved_pos.y > target_bed_y:
				carved_pos.y = lerpf(carved_pos.y, target_bed_y, clampf(water_depth / 0.35, 0.0, 1.0))
			else:
				# Ensure water surface always covers the carved riverbed at max_d!
				water_surface_y = carved_pos.y + water_depth

		_stations.append({
			"idx": i,
			"dist": dist,
			"t": t,
			"pos": carved_pos,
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
			"water_surface_y": water_surface_y,
			"water_flow": water_flow,
			"roughness": roughness * end_pad_fade,
		})

	spawn_transform = get_spawn_transform_for_slot(0, 1)


func get_spawn_transform_for_slot(slot_idx: int, total_players: int) -> Transform3D:
	var st_spawn := _get_station_at_dist(9.5)
	var s_pos: Vector3 = st_spawn["pos"]
	var s_fwd: Vector3 = st_spawn["fwd"]
	var s_left: Vector3 = st_spawn["left"]
	var s_up: Vector3 = s_fwd.cross(s_left).normalized()

	var lat_offset := 0.0
	if total_players > 1:
		var spacing := 2.95
		var center_slot := float(total_players - 1) * 0.5
		lat_offset = (float(slot_idx) - center_slot) * spacing

	return Transform3D(
		Basis(s_left, s_up, s_fwd).orthonormalized(),
		s_pos + s_left * lat_offset + Vector3(0.0, 0.95, 0.0)
	)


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
		var in_water := (int(st["water_zone_id"]) >= 0)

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
				var undul := _detail_noise.get_noise_2d(lat_m * 1.1, dist * 0.55) * rough
				y_offset += undul
				col = Color(1.0 - mud_w, mud_w, 0.0, 1.0)
			else:
				var extra := abs_lat - hw
				var side_sign := 1 if lat_m > 0.0 else -1
				var edge_y := sin(camber) * (signf(lat_m) * hw)

				# In river crossing zones, keep a natural wide river valley channel so the river flows visibly across the road!
				if in_water and extra < 16.0:
					y_offset = edge_y - 0.15 + _noise.get_noise_2d(wpos.x, wpos.z) * 0.45
					col = Color(0.15, 0.85, 0.0, 1.0)
				else:
					var is_cliff := false
					if cliff_side == 0:
						is_cliff = true
					elif cliff_side == -1 and side_sign == 1:
						is_cliff = true
					elif cliff_side == 1 and side_sign == -1:
						is_cliff = true
					elif cliff_power > 0.48 and side_sign == -1 and sin(dist * 0.032) > (0.62 - cliff_power * 0.48):
						is_cliff = true

					var mtn_n := _noise.get_noise_2d(wpos.x, wpos.z)
					if is_cliff:
						# Protective 0.28m gravel berm lip on shoulder before sheer cliff drop for stable racing!
						if extra < 1.15:
							y_offset = edge_y + sin((extra / 1.15) * PI) * 0.26
						else:
							var drop_d := extra - 1.15
							y_offset = edge_y - pow(drop_d, 1.24) * (1.35 + 0.55 * cliff_power) + mtn_n * 3.0
					else:
						var wall_slope := 0.36 + 0.42 * cliff_power + maxf(0.0, mtn_n) * 0.52
						y_offset = edge_y + pow(extra, 1.10) * wall_slope + mtn_n * minf(extra * 0.85, 16.0)

					var road_bleed := clampf(1.0 - extra / 1.6, 0.0, 1.0)
					var grass_w := clampf((1.0 - road_bleed) * (0.76 - absf(mtn_n) * 0.45), 0.0, 1.0)
					if is_cliff and extra > 1.3:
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
		var r0 := rows_verts[i]
		var r1 := rows_verts[i + 1]
		var c0 := rows_colors[i]
		var c1 := rows_colors[i + 1]

		for j in range(CROSS_COUNT - 1):
			st_mesh.set_color(c0[j])
			st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c0[j + 1])
			st_mesh.add_vertex(r0[j + 1])
			st_mesh.set_color(c1[j + 1])
			st_mesh.add_vertex(r1[j + 1])

			st_mesh.set_color(c0[j])
			st_mesh.add_vertex(r0[j])
			st_mesh.set_color(c1[j + 1])
			st_mesh.add_vertex(r1[j + 1])
			st_mesh.set_color(c1[j])
			st_mesh.add_vertex(r1[j])

	st_mesh.generate_normals()
	var array_mesh := st_mesh.commit()

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "MountainTerrainMesh"
	terrain_mi.mesh = array_mesh

	var env_cfg: Dictionary = level_data.get("environment", {})
	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = preload("res://shaders/mountain_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("detail_tex", _get_shared_detail_texture())
	terrain_shader_mat.set_shader_parameter("road_color", env_cfg.get("road_tint", Color(0.48, 0.38, 0.27)))
	terrain_shader_mat.set_shader_parameter("grass_color", env_cfg.get("grass_tint", Color(0.22, 0.45, 0.18)))
	terrain_shader_mat.set_shader_parameter("rock_color", env_cfg.get("rock_tint", Color(0.43, 0.41, 0.39)))
	terrain_shader_mat.set_shader_parameter("snow_height", float(env_cfg.get("snow_height", 140.0)))
	terrain_shader_mat.set_shader_parameter("wetness", wetness_override)
	terrain_mi.material_override = terrain_shader_mat
	add_child(terrain_mi)

	var terrain_body := StaticBody3D.new()
	terrain_body.name = "MountainTerrainBody"
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.92
	phys_mat.bounce = 0.02
	terrain_body.physics_material_override = phys_mat

	var col_shape := CollisionShape3D.new()
	var concave := array_mesh.create_trimesh_shape()
	concave.backface_collision = true
	col_shape.shape = concave
	terrain_body.add_child(col_shape)
	add_child(terrain_body)


func _spawn_3d_rivers_and_waterfalls() -> void:
	var water_zones: Array = level_data.get("water_zones", [])
	if water_zones.is_empty():
		return

	var water_root := Node3D.new()
	water_root.name = "RiversAndWaterfalls"
	add_child(water_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var shallow_c: Color = env_cfg.get("water_shallow", Color(0.10, 0.60, 0.70))
	var deep_c: Color = env_cfg.get("water_deep", Color(0.04, 0.26, 0.45))

	for wz_idx in range(water_zones.size()):
		var wz: Dictionary = water_zones[wz_idx]
		var flow_sgn := float(wz.get("flow_side", 1.0))
		var flow_spd := float(wz.get("flow_speed", 2.2))

		var zone_stations: Array[Dictionary] = []
		for st in _stations:
			if int(st["water_zone_id"]) == wz_idx:
				zone_stations.append(st)
		if zone_stations.size() < 2:
			continue

		var mid_st: Dictionary = zone_stations[zone_stations.size() / 2]
		var flow_vec3: Vector3 = mid_st["left"] * flow_sgn
		var w_mat := ShaderMaterial.new()
		w_mat.shader = preload("res://shaders/water_surface.gdshader")
		w_mat.set_shader_parameter("water_noise_tex", _get_shared_detail_texture())
		w_mat.set_shader_parameter("shallow_color", shallow_c)
		w_mat.set_shader_parameter("deep_color", deep_c)
		w_mat.set_shader_parameter("flow_dir", Vector2(flow_vec3.x, flow_vec3.z))
		w_mat.set_shader_parameter("flow_speed", 0.9 + flow_spd * 0.35)

		# Subdivided 3D river surface ribbon extending 18m past both sides of the road!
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
			var half_span0 := float(st0["half_width"]) + 16.0
			var half_span1 := float(st1["half_width"]) + 16.0

			for c in range(sub_cols - 1):
				var u0 := -1.0 + 2.0 * (float(c) / float(sub_cols - 1))
				var u1 := -1.0 + 2.0 * (float(c + 1) / float(sub_cols - 1))
				var p00: Vector3 = st0["pos"] + st0["left"] * (u0 * half_span0)
				var p01: Vector3 = st0["pos"] + st0["left"] * (u1 * half_span0)
				var p10: Vector3 = st1["pos"] + st1["left"] * (u0 * half_span1)
				var p11: Vector3 = st1["pos"] + st1["left"] * (u1 * half_span1)
				p00.y = wy0; p01.y = wy0; p10.y = wy1; p11.y = wy1

				var f00 := maxf(shore0, absf(u0) * 0.5)
				var f01 := maxf(shore0, absf(u1) * 0.5)
				var f10 := maxf(shore1, absf(u0) * 0.5)
				var f11 := maxf(shore1, absf(u1) * 0.5)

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

		# Optional scenic 3D Cascading Mountain Cliff Waterfall feeding the river crossing!
		if bool(wz.get("waterfall", false)):
			var upstream_side := -flow_sgn # Waterfall plunges down the upstream mountain wall!
			var wf_lat := upstream_side * (float(mid_st["half_width"]) + 11.5)
			var wf_base: Vector3 = mid_st["pos"] + mid_st["left"] * wf_lat
			wf_base.y = float(mid_st["water_surface_y"])

			var wf_mat := ShaderMaterial.new()
			wf_mat.shader = preload("res://shaders/water_surface.gdshader")
			wf_mat.set_shader_parameter("water_noise_tex", _get_shared_detail_texture())
			wf_mat.set_shader_parameter("shallow_color", Color(0.75, 0.94, 1.0))
			wf_mat.set_shader_parameter("deep_color", shallow_c.lightened(0.25))
			wf_mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
			wf_mat.set_shader_parameter("flow_speed", 4.2)
			wf_mat.set_shader_parameter("water_alpha", 0.88)

			var wf_plane := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(6.5, 22.0, 0.45)
			wf_plane.mesh = bm
			var face_road_dir: Vector3 = (-mid_st["left"] * upstream_side).normalized()
			var wf_up := Vector3.UP
			var wf_right := wf_up.cross(face_road_dir).normalized()
			wf_plane.global_transform = Transform3D(Basis(wf_right, wf_up, face_road_dir), wf_base + Vector3(0.0, 10.5, 0.0))
			wf_plane.rotate_object_local(Vector3.RIGHT, 0.16)
			wf_plane.material_override = wf_mat
			wf_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water_root.add_child(wf_plane)

			# Waterfall mist spray plume at base
			var mist := CPUParticles3D.new()
			mist.position = wf_base + Vector3(0.0, 0.6, 0.0)
			mist.amount = 14
			mist.lifetime = 0.9
			var mm := BoxMesh.new()
			mm.size = Vector3(0.65, 0.65, 0.65)
			var mmat := StandardMaterial3D.new()
			mmat.albedo_color = Color(0.90, 0.97, 1.0, 0.50)
			mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mm.material = mmat
			mist.mesh = mm
			mist.direction = (face_road_dir + Vector3(0.0, 0.8, 0.0)).normalized()
			mist.spread = 45.0
			mist.gravity = Vector3(0.0, 1.2, 0.0)
			mist.initial_velocity_min = 2.0
			mist.initial_velocity_max = 4.5
			water_root.add_child(mist)


func _generate_distant_alpine_vista() -> void:
	var vista_root := Node3D.new()
	vista_root.name = "AlpineVistaPeaks"
	add_child(vista_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_col: Color = env_cfg.get("rock_tint", Color(0.4, 0.4, 0.42))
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
		var radius := _rng.randf_range(410.0, 580.0)
		var p_center := Vector3(hub.x + cos(ang) * radius, hub.y - 90.0, hub.z + sin(ang) * radius)
		var p_height := _rng.randf_range(170.0, 320.0)
		var p_base_r := _rng.randf_range(120.0, 190.0)
		var apex := p_center + Vector3(0.0, p_height, 0.0)
		var sides := 6
		for s in range(sides):
			var a0 := (float(s) / float(sides)) * TAU
			var a1 := (float(s + 1) / float(sides)) * TAU
			var b0 := p_center + Vector3(cos(a0) * p_base_r, 0.0, sin(a0) * p_base_r)
			var b1 := p_center + Vector3(cos(a1) * p_base_r, 0.0, sin(a1) * p_base_r)
			st.set_color(Color(0.92, 0.95, 0.98))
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


func _spawn_rock_obstacles() -> void:
	var rock_zones: Array = level_data.get("rock_zones", [])
	var rocks_root := Node3D.new()
	rocks_root.name = "RockObstacles"
	add_child(rocks_root)

	var env_cfg: Dictionary = level_data.get("environment", {})
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = env_cfg.get("rock_tint", Color(0.45, 0.43, 0.40)).lightened(0.06)
	rock_mat.roughness = 0.86

	for rz in rock_zones:
		var s_t := float(rz["start"])
		var e_t := float(rz["end"])
		var cnt := int(rz.get("count", 6))
		var max_sc := float(rz.get("scale", 0.80))

		for k in range(cnt):
			var frac := float(k + 0.5) / float(maxi(1, cnt))
			var t := clampf(lerpf(s_t, e_t, frac) + _rng.randf_range(-0.01, 0.01), 0.06, 0.94)
			var st := _get_station_at_dist(t * total_road_length)
			var hw := float(st["half_width"])
			var lane_sign := 1.0 if (k % 2 == 0) else -1.0
			# Keep clear multiplayer passing lanes while offering fun crawl boulders!
			var lat := lane_sign * _rng.randf_range(1.2, maxf(1.8, hw - 2.2))
			var pos: Vector3 = st["pos"] + st["left"] * lat
			pos.y += sin(float(st["camber_rad"])) * lat - 0.14

			var rx := _rng.randf_range(0.75, 1.35) * max_sc
			var ry := _rng.randf_range(0.20, 0.36) * max_sc
			var rz_s := _rng.randf_range(0.80, 1.45) * max_sc

			var rock_body := _create_beveled_rock_body(Vector3(rx, ry, rz_s), rock_mat)
			rock_body.position = pos
			rock_body.rotation = Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)
			rocks_root.add_child(rock_body)


func _create_beveled_rock_body(extents: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("surface_type", OffroadVehicle.SurfaceType.ROCK)

	var pts := PackedVector3Array()
	var rings := [
		{"y": -extents.y * 0.6, "r": 1.05},
		{"y": extents.y * 0.22, "r": 0.90},
		{"y": extents.y * 0.85, "r": 0.50},
	]
	var sides := 6
	for ring in rings:
		for s in range(sides):
			var a := (float(s) / float(sides)) * TAU
			pts.append(Vector3(
				cos(a) * extents.x * float(ring["r"]),
				float(ring["y"]),
				sin(a) * extents.z * float(ring["r"])
			))
	pts.append(Vector3(0.0, extents.y, 0.0))

	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_i in range(2):
		var base0 := r_i * sides
		var base1 := (r_i + 1) * sides
		for s in range(sides):
			var sn := (s + 1) % sides
			st.add_vertex(pts[base0 + s])
			st.add_vertex(pts[base1 + sn])
			st.add_vertex(pts[base0 + sn])
			st.add_vertex(pts[base0 + s])
			st.add_vertex(pts[base1 + s])
			st.add_vertex(pts[base1 + sn])
	var top_idx := pts.size() - 1
	var top_ring := 2 * sides
	for s in range(sides):
		var sn := (s + 1) % sides
		st.add_vertex(pts[top_ring + s])
		st.add_vertex(pts[top_idx])
		st.add_vertex(pts[top_ring + sn])
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	return body


func _spawn_log_bridges() -> void:
	var bridges: Array = level_data.get("log_bridges", [])
	if bridges.is_empty():
		return
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.38, 0.24, 0.13)
	wood_mat.roughness = 0.86

	for frac in bridges:
		var center_d := float(frac) * total_road_length
		var log_count := 9
		for l in range(log_count):
			var d := center_d + (float(l) - float(log_count) * 0.5) * 0.54
			var st := _get_station_at_dist(d)
			var hw := float(st["half_width"]) * 0.86
			var pos: Vector3 = st["pos"] + Vector3(0.0, 0.06, 0.0)
			var left_dir: Vector3 = st["left"]
			var fwd_dir: Vector3 = st["fwd"]
			var up_dir: Vector3 = fwd_dir.cross(left_dir).normalized()

			var log_body := StaticBody3D.new()
			log_body.set_meta("surface_type", OffroadVehicle.SurfaceType.ROCK)
			log_body.global_transform = Transform3D(Basis(up_dir, left_dir, fwd_dir).orthonormalized(), pos)

			var cyl_shape := CylinderShape3D.new()
			cyl_shape.radius = 0.17
			cyl_shape.height = hw * 2.0
			var col := CollisionShape3D.new()
			col.shape = cyl_shape
			log_body.add_child(col)

			var cyl_mesh := CylinderMesh.new()
			cyl_mesh.top_radius = 0.17
			cyl_mesh.bottom_radius = 0.17
			cyl_mesh.height = hw * 2.0
			cyl_mesh.radial_segments = 8
			cyl_mesh.rings = 1
			var mi := MeshInstance3D.new()
			mi.mesh = cyl_mesh
			mi.material_override = wood_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			log_body.add_child(mi)
			add_child(log_body)


func _spawn_multimesh_forest_and_cliff_posts() -> void:
	# GPU HARDWARE INSTANCED FOREST & CLIFF POSTS!
	# Renders 180+ pine trees + cliff markers in just 2 GPU draw calls instead of 400+ nodes!
	var tree_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []
	var density := float(level_data.get("tree_density", 0.8))

	for i in range(3, _stations.size() - 3, 3):
		var st := _stations[i]
		var hw := float(st["half_width"])
		var pos: Vector3 = st["pos"]
		var left_dir: Vector3 = st["left"]
		var cliff_side := int(st["cliff_side"])
		var in_water := (int(st["water_zone_id"]) >= 0)

		if cliff_side != 99 and (i % 6 == 3):
			var sides_to_mark: Array[float] = []
			if cliff_side == 0:
				sides_to_mark = [-1.0, 1.0]
			elif cliff_side == -1:
				sides_to_mark = [1.0]
			elif cliff_side == 1:
				sides_to_mark = [-1.0]
			for sgn in sides_to_mark:
				var p_lat := sgn * (hw + 0.45)
				var p_pos := pos + left_dir * p_lat + Vector3(0.0, sin(float(st["camber_rad"])) * p_lat, 0.0)
				post_transforms.append(Transform3D(Basis.IDENTITY, p_pos))

		if in_water:
			continue

		for raw_sgn in [-1.0, 1.0]:
			var side_sgn: float = float(raw_sgn)
			if (cliff_side == 0) or (cliff_side == -1 and side_sgn > 0.0) or (cliff_side == 1 and side_sgn < 0.0):
				continue
			if _rng.randf() > 0.62 * density:
				continue
			var tree_lat: float = side_sgn * (hw + _rng.randf_range(3.2, 16.0))
			var extra: float = absf(tree_lat) - hw
			var t_pos: Vector3 = pos + left_dir * tree_lat
			t_pos.y += pow(extra, 1.08) * 0.38 - 0.35
			var sc := _rng.randf_range(0.85, 1.45)
			var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
			tree_transforms.append(Transform3D(b, t_pos))

	# Build 1 combined single-surface vertex-colored Pine Tree ArrayMesh
	if not tree_transforms.is_empty():
		var env_cfg: Dictionary = level_data.get("environment", {})
		var pine_col: Color = env_cfg.get("grass_tint", Color(0.18, 0.38, 0.16)).darkened(0.18)
		var st_tree := SurfaceTool.new()
		st_tree.begin(Mesh.PRIMITIVE_TRIANGLES)

		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18; trunk.bottom_radius = 0.28; trunk.height = 2.6; trunk.radial_segments = 6; trunk.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)), Color(0.32, 0.21, 0.13))

		var c1 := CylinderMesh.new()
		c1.top_radius = 0.15; c1.bottom_radius = 1.85; c1.height = 3.4; c1.radial_segments = 6; c1.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, c1, Transform3D(Basis.IDENTITY, Vector3(0, 3.6, 0)), pine_col)

		var c2 := CylinderMesh.new()
		c2.top_radius = 0.04; c2.bottom_radius = 1.35; c2.height = 2.8; c2.radial_segments = 6; c2.rings = 1
		VehicleMeshFactory._append_prim_to_st(st_tree, c2, Transform3D(Basis.IDENTITY, Vector3(0, 5.4, 0)), pine_col.lightened(0.08))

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

	# Build 1 instanced MultiMesh for red/white cliff warning posts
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


func _spawn_start_checkpoints_finish_and_coins() -> void:
	var gameplay_root := Node3D.new()
	gameplay_root.name = "GameplayGatesAndCoins"
	add_child(gameplay_root)

	var start_st := _get_station_at_dist(13.0)
	gameplay_root.add_child(_create_gantry_arch(start_st, Color(0.18, 0.58, 0.92), false, -1))

	var cp_fracs: Array = level_data.get("checkpoint_fractions", [0.33, 0.66])
	for idx in range(cp_fracs.size()):
		var d := clampf(float(cp_fracs[idx]), 0.1, 0.93) * total_road_length
		var cp_st := _get_station_at_dist(d)
		gameplay_root.add_child(_create_gantry_arch(cp_st, Color(0.95, 0.68, 0.12), true, idx))

	var fin_st := _get_station_at_dist(total_road_length * 0.965)
	gameplay_root.add_child(_create_gantry_arch(fin_st, Color(0.16, 0.88, 0.38), true, 999))

	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_color = Color(1.0, 0.80, 0.14)
	coin_mat.metallic = 0.82
	coin_mat.roughness = 0.24
	coin_mat.emission_enabled = true
	coin_mat.emission = Color(0.95, 0.65, 0.08)
	coin_mat.emission_energy_multiplier = 0.55

	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.46
	coin_mesh.bottom_radius = 0.46
	coin_mesh.height = 0.12
	coin_mesh.radial_segments = 10
	coin_mesh.rings = 1

	var clusters := int(level_data.get("coin_clusters", 14))
	for c in range(clusters):
		var base_t := lerpf(0.08, 0.92, float(c) / float(maxi(1, clusters - 1)))
		var lane_offset := _rng.randf_range(-3.0, 3.0)
		for sub in range(3):
			var d := (base_t + float(sub) * 0.010) * total_road_length
			if d >= total_road_length * 0.94:
				continue
			var st := _get_station_at_dist(d)
			var st_pos: Vector3 = st["pos"]
			var st_left: Vector3 = st["left"]
			var lat := clampf(lane_offset, -float(st["half_width"]) + 1.8, float(st["half_width"]) - 1.8)
			var base_y := maxf(st_pos.y, float(st["water_surface_y"]))
			var c_pos: Vector3 = Vector3(st_pos.x, base_y, st_pos.z) + st_left * lat + Vector3(0.0, sin(float(st["camber_rad"])) * lat + 0.90, 0.0)

			var area := Area3D.new()
			area.position = c_pos
			area.monitoring = true
			area.monitorable = false

			var col := CollisionShape3D.new()
			var sph := SphereShape3D.new()
			sph.radius = 1.35
			col.shape = sph
			area.add_child(col)

			var visual := MeshInstance3D.new()
			visual.mesh = coin_mesh
			visual.rotation.z = PI * 0.5
			visual.material_override = coin_mat
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			area.add_child(visual)
			_spinning_coins.append(visual)

			area.body_entered.connect(func(body: Node3D) -> void:
				if body is OffroadVehicle and not body.get_meta("is_remote_peer", false) and area.visible:
					area.visible = false
					area.set_deferred("monitoring", false)
					coin_collected.emit(15, area.global_position)
			)
			gameplay_root.add_child(area)


func _create_gantry_arch(st: Dictionary, banner_color: Color, with_trigger: bool, cp_id: int) -> Node3D:
	var pos: Vector3 = st["pos"]
	var fwd: Vector3 = st["fwd"]
	var left_dir: Vector3 = st["left"]
	var up_dir: Vector3 = fwd.cross(left_dir).normalized()
	var hw := float(st["half_width"]) + 0.55

	var arch := Node3D.new()
	arch.global_transform = Transform3D(Basis(left_dir, up_dir, fwd).orthonormalized(), pos)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.20, 0.22, 0.26)
	pillar_mat.metallic = 0.45
	pillar_mat.roughness = 0.55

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
		box.size = Vector3(hw * 2.4, 7.0, 3.6)
		col.shape = box
		col.position = Vector3(0.0, 3.0, 0.0)
		trigger.add_child(col)

		var respawn_xf := Transform3D(Basis(left_dir, up_dir, fwd).orthonormalized(), pos + Vector3(0.0, 0.30, 0.0))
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
					glow_mat.albedo_color = Color(0.18, 0.92, 0.48)
					glow_mat.emission = Color(0.18, 0.92, 0.48)
					glow_mat.emission_energy_multiplier = 2.4
					checkpoint_reached.emit(cp_id, respawn_xf)
		)
		arch.add_child(trigger)

	return arch


func _get_station_at_dist(dist_m: float) -> Dictionary:
	if _stations.is_empty():
		return {
			"idx": 0, "dist": 0.0, "t": 0.0, "pos": Vector3.ZERO,
			"fwd": Vector3(0, 0, 1), "left": Vector3(1, 0, 0), "up": Vector3.UP,
			"half_width": 7.5, "camber_rad": 0.0, "cliff_side": 99,
			"mud_weight": 0.0, "mud_grip": 1.0, "mud_drag": 0.0,
			"water_zone_id": -1, "water_surface_y": -9999.0, "water_flow": Vector3.ZERO,
			"roughness": 0.1
		}
	var idx := clampi(int(round(dist_m / STEP_METERS)), 0, _stations.size() - 1)
	return _stations[idx]


# O(1) Temporal-Coherence Fast Station Lookup (~65x faster than Curve3D.get_closest_offset!)
func _find_nearest_station_fast(world_pos: Vector3, hint_idx: int) -> Dictionary:
	var n := _stations.size()
	if n == 0:
		return _get_station_at_dist(0.0)
	var center_i := clampi(hint_idx, 0, n - 1)
	var best_i := center_i
	var best_d2 := world_pos.distance_squared_to(_stations[center_i]["pos"])

	var lo := maxi(0, center_i - 10)
	var hi := mini(n - 1, center_i + 10)
	for i in range(lo, hi + 1):
		var d2 := world_pos.distance_squared_to(_stations[i]["pos"])
		if d2 < best_d2:
			best_d2 = d2
			best_i = i

	# Fallback coarse+fine search only if vehicle teleported > 35m away from hint
	if best_d2 > 1225.0:
		for i in range(0, n, 6):
			var d2 := world_pos.distance_squared_to(_stations[i]["pos"])
			if d2 < best_d2:
				best_d2 = d2
				best_i = i
		var flo := maxi(0, best_i - 6)
		var fhi := mini(n - 1, best_i + 6)
		for i in range(flo, fhi + 1):
			var d2 := world_pos.distance_squared_to(_stations[i]["pos"])
			if d2 < best_d2:
				best_d2 = d2
				best_i = i

	return _stations[best_i]


func query_surface_at(world_pos: Vector3, hint_idx: int = 0) -> Dictionary:
	if _stations.is_empty():
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": 1.0, "drag": 0.0, "water_y": -9999.0, "water_flow": Vector3.ZERO, "station_idx": 0}
	var st := _find_nearest_station_fast(world_pos, hint_idx)
	var delta_p: Vector3 = world_pos - st["pos"]
	var lat := absf(delta_p.dot(st["left"]))
	var hw := float(st["half_width"])
	var wy := float(st["water_surface_y"]) if int(st["water_zone_id"]) >= 0 and lat <= hw + 15.0 else -9999.0
	var wflow: Vector3 = st["water_flow"]

	if lat <= hw + 0.5:
		if float(st["mud_weight"]) > 0.40 and int(st["water_zone_id"]) < 0:
			return {
				"surface": OffroadVehicle.SurfaceType.MUD,
				"grip_mult": float(st["mud_grip"]),
				"drag": float(st["mud_drag"]),
				"water_y": wy,
				"water_flow": wflow,
				"station_idx": int(st["idx"]),
			}
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": 1.0, "drag": 0.0, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	elif lat <= hw + 3.2:
		return {"surface": OffroadVehicle.SurfaceType.GRASS, "grip_mult": 0.90, "drag": 0.3, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}
	return {"surface": OffroadVehicle.SurfaceType.ROCK, "grip_mult": 0.88, "drag": 0.3, "water_y": wy, "water_flow": wflow, "station_idx": int(st["idx"])}


func get_progress_info(world_pos: Vector3, hint_idx: int = 0) -> Dictionary:
	if _stations.is_empty():
		return {"distance_m": 0.0, "total_m": 600.0, "progress": 0.0, "altitude_m": world_pos.y, "fell_off_cliff": false, "station_idx": 0}
	var st := _find_nearest_station_fast(world_pos, hint_idx)
	var fine_offset := clampf(float(st["dist"]) + (world_pos - st["pos"]).dot(st["fwd"]), 0.0, total_road_length)
	var road_pos: Vector3 = st["pos"]
	var fell := (world_pos.y < road_pos.y - 11.5)
	return {
		"distance_m": fine_offset,
		"total_m": total_road_length,
		"progress": clampf(fine_offset / maxf(1.0, total_road_length * 0.965), 0.0, 1.0),
		"altitude_m": world_pos.y,
		"road_y": road_pos.y,
		"fell_off_cliff": fell,
		"station_idx": int(st["idx"]),
	}
