class_name TrafficAndObstacles
extends Node3D

# v4.0 AAA Moving AI Traffic & Interactive Physics Racing Obstacles System:
# - Pooled AI Traffic Vehicles (Sedans, Sport Coupes, SUVs, Cargo Trucks) driving smoothly along
#   forward & oncoming highway lanes with headlights, taillights, real AnimatableBody3D collision,
#   and object-pooled recycling around the player for 60 FPS Android performance!
# - Map-authentic Racing Hazards & Knockable Physics Props: Construction zones, Roadblock chicanes,
#   Knockable RigidBody3D barrels & cones (sleeping until hit!), Fallen trees, and Rockfalls.

var terrain_builder: MountainTerrainBuilder
var player_vehicle: OffroadVehicle
var level_data: Dictionary = {}
var is_multiplayer: bool = false

var _traffic_pool: Array[Dictionary] = []
var _stations: Array[Dictionary] = []
var _apron_offset: int = 0
var _race_len: float = 1200.0
var _total_len: float = 1200.0
var _is_loop: bool = false
var _rng: RandomNumberGenerator


func setup(t_builder: MountainTerrainBuilder, player: OffroadVehicle, l_data: Dictionary, mp_active: bool = false) -> void:
	terrain_builder = t_builder
	player_vehicle = player
	level_data = l_data
	is_multiplayer = mp_active

	for c in get_children():
		c.queue_free()
	_traffic_pool.clear()

	if terrain_builder == null:
		return
	_stations = terrain_builder.get_stations()
	_apron_offset = terrain_builder.get_apron_offset()
	_race_len = terrain_builder.race_route_length
	_total_len = terrain_builder.total_road_length
	_is_loop = terrain_builder.free_roam_mode

	_rng = RandomNumberGenerator.new()
	_rng.seed = int(level_data.get("seed", 1234)) + 8888

	_spawn_map_obstacles_and_interactive_props()
	if not is_multiplayer:
		_spawn_pooled_moving_traffic()


func _spawn_pooled_moving_traffic() -> void:
	var density := clampf(float(level_data.get("traffic_density", 0.65)), 0.0, 1.2)
	if density <= 0.05 or _stations.size() < 20:
		return

	var q := "auto"
	if GameState != null:
		q = String(GameState.settings.get("graphics_quality", "auto"))
	var q_mult := 0.65 if q in ["turbo", "low"] else (1.15 if q in ["high", "ultra"] else 0.90)
	var vehicle_count := clampi(int(roundf(10.0 * density * q_mult)), 4, 14)
	var is_night := bool(level_data.get("is_night", false))

	var paint_palette: Array[Color] = [
		Color(0.88, 0.90, 0.94),
		Color(0.16, 0.48, 0.88),
		Color(0.86, 0.18, 0.16),
		Color(0.94, 0.72, 0.12),
		Color(0.20, 0.22, 0.26),
		Color(0.14, 0.72, 0.54),
	]

	var traffic_root := Node3D.new()
	traffic_root.name = "PooledMovingTraffic"
	add_child(traffic_root)

	var traffic_phys_mat := PhysicsMaterial.new()
	traffic_phys_mat.friction = 0.04
	traffic_phys_mat.bounce = 0.14

	for i in range(vehicle_count):
		var v_kind := i % 4 # 0=Sport Coupe, 1=Sedan, 2=SUV/Van, 3=Cargo Truck
		var dir_sign := 1.0 if (i % 2 == 0) else -1.0 # +1 = same direction (right lane), -1 = oncoming (left lane)
		var base_speed_mps := _rng.randf_range(11.5, 17.5) if v_kind < 3 else _rng.randf_range(9.5, 13.5)
		var dist_m := lerpf(65.0, _total_len - 55.0, float(i) / float(maxi(1, vehicle_count)))
		var lane_frac := 0.48 if not bool(level_data.get("multi_lanes", false)) else (0.36 if (i % 4 < 2) else 0.68)
		var paint_c: Color = paint_palette[i % paint_palette.size()]

		var body := AnimatableBody3D.new()
		body.name = "TrafficVehicle_%d" % i
		body.sync_to_physics = true
		body.physics_material_override = traffic_phys_mat

		var dims := Vector3(1.92, 1.38, 4.35)
		if v_kind == 0:
			dims = Vector3(1.96, 1.22, 4.45)
		elif v_kind == 2:
			dims = Vector3(2.05, 1.72, 4.70)
		elif v_kind == 3:
			dims = Vector3(2.35, 2.65, 6.40)

		# Smooth horizontal CapsuleShape3D prevents sharp 90° box corners from ever snagging or wedging player wheels!
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = dims.x * 0.44
		cap.height = maxf(dims.z * 0.92, cap.radius * 2.1)
		col.shape = cap
		col.rotation.x = PI * 0.5
		col.position = Vector3(0.0, 0.48 + cap.radius * 0.55, 0.0)
		body.add_child(col)

		var mesh_mi := _build_traffic_vehicle_mesh(v_kind, dims, paint_c, is_night)
		body.add_child(mesh_mi)
		traffic_root.add_child(body)

		var entry := {
			"body": body,
			"col": col,
			"mesh": mesh_mi,
			"half_len": dims.z * 0.5,
			"dist": dist_m,
			"dir": dir_sign,
			"speed": base_speed_mps,
			"lane_frac": lane_frac,
			"nudge_lat": 0.0,
			"knock_lat_vel": 0.0,
			"knock_fwd_vel": 0.0,
			"hit_yaw": 0.0,
			"ghost_timer": 0.0,
			"impact_delay": 0.0,
		}
		_traffic_pool.append(entry)
		_position_traffic_vehicle(entry)


func _build_traffic_vehicle_mesh(v_kind: int, dims: Vector3, paint_c: Color, is_night: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.08, 0.09, 0.11)
	var glass := Color(0.10, 0.16, 0.24)
	var head_c := Color(1.0, 0.97, 0.86) if not is_night else Color(1.0, 1.0, 0.95)
	var tail_c := Color(0.98, 0.12, 0.10)

	# Lower body shell
	var lower_h := dims.y * (0.46 if v_kind < 3 else 0.34)
	VehicleMeshFactory._st_box(st, Vector3(dims.x, lower_h, dims.z), Vector3(0.0, 0.24 + lower_h * 0.5, 0.0), paint_c)
	# Bumpers
	VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.96, 0.24, dims.z + 0.10), Vector3(0.0, 0.32, 0.0), dark)

	if v_kind == 3:
		# Cargo box truck cab + high rear container box!
		VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.92, dims.y * 0.52, dims.z * 0.28), Vector3(0.0, 0.24 + lower_h + dims.y * 0.24, dims.z * 0.32), paint_c)
		VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.86, dims.y * 0.26, dims.z * 0.30), Vector3(0.0, 0.24 + lower_h + dims.y * 0.30, dims.z * 0.33), glass)
		VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.98, dims.y * 0.68, dims.z * 0.66), Vector3(0.0, 0.24 + lower_h + dims.y * 0.32, -dims.z * 0.16), Color(0.90, 0.92, 0.95))
	else:
		var cab_len := dims.z * (0.48 if v_kind <= 1 else 0.64)
		var cab_h := dims.y - lower_h
		var cab_z := -0.15 if v_kind <= 1 else -0.22
		VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.82, cab_h, cab_len), Vector3(0.0, 0.24 + lower_h + cab_h * 0.48, cab_z), paint_c.darkened(0.06))
		VehicleMeshFactory._st_box(st, Vector3(dims.x * 0.84, cab_h * 0.68, cab_len * 0.86), Vector3(0.0, 0.24 + lower_h + cab_h * 0.46, cab_z), glass)

	# 4 Wheels
	var wheel_cyl := CylinderMesh.new()
	wheel_cyl.top_radius = 0.36; wheel_cyl.bottom_radius = 0.36; wheel_cyl.height = 0.26; wheel_cyl.radial_segments = 8
	var wx := dims.x * 0.48
	var wz := dims.z * 0.33
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(sx * wx, 0.36, sz * wz))
			VehicleMeshFactory._append_prim_to_st(st, wheel_cyl, w_xf, dark)

	# Bright Headlights (+Z front) & Red Taillights (-Z rear)
	for sx in [-1.0, 1.0]:
		VehicleMeshFactory._st_box(st, Vector3(0.36, 0.16, 0.08), Vector3(sx * dims.x * 0.34, 0.58, dims.z * 0.50 + 0.03), head_c)
		VehicleMeshFactory._st_box(st, Vector3(0.40, 0.16, 0.08), Vector3(sx * dims.x * 0.34, 0.62, -dims.z * 0.50 - 0.03), tail_c)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.45
	mat.roughness = 0.30
	st.generate_normals()
	st.set_material(mat)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = 340.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _physics_process(delta: float) -> void:
	if _traffic_pool.is_empty() or terrain_builder == null:
		return

	var player_dist := 0.0
	var player_pos := Vector3.ZERO
	if player_vehicle != null and is_instance_valid(player_vehicle):
		player_pos = player_vehicle.global_position
		var p_info := terrain_builder.get_progress_info(player_pos, player_vehicle.station_hint_idx)
		player_dist = float(p_info.get("distance_m", 0.0))

	for entry in _traffic_pool:
		var dir_s := float(entry["dir"])
		var spd := float(entry["speed"])
		var body := entry["body"] as AnimatableBody3D
		var col := entry["col"] as CollisionShape3D
		if body == null or not is_instance_valid(body):
			continue

		var d2_to_player := body.global_position.distance_squared_to(player_pos)
		var ghost_t := float(entry["ghost_timer"])
		var imp_delay := float(entry["impact_delay"])

		if imp_delay > 0.0:
			imp_delay -= delta
			entry["impact_delay"] = imp_delay
			if imp_delay <= 0.0 and col != null:
				# Disable collider right after initial physical crash thump so traffic NEVER pins, wedges, or bulldozes player!
				col.disabled = true

		if ghost_t > 0.0:
			ghost_t = maxf(0.0, ghost_t - delta)
			entry["ghost_timer"] = ghost_t
			if ghost_t <= 0.0 and d2_to_player > 42.0 and col != null:
				col.disabled = false
		elif col != null and col.disabled and d2_to_player > 42.0:
			col.disabled = false

		# Detect crash proximity & trigger Asphalt-style knock-aside + emergency stop!
		var hit_r := float(entry["half_len"]) + 2.35
		if player_vehicle != null and ghost_t <= 0.0 and d2_to_player < hit_r * hit_r:
			var st_hit := _sample_station_by_dist(float(entry["dist"]))
			var left_hit: Vector3 = st_hit["left"]
			var fwd_hit: Vector3 = st_hit["fwd"]
			var rel_vec := body.global_position - player_pos
			var rel_lat := rel_vec.dot(left_hit)
			var rel_long := rel_vec.dot(fwd_hit)
			if absf(rel_lat) < 2.25 and absf(rel_long) < hit_r:
				# Push traffic car decisively toward outer shoulder away from player!
				var push_side := signf(rel_lat)
				if absf(push_side) < 0.1:
					push_side = -dir_s # Outer shoulder side
				var p_spd := maxf(6.0, player_vehicle.speed_mps)
				entry["knock_lat_vel"] = push_side * (8.5 + p_spd * 0.35)
				entry["knock_fwd_vel"] = clampf(player_vehicle.linear_velocity.dot(fwd_hit) * 0.75, -14.0, 22.0)
				entry["hit_yaw"] = push_side * 0.42
				entry["ghost_timer"] = 2.4
				entry["impact_delay"] = 0.045
				if player_vehicle.is_nitro_active:
					player_vehicle.add_nitro(15.0)

		# Proactive oncoming traffic swerve when player is in oncoming lane within 30m!
		if player_vehicle != null and ghost_t <= 0.0 and dir_s < 0.0 and d2_to_player < 900.0 and d2_to_player > 25.0:
			var st_ev := _sample_station_by_dist(float(entry["dist"]))
			var rel_lat_ev := (body.global_position - player_pos).dot(st_ev["left"] as Vector3)
			if absf(rel_lat_ev) < 2.8:
				var swerve_dir := 1.0 if rel_lat_ev >= -0.2 else -1.0
				entry["nudge_lat"] = lerpf(float(entry["nudge_lat"]), swerve_dir * 2.2, minf(1.0, delta * 3.5))

		var k_lat := float(entry["knock_lat_vel"])
		var k_fwd := float(entry["knock_fwd_vel"])
		entry["nudge_lat"] = clampf(float(entry["nudge_lat"]) + k_lat * delta, -4.6, 4.6)
		entry["knock_lat_vel"] = lerpf(k_lat, 0.0, minf(1.0, delta * 4.5))
		entry["knock_fwd_vel"] = lerpf(k_fwd, 0.0, minf(1.0, delta * 3.8))
		entry["hit_yaw"] = lerpf(float(entry["hit_yaw"]), 0.0, minf(1.0, delta * 3.2))

		if ghost_t <= 0.0:
			entry["nudge_lat"] = lerpf(float(entry["nudge_lat"]), 0.0, minf(1.0, delta * 1.6))

		# When recently hit (ghost_t > 0), stop traffic engine drive so oncoming cars NEVER push into player!
		var eff_drive := (dir_s * spd) if ghost_t <= 0.0 else 0.0
		if ghost_t <= 0.0 and d2_to_player < 49.0 and dir_s < 0.0:
			eff_drive *= 0.25 # Oncoming driver brakes hard when close!

		var d_new := float(entry["dist"]) + (eff_drive + k_fwd) * delta

		if _is_loop:
			d_new = fposmod(d_new, _total_len)
			if player_vehicle != null and ghost_t <= 0.0:
				var rel_d := fposmod(d_new - player_dist + _total_len * 0.5, _total_len) - _total_len * 0.5
				if rel_d < -160.0:
					d_new = fposmod(player_dist + _rng.randf_range(165.0, 265.0), _total_len)
				elif rel_d > 300.0:
					d_new = fposmod(player_dist + _rng.randf_range(100.0, 195.0), _total_len)
		else:
			var max_active_d := _race_len + 180.0
			if player_vehicle != null and ghost_t <= 0.0:
				if d_new < player_dist - 150.0:
					d_new = clampf(player_dist + _rng.randf_range(160.0, 260.0), 55.0, max_active_d)
				elif d_new > player_dist + 290.0:
					d_new = clampf(player_dist + _rng.randf_range(95.0, 185.0), 55.0, max_active_d)

			if d_new > max_active_d:
				d_new = 55.0
			elif d_new < 50.0:
				d_new = max_active_d - 10.0

		entry["dist"] = d_new
		_position_traffic_vehicle(entry)


func _sample_station_by_dist(dist_m: float) -> Dictionary:
	var eff_d := fposmod(dist_m, _total_len) if _is_loop else dist_m
	var f_idx := clampf(float(_apron_offset) + eff_d / MountainTerrainBuilder.STEP_METERS, 0.0, float(_stations.size() - 1))
	var i0 := clampi(int(floor(f_idx)), 0, _stations.size() - 1)
	var i1 := clampi(i0 + 1, 0, _stations.size() - 1)
	var u := f_idx - float(i0)
	var s0 := _stations[i0]
	var s1 := _stations[i1]
	var p0 := Vector3(s0["pos"].x, float(s0["deck_y"]), s0["pos"].z)
	var p1 := Vector3(s1["pos"].x, float(s1["deck_y"]), s1["pos"].z)
	var pos := p0.lerp(p1, u)
	var fwd := ((s0["fwd"] as Vector3).lerp(s1["fwd"] as Vector3, u)).normalized()
	if fwd.length_squared() < 0.1:
		fwd = Vector3(0, 0, 1)
	var left_v := Vector3.UP.cross(fwd).normalized()
	if left_v.length_squared() < 0.1:
		left_v = Vector3(1, 0, 0)
	var up_v := fwd.cross(left_v).normalized()
	var hw := lerpf(float(s0["half_width"]), float(s1["half_width"]), u)
	var camber := lerpf(float(s0["camber_rad"]), float(s1["camber_rad"]), u)
	var water_y := float(s0["water_surface_y"]) if int(s0["water_zone_id"]) >= 0 and int(s0["bridge_zone_id"]) < 0 else -9999.0
	return {"pos": pos, "fwd": fwd, "left": left_v, "up": up_v, "hw": hw, "camber": camber, "water_y": water_y}


func _position_traffic_vehicle(entry: Dictionary) -> void:
	var body := entry["body"] as AnimatableBody3D
	var st := _sample_station_by_dist(float(entry["dist"]))
	var dir_s := float(entry["dir"])
	var hw := float(st["hw"])
	# Right-hand traffic convention: forward (+1) drives on -left side; oncoming (-1) drives on +left side
	var lat := (-dir_s) * (hw * float(entry["lane_frac"])) + float(entry["nudge_lat"])
	lat = clampf(lat, -hw + 0.85, hw - 0.85)

	var pos: Vector3 = (st["pos"] as Vector3) + (st["left"] as Vector3) * lat
	pos.y += sin(float(st["camber"])) * lat
	if float(st["water_y"]) > pos.y:
		pos.y = maxf(pos.y, float(st["water_y"]) - 0.25)

	var car_fwd: Vector3 = (st["fwd"] as Vector3) * dir_s
	var car_left: Vector3 = (st["left"] as Vector3) * dir_s
	var car_up: Vector3 = (st["up"] as Vector3)
	var base_b := Basis(car_left, car_up, car_fwd).orthonormalized()
	var hit_yaw := float(entry.get("hit_yaw", 0.0))
	if absf(hit_yaw) > 0.001:
		base_b = base_b * Basis(Vector3.UP, hit_yaw)
	body.global_transform = Transform3D(base_b.orthonormalized(), pos)


func _spawn_map_obstacles_and_interactive_props() -> void:
	var obs_zones: Array = level_data.get("obstacle_zones", [])
	if obs_zones.is_empty() or _stations.size() < 16:
		return

	var obs_root := Node3D.new()
	obs_root.name = "InteractiveObstacles3D"
	add_child(obs_root)

	# Shared low-draw-call materials & meshes for knockable RigidBody3D barrels & cones!
	var barrel_mesh := _make_striped_barrel_mesh()
	var cone_mesh := _make_traffic_cone_mesh()
	var rock_mesh := _make_knockable_rock_mesh()

	for oz_idx in range(obs_zones.size()):
		var oz: Dictionary = obs_zones[oz_idx]
		var t := clampf(float(oz.get("t", 0.35)), 0.14, 0.88)
		var otype := String(oz.get("type", "construction"))
		var side_s := float(oz.get("side", 1.0))

		var st := _sample_station_by_dist(t * _race_len)
		# Keep bridges and deep water crossings obstacle-free so cars never get wedged on spans!
		if float(st["water_y"]) > -900.0:
			continue
		var hw := float(st["hw"])
		var base_pos: Vector3 = st["pos"]
		var fwd: Vector3 = st["fwd"]
		var left_v: Vector3 = st["left"]
		var up_v: Vector3 = st["up"]
		var b := Basis(left_v, up_v, fwd).orthonormalized()

		match otype:
			"construction":
				# Partial-lane Construction Zone Barrier (leaves >= 65% of road open!) + 4 Knockable Physics Barrels & Cones!
				var lat_c := side_s * (hw * 0.56)
				var p_bar := base_pos + left_v * lat_c + Vector3(0.0, sin(float(st["camber"])) * lat_c, 0.0)
				_spawn_static_barrier(obs_root, Transform3D(b, p_bar), Vector3(3.2, 1.15, 0.75), Color(0.98, 0.52, 0.08), true)
				for k in range(4):
					var c_pos := p_bar - fwd * (3.2 + float(k) * 2.4) - left_v * (side_s * float(k) * 0.35)
					_spawn_knockable_prop(obs_root, barrel_mesh if (k % 2 == 0) else cone_mesh, Vector3(0.58, 0.92, 0.58), c_pos, 18.0)

			"roadblock_chicane":
				# Staggered Left & Right Neon Racing Chicane Barriers + Center Knockable Barrels!
				var p1 := base_pos + left_v * (hw * 0.58)
				var p2 := base_pos - left_v * (hw * 0.58) + fwd * 14.0
				_spawn_static_barrier(obs_root, Transform3D(b, p1), Vector3(3.6, 1.20, 0.85), Color(0.10, 0.86, 1.0), true)
				_spawn_static_barrier(obs_root, Transform3D(b, p2), Vector3(3.6, 1.20, 0.85), Color(1.0, 0.18, 0.58), true)
				for k in range(3):
					_spawn_knockable_prop(obs_root, barrel_mesh, Vector3(0.60, 0.95, 0.60), p1 - left_v * (1.9 + float(k) * 0.55), 16.0)

			"fallen_tree":
				# Massive 3D Fallen Timber Tree Trunk intruding across outer 38% of off-road track!
				var p_tree := base_pos + left_v * (side_s * hw * 0.58)
				_spawn_fallen_tree_hazard(obs_root, Transform3D(b * Basis(Vector3.UP, side_s * 0.22), p_tree), hw * 0.72)

			"rockfall":
				# Mountain/Canyon Rockslide Shoulder Hazard + 3 Tumble-Physics Rocks!
				var p_rock := base_pos + left_v * (side_s * hw * 0.62)
				_spawn_rockfall_hazard(obs_root, Transform3D(b, p_rock))
				for k in range(3):
					var r_pos := p_rock - left_v * (side_s * (1.6 + float(k) * 0.9)) + fwd * (float(k - 1) * 2.2)
					_spawn_knockable_prop(obs_root, rock_mesh, Vector3(0.75, 0.65, 0.75), r_pos, 32.0)

			_:
				# Knockable Apex Slalom Barrels & Cones!
				for k in range(5):
					var s_pos := base_pos + left_v * (side_s * hw * 0.42) + fwd * (float(k - 2) * 3.2)
					_spawn_knockable_prop(obs_root, cone_mesh if (k % 2 == 0) else barrel_mesh, Vector3(0.55, 0.88, 0.55), s_pos, 14.0)


func _spawn_static_barrier(parent: Node3D, xf: Transform3D, sz: Vector3, stripe_col: Color, with_beacon: bool) -> void:
	var sb := StaticBody3D.new()
	sb.global_transform = xf
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	col.position = Vector3(0.0, sz.y * 0.5, 0.0)
	sb.add_child(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var sw := sz.x / float(segs)
	for i in range(segs):
		var xc := -sz.x * 0.5 + (float(i) + 0.5) * sw
		var c := stripe_col if (i % 2 == 0) else Color(0.94, 0.96, 0.99)
		VehicleMeshFactory._st_box(st, Vector3(sw, sz.y, sz.z), Vector3(xc, sz.y * 0.5, 0.0), c)
	if with_beacon:
		VehicleMeshFactory._st_box(st, Vector3(0.32, 0.28, 0.32), Vector3(0.0, sz.y + 0.14, 0.0), Color(1.0, 0.82, 0.12))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.48
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = 300.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	parent.add_child(sb)


func _spawn_fallen_tree_hazard(parent: Node3D, xf: Transform3D, trunk_len: float) -> void:
	var sb := StaticBody3D.new()
	sb.global_transform = xf
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(trunk_len, 1.05, 1.05)
	col.shape = box
	col.position = Vector3(0.0, 0.52, 0.0)
	sb.add_child(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = 0.52; cyl.top_radius = 0.34; cyl.height = trunk_len; cyl.radial_segments = 8
	VehicleMeshFactory._append_prim_to_st(st, cyl, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.48, 0.0)), Color(0.34, 0.22, 0.13))
	var crown := SphereMesh.new(); crown.radius = 1.35; crown.height = 2.1; crown.radial_segments = 7; crown.rings = 4
	VehicleMeshFactory._append_prim_to_st(st, crown, Transform3D(Basis.IDENTITY, Vector3(-trunk_len * 0.46, 0.95, 0.0)), Color(0.16, 0.46, 0.18))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.86
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = 280.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	parent.add_child(sb)


func _spawn_rockfall_hazard(parent: Node3D, xf: Transform3D) -> void:
	var sb := StaticBody3D.new()
	sb.global_transform = xf
	var col := CollisionShape3D.new()
	var sph_s := SphereShape3D.new()
	sph_s.radius = 1.45
	col.shape = sph_s
	col.position = Vector3(0.0, 0.95, 0.0)
	sb.add_child(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_col: Color = level_data.get("environment", {}).get("rock_tint", Color(0.68, 0.56, 0.46))
	var sp := SphereMesh.new(); sp.radial_segments = 8; sp.rings = 5; sp.radius = 1.5; sp.height = 2.3
	VehicleMeshFactory._append_prim_to_st(st, sp, Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, 0.82, 1.0)), Vector3(0, 0.85, 0)), r_col)
	VehicleMeshFactory._append_prim_to_st(st, sp, Transform3D(Basis.IDENTITY.scaled(Vector3(0.65, 0.55, 0.70)), Vector3(1.1, 0.55, 0.6)), r_col.darkened(0.12))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = 280.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	parent.add_child(sb)


func _spawn_knockable_prop(parent: Node3D, mesh: ArrayMesh, sz: Vector3, world_pos: Vector3, mass_kg: float) -> void:
	var rb := RigidBody3D.new()
	rb.mass = mass_kg
	rb.sleeping = true
	rb.can_sleep = true
	rb.linear_damp = 0.45
	rb.angular_damp = 0.65
	rb.position = world_pos + Vector3(0.0, sz.y * 0.52, 0.0)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	rb.add_child(col)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 220.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rb.add_child(mi)
	parent.add_child(rb)


func _make_striped_barrel_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c1 := CylinderMesh.new(); c1.top_radius = 0.30; c1.bottom_radius = 0.32; c1.height = 0.92; c1.radial_segments = 10
	VehicleMeshFactory._append_prim_to_st(st, c1, Transform3D.IDENTITY, Color(0.98, 0.44, 0.06))
	var band := CylinderMesh.new(); band.top_radius = 0.315; band.bottom_radius = 0.32; band.height = 0.22; band.radial_segments = 10
	VehicleMeshFactory._append_prim_to_st(st, band, Transform3D(Basis.IDENTITY, Vector3(0, 0.16, 0)), Color(0.96, 0.97, 0.99))
	VehicleMeshFactory._append_prim_to_st(st, band, Transform3D(Basis.IDENTITY, Vector3(0, -0.18, 0)), Color(0.96, 0.97, 0.99))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.45
	st.generate_normals()
	st.set_material(mat)
	return st.commit()


func _make_traffic_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	VehicleMeshFactory._st_box(st, Vector3(0.54, 0.08, 0.54), Vector3(0, -0.38, 0), Color(0.16, 0.17, 0.20))
	var cone := CylinderMesh.new(); cone.bottom_radius = 0.22; cone.top_radius = 0.05; cone.height = 0.78; cone.radial_segments = 8
	VehicleMeshFactory._append_prim_to_st(st, cone, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), Color(1.0, 0.38, 0.04))
	var collar := CylinderMesh.new(); collar.bottom_radius = 0.14; collar.top_radius = 0.10; collar.height = 0.18; collar.radial_segments = 8
	VehicleMeshFactory._append_prim_to_st(st, collar, Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0)), Color(0.96, 0.98, 1.0))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.42
	st.generate_normals()
	st.set_material(mat)
	return st.commit()


func _make_knockable_rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sp := SphereMesh.new(); sp.radial_segments = 7; sp.rings = 4; sp.radius = 0.40; sp.height = 0.68
	VehicleMeshFactory._append_prim_to_st(st, sp, Transform3D.IDENTITY, Color(0.56, 0.50, 0.44))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	st.generate_normals()
	st.set_material(mat)
	return st.commit()
